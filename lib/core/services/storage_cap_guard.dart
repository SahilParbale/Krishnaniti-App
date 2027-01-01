import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../constants/app_config.dart';
import '../utils/server_time_service.dart';

/// Exception thrown when the temporary 50 GB storage safety cap is exceeded
/// and all outgoing Supabase database/storage requests are blocked.
class StorageCapExceededException implements Exception {
  final int usedBytes;
  final int capBytes;
  final String message;

  StorageCapExceededException({
    required this.usedBytes,
    required this.capBytes,
    String? message,
  }) : message = message ??
            'Supabase safety cap reached (${StorageCapGuard.formatBytes(usedBytes)} / '
                '${StorageCapGuard.formatBytes(capBytes)} limit out of '
                '${StorageCapGuard.formatBytes(StorageCapGuard.totalAllocatedBytes)}). '
                'All database and storage requests are blocked for billing safety.';

  @override
  String toString() => 'StorageCapExceededException: $message';
}

/// Temporary client-side billing safety guard for Supabase.
///
/// Total storage plan: 100 GB.
/// Enforced safety cap: 50 GB.
/// Once usage reaches or exceeds 50 GB, all Supabase database and storage
/// HTTP requests from this app are completely stopped.
class StorageCapGuard {
  StorageCapGuard._();

  static final StorageCapGuard instance = StorageCapGuard._();

  /// Total storage capacity (100 GB in bytes).
  static const int totalAllocatedBytes = 100 * 1024 * 1024 * 1024;

  /// Hard safety cap (50 GB in bytes). Requests stop once reached/exceeded.
  static const int safetyCapBytes = 50 * 1024 * 1024 * 1024;

  static const String _prefsUsedBytesKey = 'temp_supabase_storage_used_bytes_v1';
  static const String _prefsBlockedKey = 'temp_supabase_storage_cap_blocked_v1';
  static const List<String> _knownBuckets = ['documents', 'app-assets'];

  /// Temporary kill-switch. Set to false only when removing this temporary guard.
  bool isEnabled = true;

  /// Optional RPC flag (kept false when `get_storage_usage_bytes` isn't deployed).
  static bool enableRemoteUsageRpc = false;

  int _usedBytes = 0;
  bool _isBlocked = false;
  bool _initialized = false;
  bool _isCheckingRemote = false;

  /// Reactive notifier so UI layers can observe when requests are blocked.
  final ValueNotifier<bool> blockedNotifier = ValueNotifier<bool>(false);

  int get usedBytes => _usedBytes;

  bool get isBlocked => isEnabled && (_isBlocked || _usedBytes >= safetyCapBytes);

  double get usedRatioOfCap =>
      safetyCapBytes == 0 ? 1.0 : (_usedBytes / safetyCapBytes).clamp(0.0, 1.0);

