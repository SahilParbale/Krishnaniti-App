import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/delta_sync_cache.dart';
import '../models/ward_provision_model.dart';

final wardProvisionsRepoProvider = Provider<WardProvisionsRepository>((ref) {
  return WardProvisionsRepository();
});

class WardProvisionsRepository {
  final SupabaseClient _client = SupabaseService.instance.client;
  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId =>
      (_tenantId != null && _tenantId!.trim().isNotEmpty)
          ? _tenantId!.trim()
          : AppConfig.defaultTenantId;
  String get _cacheKey => 'ward_provisions_$_resolvedTenantId';

  @visibleForTesting
  static Map<String, dynamic> buildProvisionInsertPayload(
    WardProvisionModel provision, {
    required String tenantId,
  }) {
    final cleanReqDate = provision.requestedDate.trim();
    final cleanSancDate = provision.sanctionedDate?.trim();
    return {
      'title': provision.title.trim(),
      'description': provision.description.trim(),
      'requested_amount': provision.requestedAmount,
      'sanctioned_amount': provision.sanctionedAmount,
      'requested_date': cleanReqDate.isNotEmpty ? cleanReqDate : null,
      'sanctioned_date': (cleanSancDate != null && cleanSancDate.isNotEmpty) ? cleanSancDate : null,
      'status': provision.status,
      'financial_year': provision.financialYear.trim(),
      'category': provision.category.trim(),
      'area': provision.area.trim(),
      'letter_reference': provision.letterReference.trim(),
      'tenant_id': tenantId.trim(),
      'created_at': DateTime.now().toIso8601String(),
    };
  }

  @visibleForTesting
  static Map<String, dynamic> buildProvisionUpdatePayload(WardProvisionModel updatedProvision) {
    final cleanReqDate = updatedProvision.requestedDate.trim();
    final cleanSancDate = updatedProvision.sanctionedDate?.trim();
    return {
      'title': updatedProvision.title.trim(),
      'description': updatedProvision.description.trim(),
      'requested_amount': updatedProvision.requestedAmount,
      'sanctioned_amount': updatedProvision.sanctionedAmount,
      'requested_date': cleanReqDate.isNotEmpty ? cleanReqDate : null,
      'sanctioned_date': (cleanSancDate != null && cleanSancDate.isNotEmpty) ? cleanSancDate : null,
      'status': updatedProvision.status,
      'financial_year': updatedProvision.financialYear.trim(),
      'category': updatedProvision.category.trim(),
      'area': updatedProvision.area.trim(),
      'letter_reference': updatedProvision.letterReference.trim(),
    };
  }

  Future<List<WardProvisionModel>> getProvisions({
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
          .map((item) => WardProvisionModel.fromJson(item as Map<String, dynamic>))
          .toList();

      if (query != null && query.trim().isNotEmpty) {
        final q = query.trim().toLowerCase();
        list = list.where((p) {
          return p.title.toLowerCase().contains(q) ||
              p.description.toLowerCase().contains(q) ||
              p.letterReference.toLowerCase().contains(q) ||
              p.area.toLowerCase().contains(q) ||
              p.category.toLowerCase().contains(q);
        }).toList();
      }

      return list;
    } catch (_) {
      return [];
    }
  }

  Future<WardProvisionModel?> getProvisionById(String id) async {
    try {
      var query = _client.from('ward_provisions').select('*').eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.maybeSingle();
      if (response == null) return null;
      return WardProvisionModel.fromJson(response);
    } catch (_) {
      return null;
    }
  }

  Future<WardProvisionModel> addProvision(WardProvisionModel provision) async {
    final payload = buildProvisionInsertPayload(provision, tenantId: _resolvedTenantId);

    final res = await _client.from('ward_provisions').insert(payload).select().single();
    await DeltaSyncCache.clear(_cacheKey);
    return WardProvisionModel.fromJson(res);
  }

  Future<WardProvisionModel> updateProvision(WardProvisionModel updatedProvision) async {
    final payload = buildProvisionUpdatePayload(updatedProvision);

    var query = _client.from('ward_provisions').update(payload).eq('id', updatedProvision.id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
    return updatedProvision;
  }

  Future<bool> deleteProvision(String id) async {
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

  Future<Map<String, dynamic>> getStatistics({String? year}) async {
    final list = await getProvisions(year: year);
    final totalCount = list.length;
    final totalRequested = list.fold<double>(0.0, (acc, p) => acc + p.requestedAmount);
    final totalSanctioned = list.fold<double>(0.0, (acc, p) => acc + (p.sanctionedAmount ?? 0.0));
    final approvedCount = list.where((p) => p.status == 'Approved').length;
    final pendingCount = list.where((p) => p.status == 'Pending').length;

    return {
      'totalCount': totalCount,
      'totalRequested': totalRequested,
      'totalSanctioned': totalSanctioned,
      'approvedCount': approvedCount,
      'pendingCount': pendingCount,
    };
  }
}
