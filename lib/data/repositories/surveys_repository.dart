import 'dart:async';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/supabase_service.dart';
import '../../core/utils/server_time_service.dart';
import '../../core/services/delta_sync_cache.dart';
import '../models/survey_model.dart';

class SurveysRepository {
  final SupabaseClient _client = SupabaseService.instance.client;
  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId =>
      (_tenantId != null && _tenantId!.trim().isNotEmpty)
          ? _tenantId!.trim()
          : AppConfig.defaultTenantId;
  String get _cacheKey => 'surveys_$_resolvedTenantId';

  /// Builds the `public.surveys` insert/update payload matching Web `CreateSurvey.tsx`.
  @visibleForTesting
  static Map<String, dynamic> buildSurveyPayload(
    SurveyModel survey, {
    String? tenantId,
    bool includeTenantId = true,
  }) {
    final payload = <String, dynamic>{
      'title': survey.title.trim(),
      'description': survey.description.trim(),
      'area': (survey.area ?? '').trim(),
      'questions': survey.questions.map((q) => q.toJson()).toList(),
      'target_sample_size': survey.targetSampleSize,
      'status': survey.status.trim().isNotEmpty ? survey.status.trim() : 'Active',
      if (includeTenantId && tenantId != null && tenantId.trim().isNotEmpty)
        'tenant_id': tenantId.trim(),
      if (!includeTenantId) 'updated_at': ServerTimeService.instance.nowUtcIso(),
    };
    return payload;
  }

  /// Builds the `public.survey_responses` insert payload matching Postgres schema.
  @visibleForTesting
  static Map<String, dynamic> buildResponsePayload(
    SurveyResponseModel response, {
    String? tenantId,
  }) {
    final parsedVoterId = response.voterId != null
        ? int.tryParse(response.voterId!.trim())
        : null;
    return {
      'survey_id': response.surveyId.trim(),
      if (parsedVoterId != null) 'voter_id': parsedVoterId,
      'answers': response.answers,
      if (tenantId != null && tenantId.trim().isNotEmpty)
        'tenant_id': tenantId.trim(),
    };
  }

  Future<List<SurveyModel>> getSurveys({
    String? searchQuery,
    String? areaFilter,
    String? statusFilter,
  }) async {
    try {
      final response = await DeltaSyncCache.sync(_cacheKey, (_) async {
        var dbQuery = _client.from('surveys').select('*');
        if (_tenantId != null && _tenantId!.isNotEmpty) {
          dbQuery = dbQuery.eq('tenant_id', _tenantId!);
        }
        final res = await dbQuery.order('created_at', ascending: false);
        return (res as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
      var list = (response as List<dynamic>)
          .map((item) => SurveyModel.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();

      if (areaFilter != null && areaFilter.isNotEmpty && areaFilter != 'All') {
        list = list
            .where((s) => (s.area ?? '').toLowerCase() == areaFilter.toLowerCase())
            .toList();
      }

      if (statusFilter != null && statusFilter.isNotEmpty && statusFilter != 'All') {
        list = list
            .where((s) => s.status.toLowerCase() == statusFilter.toLowerCase())
            .toList();
      }

      if (searchQuery != null && searchQuery.trim().isNotEmpty) {
        final q = searchQuery.trim().toLowerCase();
        list = list.where((s) {
          final matchTitle = s.title.toLowerCase().contains(q);
          final matchDesc = s.description.toLowerCase().contains(q);
          final matchArea = (s.area?.toLowerCase().contains(q) ?? false);
          return matchTitle || matchDesc || matchArea;
        }).toList();
      }

      return list;
    } catch (_) {
      return [];
    }
  }

  Future<SurveyModel?> getSurveyById(String id) async {
    try {
      var query = _client.from('surveys').select('*').eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.maybeSingle();
      if (response != null) {
        return SurveyModel.fromJson(response);
      }
    } catch (_) {}
    return null;
  }

  Future<List<SurveyResponseModel>> getSurveyResponses(String surveyId, {int limit = 100}) async {
    try {
      var query = _client
          .from('survey_responses')
          .select('id, survey_id, voter_id, answers, created_at')
          .eq('survey_id', surveyId)
          .order('created_at', ascending: false)
          .limit(limit);
      final response = await query;
      return (response as List<dynamic>)
          .map((item) => SurveyResponseModel.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<SurveyModel> addSurvey(SurveyModel survey) async {
    final payload = buildSurveyPayload(
      survey,
      tenantId: _resolvedTenantId,
      includeTenantId: true,
    );

    final response = await _client.from('surveys').insert(payload).select().single();
    await DeltaSyncCache.clear(_cacheKey);
    return SurveyModel.fromJson(response);
  }

  Future<SurveyModel> createSurvey(SurveyModel survey) => addSurvey(survey);

  Future<List<SurveyResponseModel>> getResponses(String surveyId) => getSurveyResponses(surveyId);

  Future<SurveyModel> updateSurvey(SurveyModel survey) async {
    final payload = buildSurveyPayload(
      survey,
      tenantId: _resolvedTenantId,
      includeTenantId: false,
    );

    var query = _client.from('surveys').update(payload).eq('id', survey.id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    final response = await query.select().single();
    await DeltaSyncCache.clear(_cacheKey);
    return SurveyModel.fromJson(response);
  }

  Future<void> deleteSurvey(String id) async {
    var query = _client.from('surveys').delete().eq('id', id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
  }

  Future<void> submitResponse(SurveyResponseModel response) async {
    final payload = buildResponsePayload(response, tenantId: _resolvedTenantId);
    await _client.from('survey_responses').insert(payload);
  }

  Future<Map<String, int>> getAreasWithCount() async {
    final list = await getSurveys();
    final Map<String, int> counts = {};
    for (final s in list) {
      if (s.area != null && s.area!.trim().isNotEmpty) {
        final a = s.area!.trim();
        counts[a] = (counts[a] ?? 0) + 1;
      }
    }
    return counts;
  }

  Future<Map<String, int>> getStats() async {
    final list = await getSurveys();
    final total = list.length;
    final active = list.where((s) => s.status == 'Active').length;
    final closed = list.where((s) => s.status == 'Closed').length;

    int totalResponses = 0;
    try {
      var query = _client.from('survey_responses').select('id');
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final res = await query.limit(500);
      totalResponses = (res as List).length;
    } catch (_) {}

    return {
      'total': total,
      'active': active,
      'closed': closed,
      'totalResponses': totalResponses,
    };
  }
}

final surveysRepoProvider = Provider<SurveysRepository>((ref) {
  return SurveysRepository();
});
