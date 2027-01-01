import 'dart:async';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;
import '../constants/app_config.dart';

/// Utilities for converting UTC / Postgres timestamps to Indian Standard Time
/// (IST = UTC+05:30) consistently across Android, iOS, Windows, macOS, and Web.
class IstDateTime {
  IstDateTime._();

  static const Duration istOffset = Duration(hours: 5, minutes: 30);

  static final RegExp _dateOnlyRegex = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static final RegExp _tzSuffixRegex = RegExp(
    r'(Z|[+-]\d{2}(:?\d{2})?)$',
    caseSensitive: false,
  );

  static bool isDateOnlyString(String raw) => _dateOnlyRegex.hasMatch(raw.trim());

  /// Converts a real UTC [DateTime] instant into an IST wall-clock [DateTime]
  /// (`isUtc == false`) whose fields reflect India Standard Time (UTC+05:30).
  static DateTime utcToIst(DateTime utcInstant) {
    final utc = utcInstant.isUtc ? utcInstant : utcInstant.toUtc();
    final shifted = utc.add(istOffset);
    return DateTime(
      shifted.year,
      shifted.month,
      shifted.day,
      shifted.hour,
      shifted.minute,
      shifted.second,
      shifted.millisecond,
      shifted.microsecond,
    );
  }

  /// If [dt] is marked UTC (`dt.isUtc`), converts it to IST wall-clock time.
  /// Non-UTC [DateTime] values (already IST wall-clock or calendar dates) are
  /// returned as-is.
  static DateTime toIst(DateTime dt) => dt.isUtc ? utcToIst(dt) : dt;

  /// Always treats [dt] as a real instant and converts it to IST wall-clock.
  static DateTime instantToIst(DateTime dt) => utcToIst(dt.toUtc());

  /// Converts an IST wall-clock [DateTime] (or UTC [DateTime]) back into a
  /// canonical UTC [DateTime] instant without relying on the OS local timezone.
  static DateTime istWallClockToUtc(DateTime dt) {
    if (dt.isUtc) return dt;
    return DateTime.utc(
      dt.year,
      dt.month,
      dt.day,
      dt.hour,
      dt.minute,
      dt.second,
      dt.millisecond,
      dt.microsecond,
    ).subtract(istOffset);
  }

  /// Serializes an IST wall-clock or UTC [DateTime] into a canonical UTC ISO
  /// string (`...Z`).
  static String toUtcIso(DateTime dt) => istWallClockToUtc(dt).toIso8601String();

  /// Parses any database/JSON timestamp into an IST wall-clock [DateTime]:
  /// - Date-only strings (`YYYY-MM-DD`) preserve the exact calendar date.
  /// - Timezone-aware strings (`Z`, `+00:00`, `+05:30`, etc.) convert to IST.
  /// - Naive datetime strings with a time part (`timestamp without time zone`
  ///   from Postgres UTC `now()`) are treated as UTC and converted to IST.
  static DateTime? tryParseToIst(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return toIst(raw);

    final s = raw.toString().trim();
    if (s.isEmpty) return null;

    if (_dateOnlyRegex.hasMatch(s)) {
      return DateTime.tryParse(s);
    }

    if (_tzSuffixRegex.hasMatch(s)) {
      final parsed = DateTime.tryParse(s);
      if (parsed == null) return null;
      return utcToIst(parsed.toUtc());
    }

    final normalized = s.contains(' ') ? s.replaceFirst(' ', 'T') : s;
    final parsedAsUtc = DateTime.tryParse('${normalized}Z');
    if (parsedAsUtc != null) {
      return utcToIst(parsedAsUtc);
    }
    return DateTime.tryParse(s);
  }

  static DateTime parseToIst(dynamic raw, {DateTime? fallback}) {
    return tryParseToIst(raw) ?? fallback ?? ServerTimeService.instance.nowIst();
  }
}

/// Keeps client timestamps synchronized with Supabase's server clock using
/// the HTTP `Date` header returned by every Supabase REST/Auth/Storage call
/// (and an active lightweight `HEAD /rest/v1/` sync when stale).
class ServerTimeService {
  ServerTimeService._();

  static final ServerTimeService instance = ServerTimeService._();

  Duration _serverOffset = Duration.zero;
  DateTime? _lastSyncedAtUtc;
  bool _hasSynced = false;
  Future<void>? _pendingSync;

  bool get hasSynced => _hasSynced;
  Duration get serverOffset => _serverOffset;

  static const Map<String, int> _httpMonths = {
    'jan': 1,
    'feb': 2,
    'mar': 3,
    'apr': 4,
    'may': 5,
    'jun': 6,
    'jul': 7,
    'aug': 8,
    'sep': 9,
    'oct': 10,
    'nov': 11,
    'dec': 12,
  };

