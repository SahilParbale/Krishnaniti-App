import 'dart:convert';
import 'package:http/http.dart' as http;
import '../constants/app_config.dart';
import 'media_compression_service.dart';
import 'media_storage_service.dart';
import 'supabase_service.dart';

/// Exception thrown when a Cloudflare R2 presign, upload, or download fails.
class CloudflareR2Exception implements Exception {
  final String message;
  final int? statusCode;

  const CloudflareR2Exception(this.message, {this.statusCode});

  @override
  String toString() => statusCode != null
      ? 'CloudflareR2Exception ($statusCode): $message'
      : 'CloudflareR2Exception: $message';
}

typedef R2FunctionInvoker = Future<Map<String, dynamic>> Function(
  Map<String, dynamic> body,
);

class _CachedSignedUrl {
  final String url;
  final DateTime expiresAt;

  const _CachedSignedUrl({required this.url, required this.expiresAt});

  bool get isValid => DateTime.now().isBefore(expiresAt);
}

/// Phase 2 transport backed by Cloudflare R2 via Supabase Edge Function
/// `r2-storage` presigned PUT/GET URLs.
class CloudflareR2MediaStorageTransport implements MediaStorageTransport {
  CloudflareR2MediaStorageTransport({
    R2FunctionInvoker? functionInvoker,
    http.Client? httpClient,
  })  : _invoke = functionInvoker ?? _defaultInvoker,
        _httpClient = httpClient ?? http.Client();

  static final CloudflareR2MediaStorageTransport instance =
      CloudflareR2MediaStorageTransport();

  final R2FunctionInvoker _invoke;
  final http.Client _httpClient;
  final Map<String, _CachedSignedUrl> _signedUrlCache = {};

  @override
  StorageProvider get provider => StorageProvider.cloudflareR2;

  static bool isR2Key(String? value) {
    if (value == null) return false;
    return value.trim().toLowerCase().startsWith('r2://');
  }

  static String stripScheme(String r2Key) {
    final trimmed = r2Key.trim();
    if (trimmed.toLowerCase().startsWith('r2://')) {
      return trimmed.substring(5);
    }
    return trimmed;
  }

  /// Extracts a canonical `r2://<objectKey>` from an `r2://` key, an R2 public URL,
  /// or an R2 presigned URL (`https://<acct>.r2.cloudflarestorage.com/<bucket>/<key>?...`).
  static String? tryExtractR2Key(String? rawUrl) {
    if (rawUrl == null) return null;
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    final noQuery = trimmed.split('#').first.split('?').first.trim();
    if (isR2Key(noQuery)) {
      final stripped = stripScheme(noQuery);
      return stripped.isNotEmpty ? 'r2://$stripped' : null;
    }

    final publicBase = AppConfig.r2PublicBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (publicBase.isNotEmpty && noQuery.startsWith('$publicBase/')) {
      final objectKey = noQuery.substring(publicBase.length + 1);
      return objectKey.isNotEmpty ? 'r2://$objectKey' : null;
    }

    final parsed = Uri.tryParse(noQuery);
    if (parsed != null &&
        parsed.host.toLowerCase().endsWith('.r2.cloudflarestorage.com')) {
      final segments = parsed.pathSegments.where((s) => s.isNotEmpty).toList();
      if (segments.length >= 2) {
        final objectKey = segments.sublist(1).map(Uri.decodeComponent).join('/');
        return objectKey.isNotEmpty ? 'r2://$objectKey' : null;
      }
    }
    return null;
  }

