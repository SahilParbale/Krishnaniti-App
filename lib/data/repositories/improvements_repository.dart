import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/delta_sync_cache.dart';
import '../models/improvement_model.dart';

final improvementsRepoProvider = Provider<ImprovementsRepository>((ref) {
  return ImprovementsRepository();
});

class ImprovementsRepository {
  final SupabaseClient _client = SupabaseService.instance.client;
  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId =>
      (_tenantId != null && _tenantId!.trim().isNotEmpty)
          ? _tenantId!.trim()
          : AppConfig.defaultTenantId;
  String get _cacheKey => 'improvements_$_resolvedTenantId';

  @visibleForTesting
  static Map<String, dynamic> buildImprovementInsertPayload(
    ImprovementModel improvement, {
    required String tenantId,
  }) {
    final cleanDate = improvement.completionDate?.trim();
    return {
      'title': improvement.title.trim(),
      'description': improvement.description.trim(),
      'location': improvement.location.trim(),
      'area': improvement.area.trim(),
      'status': improvement.status,
      'completion_date': (cleanDate != null && cleanDate.isNotEmpty) ? cleanDate : null,
      'votes': improvement.votes,
      'metadata': {
        'people_benefited': improvement.peopleBenefited?.toString() ?? '',
        if (improvement.estimatedBudget != null) 'estimated_budget': improvement.estimatedBudget,
      },
      'tenant_id': tenantId.trim(),
      'created_at': DateTime.now().toIso8601String(),
    };
  }

  Future<List<ImprovementModel>> getImprovements({
    String? status,
    String? area,
    String? query,
  }) async {
    try {
      final response = await DeltaSyncCache.sync(_cacheKey, (_) async {
        var dbQuery = _client.from('improvements').select('*');
        if (_tenantId != null && _tenantId!.isNotEmpty) {
          dbQuery = dbQuery.eq('tenant_id', _tenantId!);
        }
        if (status != null && status.isNotEmpty && status != 'All') {
          dbQuery = dbQuery.eq('status', status);
        }
        if (area != null && area.isNotEmpty && area != 'All') {
          dbQuery = dbQuery.eq('area', area);
        }
        final res = await dbQuery.order('votes', ascending: false);
        return (res as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
      var list = (response as List<dynamic>)
          .map((item) => ImprovementModel.fromJson(item as Map<String, dynamic>))
          .toList();

      if (query != null && query.trim().isNotEmpty) {
        final q = query.trim().toLowerCase();
        list = list.where((i) {
          return i.title.toLowerCase().contains(q) ||
              i.description.toLowerCase().contains(q) ||
              i.location.toLowerCase().contains(q);
        }).toList();
      }

      return list;
    } catch (_) {
      return [];
    }
  }

  Future<ImprovementModel?> getImprovementById(String id) async {
    try {
      var query = _client.from('improvements').select('*').eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.maybeSingle();
      if (response == null) return null;
      return ImprovementModel.fromJson(response);
    } catch (_) {
      return null;
    }
  }

  Future<ImprovementModel> addImprovement(ImprovementModel improvement) async {
    final payload = buildImprovementInsertPayload(improvement, tenantId: _resolvedTenantId);

    final res = await _client.from('improvements').insert(payload).select().single();
    await DeltaSyncCache.clear(_cacheKey);
    return ImprovementModel.fromJson(res);
  }

  Future<ImprovementModel> updateImprovement(ImprovementModel updated) async {
    final cleanDate = updated.completionDate?.trim();
    final payload = {
      'title': updated.title.trim(),
      'description': updated.description.trim(),
      'location': updated.location.trim(),
      'area': updated.area.trim(),
      'status': updated.status,
      'completion_date': (cleanDate != null && cleanDate.isNotEmpty) ? cleanDate : null,
      'votes': updated.votes,
      'metadata': {
        'people_benefited': updated.peopleBenefited?.toString() ?? '',
        if (updated.estimatedBudget != null) 'estimated_budget': updated.estimatedBudget,
      },
    };

    var query = _client.from('improvements').update(payload).eq('id', updated.id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
    return updated;
  }

  Future<bool> deleteImprovement(String id) async {
    try {
      var query = _client.from('improvements').delete().eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      await query;
      await DeltaSyncCache.clear(_cacheKey);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<int> voteImprovement(String id) async {
    try {
      final item = await getImprovementById(id);
      if (item != null) {
        final newVotes = item.votes + 1;
        var query = _client.from('improvements').update({'votes': newVotes}).eq('id', id);
        if (_tenantId != null && _tenantId!.isNotEmpty) {
          query = query.eq('tenant_id', _tenantId!);
        }
        await query;
        await DeltaSyncCache.clear(_cacheKey);
        return newVotes;
      }
    } catch (_) {}
    return 0;
  }
}
