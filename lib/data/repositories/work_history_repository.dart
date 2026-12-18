import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/delta_sync_cache.dart';
import '../../core/services/realtime_sync_service.dart';
import '../models/work_history_model.dart';

final workHistoryRepoProvider = Provider<WorkHistoryRepository>((ref) {
  return WorkHistoryRepository();
});

class WorkHistoryRepository {
  final SupabaseClient _client = SupabaseService.instance.client;

  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId {
    final direct = _tenantId?.trim() ?? '';
    if (direct.isNotEmpty) return direct;
    try {
      final metaTenant = _client.auth.currentUser?.userMetadata?['tenant_id']?.toString().trim();
      if (metaTenant != null && metaTenant.isNotEmpty) return metaTenant;
    } catch (_) {}
    return AppConfig.defaultTenantId;
  }
  String get _cacheKey => 'works_$_resolvedTenantId';
  final Map<String, List<WorkFeedbackModel>> _inMemoryFeedback = {};

  @visibleForTesting
  static Map<String, dynamic> buildWorkInsertPayload(
    WorkHistoryModel work, {
    required String tenantId,
  }) {
    final cleanDate = work.date.trim();
    return {
      'title': work.title.trim(),
      'description': work.description.trim(),
      'location': work.location.trim(),
      'area': work.area.trim(),
      'status': work.status,
      'amount': work.amount ?? 0,
      'completion_date': cleanDate.isNotEmpty ? cleanDate : null,
      'metadata': {
        'people_benefited': work.peopleBenefited?.toString() ?? '',
      },
      'tenant_id': tenantId.trim(),
      'created_at': DateTime.now().toIso8601String(),
    };
  }

  Future<List<WorkHistoryModel>> getWorks() async {
    try {
      final rawList = await DeltaSyncCache.sync(_cacheKey, (_) async {
        var query = _client.from('works').select('*');
        if (_tenantId != null && _tenantId!.isNotEmpty) {
          query = query.eq('tenant_id', _tenantId!);
        }
        final response = await query.order('created_at', ascending: false);
        return (response as List<dynamic>)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      });

      // Load feedback for these works
      final List<WorkHistoryModel> works = [];
      for (final item in rawList) {
        final map = Map<String, dynamic>.from(item as Map);
        final workId = map['id']?.toString() ?? '';

        List<WorkFeedbackModel> feedbacks = List.from(_inMemoryFeedback[workId] ?? []);
        try {
          final fbRes = await _client
              .from('work_feedback')
              .select('*')
              .eq('work_id', workId)
              .order('created_at', ascending: false);
          final dbFeedbacks = (fbRes as List<dynamic>)
              .map((f) => WorkFeedbackModel.fromJson(Map<String, dynamic>.from(f as Map)))
              .toList();
          feedbacks.addAll(dbFeedbacks);
        } catch (_) {}

        map['feedbacks'] = feedbacks.map((f) => f.toJson()).toList();
        if (feedbacks.isNotEmpty) {
          final sum = feedbacks.fold<double>(0, (acc, f) => acc + f.rating);
          map['feedback_rating'] = double.parse((sum / feedbacks.length).toStringAsFixed(1));
          map['feedback_count'] = feedbacks.length;
        }

        works.add(WorkHistoryModel.fromJson(map));
      }

      return works;
    } catch (_) {
      return [];
    }
  }

  Future<WorkHistoryModel?> getWorkById(String id) async {
    try {
      var query = _client.from('works').select('*').eq('id', id);
      if (_tenantId != null) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.maybeSingle();
      if (response == null) return null;

      final map = Map<String, dynamic>.from(response);
      final feedbacks = List<WorkFeedbackModel>.from(_inMemoryFeedback[id] ?? []);
      try {
        final fbRes = await _client
            .from('work_feedback')
            .select('id, work_id, citizen_name, rating, comment, created_at')
            .eq('work_id', id)
            .order('created_at', ascending: false)
            .limit(30);
        final dbFeedbacks = (fbRes as List<dynamic>)
            .map((f) => WorkFeedbackModel.fromJson(Map<String, dynamic>.from(f as Map)))
            .toList();
        feedbacks.addAll(dbFeedbacks);
      } catch (_) {}

      map['feedbacks'] = feedbacks.map((f) => f.toJson()).toList();
      if (feedbacks.isNotEmpty) {
        final sum = feedbacks.fold<double>(0, (acc, f) => acc + f.rating);
        map['feedback_rating'] = double.parse((sum / feedbacks.length).toStringAsFixed(1));
        map['feedback_count'] = feedbacks.length;
      }

      return WorkHistoryModel.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  Future<WorkHistoryModel> addWork(WorkHistoryModel work) async {
    final payload = buildWorkInsertPayload(work, tenantId: _resolvedTenantId);

    final res = await _client.from('works').insert(payload).select().single();
    await DeltaSyncCache.clear(_cacheKey);
    RealtimeSyncService.instance.notifyLocalMutation(const ['works']);
    return WorkHistoryModel.fromJson(Map<String, dynamic>.from(res));
  }

  Future<WorkHistoryModel> updateWork(WorkHistoryModel updatedWork) async {
    final cleanDate = updatedWork.date.trim();
    final payload = {
      'title': updatedWork.title.trim(),
      'description': updatedWork.description.trim(),
      'location': updatedWork.location.trim(),
      'area': updatedWork.area.trim(),
      'status': updatedWork.status,
      'amount': updatedWork.amount ?? 0,
      'completion_date': cleanDate.isNotEmpty ? cleanDate : null,
      'metadata': {
        'people_benefited': updatedWork.peopleBenefited?.toString() ?? '',
      },
    };

    var query = _client.from('works').update(payload).eq('id', updatedWork.id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
    RealtimeSyncService.instance.notifyLocalMutation(const ['works']);
    return updatedWork;
  }

  Future<bool> deleteWork(String id) async {
    try {
      var query = _client.from('works').delete().eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      await query;
      await DeltaSyncCache.clear(_cacheKey);
      RealtimeSyncService.instance.notifyLocalMutation(const ['works']);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> addFeedback(String workId, WorkFeedbackModel feedback) async {
    _inMemoryFeedback.putIfAbsent(workId, () => []).insert(0, feedback);
    try {
      await _client.from('work_feedback').insert({
        'work_id': workId,
        'rating': feedback.rating,
        'comment': feedback.comment,
        'citizen_name': feedback.citizenName,
        'created_at': DateTime.now().toIso8601String(),
      });
    } catch (_) {
      // Non-blocking fallback if work_feedback table is not in schema cache
    }
  }
}