  @override
  Future<StoredMediaReference> uploadCompressed({
    required String tenantId,
    required String module,
    required String bucket,
    required CompressedMediaResult media,
    String? customFileName,
    bool upsert = false,
    bool returnSignedUrl = false,
    bool useFilesPrefix = true,
  }) async {
    // 1. Request short-lived presigned PUT URL (server verifies JWT + tenant quota)
    final presign = await _invoke({
      'action': 'presign_upload',
      'tenant_id': tenantId,
      'module': module,
      'file_name': media.fileName,
      if (customFileName != null && customFileName.trim().isNotEmpty)
        'custom_file_name': customFileName.trim(),
      'content_type': media.mimeType,
      if (media.contentEncoding != null)
        'content_encoding': media.contentEncoding,
      'size_bytes': media.compressedSizeBytes,
      'original_size_bytes': media.originalSizeBytes,
    });

    final uploadUrl = presign['uploadUrl']?.toString() ?? '';
    final storageKey = presign['storageKey']?.toString() ?? '';
    final objectKey = presign['objectKey']?.toString() ?? '';
    final publicUrl = presign['publicUrl']?.toString();

    if (uploadUrl.isEmpty || storageKey.isEmpty) {
      throw const CloudflareR2Exception('Invalid presign_upload response from server.');
    }

    final uploadHeaders = <String, String>{
      'Content-Type': media.mimeType,
      if (media.contentEncoding != null)
        'Content-Encoding': media.contentEncoding!,
    };
    if (presign['headers'] is Map) {
      for (final entry in (presign['headers'] as Map).entries) {
        uploadHeaders[entry.key.toString()] = entry.value.toString();
      }
    }

    // 2. Direct PUT of compressed bytes straight to Cloudflare R2
    final putResponse = await _httpClient.put(
      Uri.parse(uploadUrl),
      headers: uploadHeaders,
      body: media.bytes,
    );

    if (putResponse.statusCode < 200 || putResponse.statusCode >= 300) {
      throw CloudflareR2Exception(
        'Direct R2 upload failed: ${putResponse.body}',
        statusCode: putResponse.statusCode,
      );
    }

    // 3. Record confirmed object & byte count in Postgres `media_objects`
    await _invoke({
      'action': 'confirm_upload',
      'tenant_id': tenantId,
      'storage_key': storageKey,
      'object_key': objectKey,
      'module': module,
      'mime_type': media.mimeType,
      if (media.contentEncoding != null)
        'content_encoding': media.contentEncoding,
      'original_size_bytes': media.originalSizeBytes,
      'compressed_size_bytes': media.compressedSizeBytes,
    });

    // 4. Resolve return URL when requested
    String resolvedUrl = publicUrl ?? '';
    if (returnSignedUrl || resolvedUrl.isEmpty) {
      if (returnSignedUrl) {
        resolvedUrl = await getSignedUrl(storageKey);
      } else if (AppConfig.r2PublicBaseUrl.isNotEmpty &&
          (module == 'branding' || module == 'gallery')) {
        resolvedUrl =
            '${AppConfig.r2PublicBaseUrl.replaceAll(RegExp(r'/+$'), '')}/$objectKey';
      } else {
        resolvedUrl = storageKey;
      }
    }

    return StoredMediaReference(
      storageKey: storageKey,
      url: resolvedUrl,
      provider: StorageProvider.cloudflareR2,
      compression: media,
    );
  }

  /// Resolves a short-lived signed GET URL for an `r2://` key via `r2-storage`.
  Future<String> getSignedUrl(
    String storageKey, {
    int expiresInSeconds = 3600,
  }) async {
    final normalized = storageKey.trim();
    if (normalized.isEmpty) return '';

    final cached = _signedUrlCache[normalized];
    if (cached != null && cached.isValid) {
      return cached.url;
    }

    final res = await _invoke({
      'action': 'presign_download',
      'storage_key': normalized,
      'expires_in': expiresInSeconds,
    });

    final signedUrl = res['signedUrl']?.toString() ?? '';
    if (signedUrl.isEmpty) {
      throw const CloudflareR2Exception('Failed to sign R2 download URL.');
    }

    if (expiresInSeconds > 120) {
      _signedUrlCache[normalized] = _CachedSignedUrl(
        url: signedUrl,
        expiresAt: DateTime.now().add(Duration(seconds: expiresInSeconds - 60)),
      );
    }
    return signedUrl;
  }

  /// Deletes an `r2://` object from Cloudflare R2 and soft-deletes its DB record.
  Future<void> deleteObject(String storageKey) async {
    final normalized = storageKey.trim();
    _signedUrlCache.remove(normalized);
    await _invoke({
      'action': 'delete_object',
      'storage_key': normalized,
    });
  }

  static Future<Map<String, dynamic>> _defaultInvoker(
    Map<String, dynamic> body,
  ) async {
    final response = await SupabaseService.instance.client.functions.invoke(
      'r2-storage',
      body: body,
    );

    final rawData = response.data;
    Map<String, dynamic> decoded;
    if (rawData is Map<String, dynamic>) {
      decoded = rawData;
    } else if (rawData is Map) {
      decoded = Map<String, dynamic>.from(rawData);
    } else if (rawData is String && rawData.isNotEmpty) {
      final parsed = jsonDecode(rawData);
      decoded = parsed is Map
          ? Map<String, dynamic>.from(parsed)
          : <String, dynamic>{'data': parsed};
    } else {
      decoded = <String, dynamic>{};
    }

    if (response.status < 200 || response.status >= 300) {
      final msg = decoded['error']?.toString() ?? 'Edge function error';
      throw CloudflareR2Exception(msg, statusCode: response.status);
    }

    return decoded;
  }
}
