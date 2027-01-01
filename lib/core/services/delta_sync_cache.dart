import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/server_time_service.dart';

/// Reusable Delta Sync + Local Cache helper backed by [SharedPreferences].
///
/// Stores each collection's cached JSON rows and `lastSyncedAt` timestamp so
/// subsequent fetches only query rows where `updated_at > lastSyncedAt`.
class DeltaSyncCache {
  DeltaSyncCache._();

  static const String _dataPrefix = 'ns_delta_data_v1_';
  static const String _syncPrefix = 'ns_delta_sync_v1_';
  static const int maxCachedRows = 500;

  static Future<({List<Map<String, dynamic>> rows, String? lastSyncedAt})> load(
    String cacheKey,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_dataPrefix$cacheKey');
      final syncAt = prefs.getString('$_syncPrefix$cacheKey');
      if (raw == null || raw.isEmpty) {
        return (rows: <Map<String, dynamic>>[], lastSyncedAt: syncAt);
      }
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final rows = decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        return (rows: rows, lastSyncedAt: syncAt);
      }
    } catch (_) {}
    return (rows: <Map<String, dynamic>>[], lastSyncedAt: null);
  }

  /// Merges [deltaRows] into [existingRows] by [idField] (updating existing or
  /// prepending new rows) and persists both the merged list and new `lastSyncedAt`.
  static Future<List<Map<String, dynamic>>> mergeAndSave(
    String cacheKey,
    List<Map<String, dynamic>> existingRows,
    List<Map<String, dynamic>> deltaRows, {
    String idField = 'id',
    String updatedField = 'updated_at',
  }) async {
    final byId = <String, Map<String, dynamic>>{};
    final order = <String>[];

    // New/updated delta rows go first so recent items appear at the top
    for (final row in deltaRows) {
      final id = row[idField]?.toString() ?? '';
      if (id.isEmpty) continue;
      if (!byId.containsKey(id)) order.add(id);
      byId[id] = row;
    }

    for (final row in existingRows) {
      final id = row[idField]?.toString() ?? '';
      if (id.isEmpty) continue;
      if (!byId.containsKey(id)) {
        order.add(id);
        byId[id] = row;
      }
    }

    final merged = order.take(maxCachedRows).map((id) => byId[id]!).toList();

    String newSyncAt = ServerTimeService.instance.nowUtcIso();
    for (final row in merged) {
      final ts = row[updatedField]?.toString() ?? row['created_at']?.toString();
      if (ts != null && ts.compareTo(newSyncAt) > 0) {
        newSyncAt = ts;
      }
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_dataPrefix$cacheKey', jsonEncode(merged));
      await prefs.setString('$_syncPrefix$cacheKey', newSyncAt);
    } catch (_) {}

    return merged;
  }

  static Future<void> clear(String cacheKey) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_dataPrefix$cacheKey');
      await prefs.remove('$_syncPrefix$cacheKey');
    } catch (_) {}
  }

  /// Clears cached entries matching any prefix associated with [table].
  /// Ensures deleted or remotely modified rows never linger in local delta caches.
  static Future<void> clearForTable(String table) async {
    final normalized = table.trim().toLowerCase();
    if (normalized.isEmpty) return;

    const tableToCachePrefixes = <String, List<String>>{
      'complaints': ['complaints'],
      'personal_requests': ['complaints', 'personal_requests'],
      'area_problems': ['complaints', 'ward_problems', 'area_problems'],
      'works': ['work_history', 'works'],
      'work_feedback': ['work_history', 'works'],
      'work_trackers': ['file_tracker'],
      'work_tracker_history': ['file_tracker'],
      'schemes': ['schemes'],
      'scheme_applications': ['schemes'],
      'voters': ['voters', 'duplicate_voters', 'sms', 'whatsapp'],
      'voter_applications': ['voter_applications'],
      'sadasya': ['sadasya'],
      'visitors': ['visitors'],
      'tasks': ['karyakarta_work', 'tasks', 'diary_tasks'],
      'gb_diary': ['gb_diary', 'gb_register'],
      'ward_provisions': ['ward_provisions', 'ward_budget'],
      'improvements': ['improvements'],
      'government_offices': ['government_offices', 'government_office'],
      'opposition_karyakartas': ['opposition'],
      'social_organizations': ['social_organizations'],
      'housing_societies': ['housing_societies'],
      'conference_rooms': ['conference_rooms', 'conference'],
      'surveys': ['surveys'],
      'survey_responses': ['surveys'],
      'election_results': ['election_results'],
      'message_logs': ['whatsapp', 'ai_voice'],
      'sms_campaigns': ['sms'],
      'ai_history': ['ai_content'],
      'gallery': ['gallery', 'newspaper'],
      'events': ['events'],
      'event_rsvps': ['events'],
      'letter_requests': ['letters'],
      'incoming_letters': ['letters', 'incoming_letters'],
      'letter_types': ['letters', 'letter_types'],
      'staff': ['team', 'staff'],
      'tenants': ['tenants'],
      'tenant_feature_overrides': ['tenant_feature_overrides'],
      'support_tickets': ['support_tickets'],
      'login_logs': ['login_logs'],
    };

    final candidates = <String>{normalized, ...?tableToCachePrefixes[normalized]};
    try {
      final prefs = await SharedPreferences.getInstance();
      final keysToRemove = prefs.getKeys().where((k) {
        if (!k.startsWith(_dataPrefix) && !k.startsWith(_syncPrefix)) return false;
        final suffix = k.startsWith(_dataPrefix)
            ? k.substring(_dataPrefix.length)
            : k.substring(_syncPrefix.length);
        return candidates.any((prefix) => suffix.startsWith(prefix));
      }).toList();
      for (final k in keysToRemove) {
        await prefs.remove(k);
      }
    } catch (_) {}
  }

  static Future<void> clearAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys().where(
            (k) => k.startsWith(_dataPrefix) || k.startsWith(_syncPrefix),
          );
      for (final k in keys.toList()) {
        await prefs.remove(k);
      }
    } catch (_) {}
  }

  /// Convenience wrapper: always requests a fresh snapshot from the server
  /// (`fetchDelta(null)`) so cross-device inserts, edits, deletes, and clock
  /// skew from Web/Mobile/Desktop are never missed due to stale `updated_at`
  /// watermarks. Falls back to cached rows if the remote request throws.
  static Future<List<Map<String, dynamic>>> sync(
    String cacheKey,
    Future<List<Map<String, dynamic>>> Function(String? lastSyncedAt) fetchDelta, {
    String idField = 'id',
    String updatedField = 'updated_at',
  }) async {
    final cached = await load(cacheKey);
    try {
      final fresh = await fetchDelta(null);
      return await mergeAndSave(
        cacheKey,
        const [],
        fresh,
        idField: idField,
        updatedField: updatedField,
      );
    } catch (_) {
      if (cached.rows.isNotEmpty) return cached.rows;
      rethrow;
    }
  }
}

