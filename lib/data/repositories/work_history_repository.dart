import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/delta_sync_cache.dart';
import '../../core/utils/db_payload_utils.dart';
import '../models/work_history_model.dart';

final workHistoryRepoProvider = Provider<WorkHistoryRepository>((ref) {
  return WorkHistoryRepository();
});

class WorkHistoryRepository {
  final SupabaseClient _client = SupabaseService.instance.client;

  String? get _tenantId => SupabaseService.instance.activeTenantId;
  final Map<String, List<WorkFeedbackModel>> _inMemoryFeedback = {};

  Future<List<WorkHistoryModel>> getWorks() async {
    try {
      final cacheKey = 'works_${_tenantId ?? 'default'}';
      final rawList = await DeltaSyncCache.sync(
        cacheKey,
        (lastSyncedAt) async {
          var query = _client.from('works').select('*');
          if (_tenantId != null && _tenantId!.isNotEmpty) {
            query = query.eq('tenant_id', _tenantId!);
          }
          if (lastSyncedAt != null) {
            query = query.gt('created_at', lastSyncedAt);
          }
          final response = await query.order('created_at', ascending: false);
          return (response as List<dynamic>)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        },
        updatedField: 'created_at',
      );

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
        final rawImg = map['image_url']?.toString() ?? '';
        if (rawImg.isNotEmpty) {
          map['image_url'] = SupabaseService.instance.resolveStorageUrl(rawImg);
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

  Future<String> uploadImageBytes(Uint8List bytes, String fileName) {
    return SupabaseService.instance.uploadBytes(
      bucket: 'app-assets',
      module: 'works',
      bytes: bytes,
      fileName: fileName,
    );
  }

  Future<WorkHistoryModel> addWork(WorkHistoryModel work) async {
    final payload = {
      'title': work.title,
      'description': work.description,
      'location': work.location,
      'area': work.area,
      'status': work.status,
      'amount': work.amount ?? 0,
      'completion_date': DbPayloadUtils.nullableDate(work.date),
      if (work.imageUrl != null && work.imageUrl!.trim().isNotEmpty)
        'image_url': work.imageUrl!.trim(),
      'metadata': {
        if (work.peopleBenefited != null) 'people_benefited': work.peopleBenefited,
      },
      if (_tenantId != null && _tenantId!.isNotEmpty) 'tenant_id': _tenantId,
      'created_at': DateTime.now().toIso8601String(),
    };

    final res = await _client.from('works').insert(payload).select().single();
    await DeltaSyncCache.clear('works_${_tenantId ?? 'default'}');
    return WorkHistoryModel.fromJson(Map<String, dynamic>.from(res));
  }

  Future<WorkHistoryModel> updateWork(WorkHistoryModel updatedWork) async {
    final payload = {
      'title': updatedWork.title,
      'description': updatedWork.description,
      'location': updatedWork.location,
      'area': updatedWork.area,
      'status': updatedWork.status,
      'amount': updatedWork.amount ?? 0,
      'completion_date': DbPayloadUtils.nullableDate(updatedWork.date),
      if (updatedWork.imageUrl != null && updatedWork.imageUrl!.trim().isNotEmpty)
        'image_url': updatedWork.imageUrl!.trim(),
      'metadata': {
        if (updatedWork.peopleBenefited != null) 'people_benefited': updatedWork.peopleBenefited,
      },
    };

    var query = _client.from('works').update(payload).eq('id', updatedWork.id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear('works_${_tenantId ?? 'default'}');
    return updatedWork;
  }

  Future<bool> deleteWork(String id) async {
    var query = _client.from('works').delete().eq('id', id);
    if (_tenantId != null) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear('works_${_tenantId ?? 'default'}');
    return true;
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