  /// Parses an HTTP `Date` response header (RFC 1123 / IMF-fixdate, e.g.
  /// `Fri, 01 Jan 2027 07:30:00 GMT`) into a UTC [DateTime] without `dart:io`
  /// so it works identically on Web, Mobile, and Desktop.
  static DateTime? parseHttpDateToUtc(String? header) {
    if (header == null) return null;
    final raw = header.trim();
    if (raw.isEmpty) return null;

    final match = RegExp(
      r'^(?:[A-Za-z]{3},\s*)?(\d{1,2})\s+([A-Za-z]{3})\s+(\d{4})\s+(\d{2}):(\d{2}):(\d{2})\s+(?:GMT|UTC)$',
    ).firstMatch(raw);
    if (match != null) {
      final day = int.tryParse(match.group(1)!);
      final month = _httpMonths[match.group(2)!.toLowerCase()];
      final year = int.tryParse(match.group(3)!);
      final hour = int.tryParse(match.group(4)!);
      final minute = int.tryParse(match.group(5)!);
      final second = int.tryParse(match.group(6)!);
      if (day != null &&
          month != null &&
          year != null &&
          hour != null &&
          minute != null &&
          second != null) {
        return DateTime.utc(year, month, day, hour, minute, second);
      }
    }

    final isoFallback = DateTime.tryParse(raw);
    return isoFallback?.toUtc();
  }

  /// Updates the tracked server-clock offset from any HTTP response `Date`
  /// header returned by Supabase.
  void recordServerHttpDateHeader(
    String? dateHeader, {
    DateTime? receivedAtUtc,
  }) {
    final serverUtc = parseHttpDateToUtc(dateHeader);
    if (serverUtc == null) return;
    final nowDeviceUtc = (receivedAtUtc ?? DateTime.now().toUtc()).toUtc();
    _serverOffset = serverUtc.difference(nowDeviceUtc);
    _lastSyncedAtUtc = nowDeviceUtc;
    _hasSynced = true;
  }

  /// Current best estimate of server UTC instant (`deviceUtc + serverOffset`).
  DateTime nowUtc() => DateTime.now().toUtc().add(_serverOffset);

  /// Current best estimate of server time converted to IST wall-clock.
  DateTime nowIst() => IstDateTime.utcToIst(nowUtc());

  /// Canonical UTC ISO-8601 string using the latest synchronized server time.
  String nowUtcIso() => nowUtc().toIso8601String();

  /// Returns an authoritative server UTC [DateTime]. If the cached server clock
  /// offset is older than [maxCacheAge] (or not synced yet), performs a fast
  /// `HEAD /rest/v1/` sync against Supabase to capture the server `Date`
  /// header; falls back safely to [nowUtc] if offline.
  Future<DateTime> getServerNowUtc({
    Duration maxCacheAge = const Duration(seconds: 60),
    http.Client? client,
  }) async {
    final last = _lastSyncedAtUtc;
    final isFresh = _hasSynced &&
        last != null &&
        DateTime.now().toUtc().difference(last) < maxCacheAge;
    if (!isFresh) {
      await _syncFromSupabaseHeader(client: client);
    }
    return nowUtc();
  }

  Future<String> getServerNowUtcIso({
    Duration maxCacheAge = const Duration(seconds: 60),
    http.Client? client,
  }) async {
    final utc = await getServerNowUtc(maxCacheAge: maxCacheAge, client: client);
    return utc.toIso8601String();
  }

  Future<void> _syncFromSupabaseHeader({http.Client? client}) async {
    if (_pendingSync != null) {
      return _pendingSync!;
    }
    final completer = Completer<void>();
    _pendingSync = completer.future;

    final ownedClient = client == null;
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient
          .head(
            Uri.parse('${AppConfig.supabaseUrl}/rest/v1/'),
            headers: {
              'apikey': AppConfig.supabaseAnonKey,
              'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
            },
          )
          .timeout(const Duration(seconds: 2));
      recordServerHttpDateHeader(response.headers['date']);
    } catch (_) {
      // Non-fatal offline/test fallback: keep existing offset
    } finally {
      if (ownedClient) {
        httpClient.close();
      }
      if (!completer.isCompleted) {
        completer.complete();
      }
      _pendingSync = null;
    }
  }

  @visibleForTesting
  void resetForTesting() {
    _serverOffset = Duration.zero;
    _lastSyncedAtUtc = null;
    _hasSynced = false;
    _pendingSync = null;
  }
}

