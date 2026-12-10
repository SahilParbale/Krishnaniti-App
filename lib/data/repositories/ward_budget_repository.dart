import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/delta_sync_cache.dart';
import '../models/ward_budget_model.dart';

final wardBudgetRepoProvider = Provider<WardBudgetRepository>((ref) {
  return WardBudgetRepository();
});

class WardBudgetRepository {
  final SupabaseClient _client = SupabaseService.instance.client;
  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId =>
      (_tenantId != null && _tenantId!.trim().isNotEmpty)
          ? _tenantId!.trim()
          : AppConfig.defaultTenantId;
  String get _cacheKey => 'ward_budget_$_resolvedTenantId';

  @visibleForTesting
  static Map<String, dynamic> buildBudgetInsertPayload(
    WardBudgetModel budget, {
    required String tenantId,
  }) {
    final cleanCat = budget.category.trim();
    return {
      'title': cleanCat.isNotEmpty ? cleanCat : 'Budget Provision',
      'financial_year': budget.financialYear.trim(),
      'category': cleanCat,
      'sanctioned_amount': budget.totalAllocation,
      'requested_amount': budget.utilizedAmount,
      'area': budget.area.trim(),
      'status': budget.status,
      'tenant_id': tenantId.trim(),
      'created_at': DateTime.now().toIso8601String(),
    };
  }

  Future<List<WardBudgetModel>> getBudgets({
    String? year,
    String? category,
    String? status,
    String? query,
  }) async {
    try {
      final response = await DeltaSyncCache.sync(_cacheKey, (_) async {
        var dbQuery = _client.from('ward_provisions').select('*');
        if (_tenantId != null && _tenantId!.isNotEmpty) {
          dbQuery = dbQuery.eq('tenant_id', _tenantId!);
        }
        if (year != null && year.isNotEmpty && year != 'All') {
          dbQuery = dbQuery.eq('financial_year', year);
        }
        if (category != null && category.isNotEmpty && category != 'All') {
          dbQuery = dbQuery.eq('category', category);
        }
        if (status != null && status.isNotEmpty && status != 'All') {
          dbQuery = dbQuery.eq('status', status);
        }
        final res = await dbQuery.order('created_at', ascending: false);
        return (res as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
      var list = (response as List<dynamic>)
          .map((item) => WardBudgetModel.fromJson(item as Map<String, dynamic>))
          .toList();

      if (query != null && query.trim().isNotEmpty) {
        final q = query.trim().toLowerCase();
        list = list.where((b) {
          return b.category.toLowerCase().contains(q) ||
              b.area.toLowerCase().contains(q) ||
              b.financialYear.toLowerCase().contains(q);
        }).toList();
      }

      return list;
    } catch (_) {
      return [];
    }
  }

  Future<WardBudgetModel?> getBudgetById(String id) async {
    try {
      var query = _client.from('ward_provisions').select('*').eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.maybeSingle();
      if (response == null) return null;
      return WardBudgetModel.fromJson(response);
    } catch (_) {
      return null;
    }
  }

  Future<WardBudgetModel> addBudget(WardBudgetModel budget) async {
    final payload = buildBudgetInsertPayload(budget, tenantId: _resolvedTenantId);

    final res = await _client.from('ward_provisions').insert(payload).select().single();
    await DeltaSyncCache.clear(_cacheKey);
    return WardBudgetModel.fromJson(res);
  }

  Future<WardBudgetModel> updateBudget(WardBudgetModel updatedBudget) async {
    final cleanCat = updatedBudget.category.trim();
    final payload = {
      'title': cleanCat.isNotEmpty ? cleanCat : 'Budget Provision',
      'financial_year': updatedBudget.financialYear.trim(),
      'category': cleanCat,
      'sanctioned_amount': updatedBudget.totalAllocation,
      'requested_amount': updatedBudget.utilizedAmount,
      'area': updatedBudget.area.trim(),
      'status': updatedBudget.status,
    };

    var query = _client.from('ward_provisions').update(payload).eq('id', updatedBudget.id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
    return updatedBudget;
  }

  Future<void> updateUtilization(String id, double newAmount) async {
    var query = _client.from('ward_provisions').update({
      'requested_amount': newAmount,
    }).eq('id', id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
  }

  Future<bool> deleteBudget(String id) async {
    try {
      var query = _client.from('ward_provisions').delete().eq('id', id);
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

  Future<Map<String, dynamic>> getBudgetSummary({String? year}) async {
    final list = await getBudgets(year: year);
    final totalAllocated = list.fold<double>(0.0, (acc, b) => acc + b.totalAllocation);
    final totalUtilized = list.fold<double>(0.0, (acc, b) => acc + b.utilizedAmount);
    final remaining = (totalAllocated - totalUtilized).clamp(0.0, double.infinity);
    final utilizationPct = totalAllocated > 0 ? ((totalUtilized / totalAllocated) * 100.0) : 0.0;

    return {
      'totalAllocated': totalAllocated,
      'totalUtilized': totalUtilized,
      'remaining': remaining,
      'utilizationPct': utilizationPct,
      'activeCategoriesCount': list.where((b) => b.status == 'Active').length,
    };
  }
}