  /// Loads persisted storage usage and block state before any Supabase request runs.
  Future<void> init() async {
    if (_initialized) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _usedBytes = prefs.getInt(_prefsUsedBytesKey) ?? 0;
      _isBlocked = prefs.getBool(_prefsBlockedKey) ?? false;
      if (_usedBytes >= safetyCapBytes) {
        _isBlocked = true;
      }
      blockedNotifier.value = isBlocked;
    } catch (_) {
      // Fallback safely without crashing startup if prefs are unavailable (e.g. unit tests)
    }
    _initialized = true;
  }

  /// Throws [StorageCapExceededException] if the 50 GB cap is already exceeded
  /// or if [additionalBytes] would push storage usage over 50 GB.
  void assertAllowed({int additionalBytes = 0}) {
    if (!isEnabled) return;

    if (isBlocked || (_usedBytes + additionalBytes) >= safetyCapBytes) {
      _tripCapSync();
      throw StorageCapExceededException(
        usedBytes: _usedBytes + additionalBytes,
        capBytes: safetyCapBytes,
      );
    }
  }

  /// Records bytes uploaded in the current session and trips the cap if >= 50 GB.
  Future<void> recordUploadedBytes(int bytes) async {
    if (!isEnabled || bytes <= 0) return;
    _usedBytes += bytes;
    if (_usedBytes >= safetyCapBytes) {
      _isBlocked = true;
    }
    blockedNotifier.value = isBlocked;
    await _persistState();
  }

  /// Latches the block state immediately when a quota/cap breach is detected.
  Future<void> tripCap({int? observedUsedBytes}) async {
    if (!isEnabled) return;
    if (observedUsedBytes != null && observedUsedBytes > _usedBytes) {
      _usedBytes = observedUsedBytes;
    }
    _isBlocked = true;
    blockedNotifier.value = true;
    await _persistState();
  }

  void _tripCapSync() {
    _isBlocked = true;
    blockedNotifier.value = true;
    unawaited(_persistState());
  }

  /// Checks current Supabase storage usage across known buckets (and optional RPC).
  /// If usage >= 50 GB, latches [isBlocked] = true and stops all future DB requests.
  Future<int> checkStorageUsage({
    SupabaseClient? client,
    http.Client? httpClient,
  }) async {
    if (!isEnabled || isBlocked || _isCheckingRemote) {
      return _usedBytes;
    }
    _isCheckingRemote = true;

    try {
      int totalBytes = 0;
      final activeClient = client ?? _tryGetSupabaseClient();

      if (activeClient != null) {
        if (enableRemoteUsageRpc) {
          // 1. Optional RPC if configured on Supabase: get_storage_usage_bytes() -> bigint
          try {
            final rpcResult = await activeClient.rpc('get_storage_usage_bytes');
            final parsed = _parseByteCount(rpcResult);
            if (parsed != null && parsed >= 0) {
              totalBytes = parsed;
              await _updateMeasuredUsage(totalBytes);
              return _usedBytes;
            }
          } catch (_) {
            // RPC not present; fall back to bucket listing.
          }
        }

        // 2. Sum object sizes across known storage buckets
        final buckets = <String>{..._knownBuckets};
        try {
          final listedBuckets = await activeClient.storage.listBuckets();
          for (final b in listedBuckets) {
            if (b.id.isNotEmpty) buckets.add(b.id);
          }
        } catch (_) {
          // Anon key may not have listBuckets permission; use known buckets.
        }

        for (final bucket in buckets) {
          totalBytes += await _sumBucketBytes(activeClient, bucket, '');
        }
      } else if (httpClient != null) {
        // Direct REST fallback if called without a SupabaseClient
        for (final bucket in _knownBuckets) {
          totalBytes += await _sumBucketBytesViaHttp(httpClient, bucket, '');
        }
      }

      if (totalBytes > 0) {
        await _updateMeasuredUsage(totalBytes);
      }
      return _usedBytes;
    } catch (_) {
      return _usedBytes;
    } finally {
      _isCheckingRemote = false;
    }
  }

  /// Schedules a non-blocking background check on app startup.
  void refreshUsageInBackground({SupabaseClient? client}) {
    if (!isEnabled || isBlocked) return;
    unawaited(checkStorageUsage(client: client));
  }

  /// Resets the local cap state (for tests or after freeing space in Supabase).
  Future<void> resetState({int usedBytes = 0, bool blocked = false}) async {
    _usedBytes = usedBytes;
    _isBlocked = blocked || usedBytes >= safetyCapBytes;
    blockedNotifier.value = isBlocked;
    await _persistState();
  }

  Future<void> _updateMeasuredUsage(int measuredBytes) async {
    _usedBytes = measuredBytes;
    if (_usedBytes >= safetyCapBytes) {
      _isBlocked = true;
    }
    blockedNotifier.value = isBlocked;
    await _persistState();
  }

  Future<void> _persistState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_prefsUsedBytesKey, _usedBytes);
      await prefs.setBool(_prefsBlockedKey, _isBlocked);
    } catch (_) {
      // Ignore persistence errors in restricted test environments.
    }
  }

  SupabaseClient? _tryGetSupabaseClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<int> _sumBucketBytes(
    SupabaseClient client,
    String bucket,
    String path,
  ) async {
    int sum = 0;
    try {
      const pageSize = 100;
      int offset = 0;
      while (true) {
        final items = await client.storage.from(bucket).list(
              path: path.isEmpty ? null : path,
              searchOptions: SearchOptions(limit: pageSize, offset: offset),
            );
        if (items.isEmpty) break;

        for (final item in items) {
          final size = _parseByteCount(item.metadata?['size']);
          if (size != null && size > 0) {
            sum += size;
          } else if (item.id == null && item.name.isNotEmpty) {
            // Folder entry in Supabase Storage list response
            final nextPath = path.isEmpty ? item.name : '$path/${item.name}';
            sum += await _sumBucketBytes(client, bucket, nextPath);
          }
        }

        if (items.length < pageSize) break;
        offset += pageSize;
      }
    } catch (_) {
      // Stop cleanly if bucket is inaccessible or cap tripped mid-scan.
    }
    return sum;
  }

  Future<int> _sumBucketBytesViaHttp(
    http.Client client,
    String bucket,
    String prefix,
  ) async {
    int sum = 0;
    try {
      final uri = Uri.parse('${AppConfig.supabaseUrl}/storage/v1/object/list/$bucket');
      final response = await client.post(
        uri,
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'prefix': prefix,
          'limit': 100,
          'offset': 0,
        }),
      );
      if (response.statusCode != 200) return 0;

      final decoded = jsonDecode(response.body);
      if (decoded is! List) return 0;

      for (final item in decoded) {
        if (item is! Map<String, dynamic>) continue;
        final metadata = item['metadata'];
        final size = metadata is Map ? _parseByteCount(metadata['size']) : null;
        if (size != null && size > 0) {
          sum += size;
        } else if (item['id'] == null && item['name'] is String) {
          final name = item['name'] as String;
          final nextPrefix = prefix.isEmpty ? name : '$prefix/$name';
          sum += await _sumBucketBytesViaHttp(client, bucket, nextPrefix);
        }
      }
    } catch (_) {}
    return sum;
  }

  int? _parseByteCount(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

/// HTTP client wrapper used by Supabase so EVERY database, auth, RPC, and
/// storage request passes through the 50 GB safety cap check.
class StorageCapHttpClient extends http.BaseClient {
  final http.Client _inner;
  final StorageCapGuard _guard;

  StorageCapHttpClient({
    http.Client? inner,
    StorageCapGuard? guard,
  })  : _inner = inner ?? http.Client(),
        _guard = guard ?? StorageCapGuard.instance;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final isUpload = _isStorageUploadRequest(request);
    final uploadBytes = isUpload ? (request.contentLength ?? 0) : 0;

    // Completely block all requests to Supabase if 50 GB cap is exceeded
    _guard.assertAllowed(additionalBytes: uploadBytes);

    final response = await _inner.send(request);

    ServerTimeService.instance.recordServerHttpDateHeader(
      response.headers['date'],
    );

    // If Supabase responds with quota/billing limit codes, trip the cap immediately
    if (response.statusCode == 402 || response.statusCode == 507) {
      await _guard.tripCap();
      throw StorageCapExceededException(
        usedBytes: _guard.usedBytes,
        capBytes: StorageCapGuard.safetyCapBytes,
        message:
            'Supabase returned HTTP ${response.statusCode}. Requests blocked for billing safety.',
      );
    }

    if (isUpload && response.statusCode >= 200 && response.statusCode < 300 && uploadBytes > 0) {
      await _guard.recordUploadedBytes(uploadBytes);
    }

    return response;
  }

  bool _isStorageUploadRequest(http.BaseRequest request) {
    final method = request.method.toUpperCase();
    if (method != 'POST' && method != 'PUT') return false;
    final path = request.url.path;
    return path.contains('/storage/v1/object/') &&
        !path.contains('/storage/v1/object/list/') &&
        !path.contains('/storage/v1/object/sign/');
  }

  @override
  void close() {
    _inner.close();
    super.close();
  }
}
