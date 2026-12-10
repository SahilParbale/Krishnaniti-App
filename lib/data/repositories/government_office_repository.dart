import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/delta_sync_cache.dart';
import '../models/government_office_model.dart';

final governmentOfficeRepoProvider = Provider<GovernmentOfficeRepository>((ref) {
  return GovernmentOfficeRepository();
});

class GovernmentOfficeRepository {
  final SupabaseClient _client = SupabaseService.instance.client;
  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId =>
      (_tenantId != null && _tenantId!.trim().isNotEmpty)
          ? _tenantId!.trim()
          : AppConfig.defaultTenantId;
  String get _cacheKey => 'government_office_$_resolvedTenantId';

  /// Builds the exact Postgres insert/update payload matching Web `GovernmentService.addOffice`.
  @visibleForTesting
  static Map<String, dynamic> buildOfficeInsertPayload(
    GovernmentOfficeModel office, {
    required String tenantId,
    bool includeTenantId = true,
  }) {
    final payload = <String, dynamic>{
      if (includeTenantId) 'tenant_id': tenantId.trim(),
      'name': office.name.trim(),
      'address': office.address.trim(),
      'officer_name': office.officerName.trim(),
      'contact_number': office.contactNumber.trim(),
      'area': office.area.trim(),
    };
    if (office.latitude != null) payload['latitude'] = office.latitude;
    if (office.longitude != null) payload['longitude'] = office.longitude;
    return payload;
  }

  Future<List<GovernmentOfficeModel>> getOffices({
    String? category,
    String? area,
    bool? isEmergencyOnly,
    String? query,
  }) async {
    try {
      final response = await DeltaSyncCache.sync(_cacheKey, (_) async {
        var dbQuery = _client.from('government_offices').select('*');
        if (_tenantId != null && _tenantId!.isNotEmpty) {
          dbQuery = dbQuery.eq('tenant_id', _tenantId!);
        }
        final res = await dbQuery.order('created_at', ascending: false);
        return (res as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });

      var list = (response as List<dynamic>)
          .map((item) => GovernmentOfficeModel.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();

      if (category != null && category.isNotEmpty && category != 'All') {
        list = list
            .where((o) => o.category.toLowerCase() == category.toLowerCase())
            .toList();
      }

      if (area != null && area.isNotEmpty && area != 'All') {
        list = list
            .where((o) => o.area.toLowerCase() == area.toLowerCase())
            .toList();
      }

      if (isEmergencyOnly == true) {
        list = list.where((o) => o.isEmergency).toList();
      }

      if (query != null && query.trim().isNotEmpty) {
        final q = query.trim().toLowerCase();
        list = list.where((o) {
          return o.name.toLowerCase().contains(q) ||
              o.officerName.toLowerCase().contains(q) ||
              o.contactNumber.toLowerCase().contains(q) ||
              o.address.toLowerCase().contains(q) ||
              o.area.toLowerCase().contains(q);
        }).toList();
      }

      return list;
    } catch (_) {
      return [];
    }
  }

  Future<GovernmentOfficeModel?> getOfficeById(String id) async {
    try {
      var query = _client.from('government_offices').select('*').eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.maybeSingle();
      if (response == null) return null;
      return GovernmentOfficeModel.fromJson(response);
    } catch (_) {
      return null;
    }
  }

  Future<GovernmentOfficeModel> addOffice(GovernmentOfficeModel office) async {
    final payload = buildOfficeInsertPayload(office, tenantId: _resolvedTenantId);

    final res = await _client
        .from('government_offices')
        .insert(payload)
        .select()
        .single();
    await DeltaSyncCache.clear(_cacheKey);

    return GovernmentOfficeModel.fromJson(res);
  }

  Future<GovernmentOfficeModel> updateOffice(GovernmentOfficeModel office) async {
    final payload = buildOfficeInsertPayload(
      office,
      tenantId: _resolvedTenantId,
      includeTenantId: false,
    );
    var query = _client.from('government_offices').update(payload).eq('id', office.id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
    return office;
  }

  Future<bool> deleteOffice(String id) async {
    try {
      var query = _client.from('government_offices').delete().eq('id', id);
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
}
