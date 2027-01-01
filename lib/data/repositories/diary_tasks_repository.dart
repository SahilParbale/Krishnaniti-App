import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/supabase_service.dart';
import '../../core/utils/server_time_service.dart';
import '../../core/services/delta_sync_cache.dart';
import '../models/diary_task_model.dart';

class DiaryTasksRepository {
  final SupabaseClient _client = SupabaseService.instance.client;

  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId =>
      (_tenantId != null && _tenantId!.trim().isNotEmpty)
          ? _tenantId!.trim()
          : AppConfig.defaultTenantId;
  String get _cacheKey => 'tasks_$_resolvedTenantId';

  @visibleForTesting
  static Map<String, dynamic> buildTaskPayload(
    DiaryTaskModel task, {
    required String tenantId,
  }) {
    return task.toJson(tenantId: tenantId);
  }

  Future<List<DiaryTaskModel>> getTasks({
    String? status,
    String? search,
    String? area,
    DateTime? date,
  }) async {
    try {
      final canUseDelta = status == null || status == 'All';
      final cacheKey = _cacheKey;
      final rawList = canUseDelta
          ? await DeltaSyncCache.sync(cacheKey, (lastSyncedAt) async {
              var query = _client.from('tasks').select('*');
              if (_tenantId != null && _tenantId!.isNotEmpty) {
                query = query.eq('tenant_id', _tenantId!);
              }
              if (lastSyncedAt != null) {
                query = query.gt('updated_at', lastSyncedAt);
              }
              final response = await query.order('created_at', ascending: false).limit(200);
              return (response as List<dynamic>)
                  .map((e) => Map<String, dynamic>.from(e as Map))
                  .toList();
            })
          : await () async {
              var query = _client.from('tasks').select('*');
              if (_tenantId != null && _tenantId!.isNotEmpty) {
                query = query.eq('tenant_id', _tenantId!);
              }
              query = query.eq('status', status);
              final response = await query.order('created_at', ascending: false).limit(200);
              return response as List<dynamic>;
            }();

      // Resolve assigned staff names if assigned_staff_id exists but assigned_to is empty
      final Map<String, String> staffMap = {};
      try {
        var sQuery = _client.from('staff').select('id, name');
        if (_tenantId != null && _tenantId!.isNotEmpty) {
          sQuery = sQuery.eq('tenant_id', _tenantId!);
        }
        final sRes = await sQuery;
        for (final s in (sRes as List<dynamic>)) {
          final m = s as Map<String, dynamic>;
          if (m['id'] != null && m['name'] != null) {
            staffMap[m['id'].toString()] = m['name'].toString();
          }
        }
      } catch (_) {}

      return rawList.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        if ((map['assigned_to'] == null || map['assigned_to'].toString().isEmpty) &&
            map['assigned_staff_id'] != null) {
          final sId = map['assigned_staff_id'].toString();
          if (staffMap.containsKey(sId)) {
            map['assigned_to'] = staffMap[sId];
          }
        }
        return DiaryTaskModel.fromJson(map);
      }).toList();
    } catch (_) {
      return [];
    }
  }

  Future<DiaryTaskModel?> addTask(DiaryTaskModel task) async {
    final payload = buildTaskPayload(task, tenantId: _resolvedTenantId);
    final response = await _client.from('tasks').insert(payload).select().single();
    await DeltaSyncCache.clear(_cacheKey);
    return DiaryTaskModel.fromJson(response);
  }

  Future<void> updateTask(String id, Map<String, dynamic> updates) async {
    final serverNow = await ServerTimeService.instance.getServerNowUtcIso();
    final payload = Map<String, dynamic>.from(updates)
      ..['updated_at'] = serverNow;
    var query = _client.from('tasks').update(payload).eq('id', id);

    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }

    await query;
    await DeltaSyncCache.clear(_cacheKey);
  }

  Future<void> toggleStatus(String id, bool isCurrentlyCompleted) async {
    final newStatus = isCurrentlyCompleted ? 'Pending' : 'Completed';
    await updateTask(id, {'status': newStatus});
  }

  Future<void> deleteTask(String id) async {
    var query = _client.from('tasks').delete().eq('id', id);

    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }

    await query;
    await DeltaSyncCache.clear(_cacheKey);
  }
}

final diaryTasksRepoProvider = Provider<DiaryTasksRepository>((ref) {
  return DiaryTasksRepository();
});
