import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/delta_sync_cache.dart';
import '../models/scheme_model.dart';

final schemesRepoProvider = Provider((ref) => SchemesRepository());

class SchemesRepository {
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

  @visibleForTesting
  static Map<String, dynamic> buildApplicationInsertPayload(
    SchemeApplicationModel app, {
    required String tenantId,
  }) {
    return app.toJson(tenantId: tenantId);
  }

  // -------------------------------------------------------------
  // SCHEMES CRUD
  // -------------------------------------------------------------

  Future<List<SchemeModel>> getSchemes() async {
    final cacheKey = 'schemes_$_resolvedTenantId';
    try {
      var query = _client.from('schemes').select('*');
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final res = await query.order('created_at', ascending: false);
      final rows = (res as List<dynamic>)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      await DeltaSyncCache.clear(cacheKey);
      await DeltaSyncCache.mergeAndSave(
        cacheKey,
        const [],
        rows,
        updatedField: 'created_at',
      );
      return rows.map(SchemeModel.fromJson).toList();
    } catch (_) {
      final cached = await DeltaSyncCache.load(cacheKey);
      return cached.rows.map(SchemeModel.fromJson).toList();
    }
  }

  Future<SchemeModel> createScheme(SchemeModel scheme) async {
    final payload = scheme.toJson();
    payload['tenant_id'] = _resolvedTenantId;
    final response = await _client.from('schemes').insert(payload).select().single();
    await DeltaSyncCache.clear('schemes_$_resolvedTenantId');
    return SchemeModel.fromJson(response);
  }

  Future<void> updateScheme(SchemeModel scheme) async {
    final payload = scheme.toJson();
    var query = _client.from('schemes').update(payload).eq('id', scheme.id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear('schemes_$_resolvedTenantId');
  }

  Future<void> deleteScheme(int id) async {
    var query = _client.from('schemes').delete().eq('id', id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear('schemes_$_resolvedTenantId');
  }

  // -------------------------------------------------------------
  // SCHEME APPLICATIONS CRUD
  // -------------------------------------------------------------

  Future<List<SchemeApplicationModel>> getApplications() async {
    try {
      var query = _client.from('scheme_applications').select('*, schemes(name)');
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.order('created_at', ascending: false);
      final list = (response as List<dynamic>)
          .map((item) => SchemeApplicationModel.fromJson(item as Map<String, dynamic>))
          .toList();
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<SchemeApplicationModel> createApplication(SchemeApplicationModel app) async {
    final payload = buildApplicationInsertPayload(app, tenantId: _resolvedTenantId);
    final response = await _client.from('scheme_applications').insert(payload).select('*, schemes(name)').single();
    return SchemeApplicationModel.fromJson(response);
  }

  Future<void> updateApplicationStatus(
    int id,
    String status, {
    String? benefit,
    String? rejectionReason,
    String? notes,
  }) async {
    try {
      final payload = <String, dynamic>{'status': status};
      if (benefit != null) payload['benefit'] = benefit;
      if (rejectionReason != null) payload['rejection_reason'] = rejectionReason;
      if (notes != null) payload['notes'] = notes;

      var query = _client.from('scheme_applications').update(payload).eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      await query;
    } catch (_) {}
  }

  Future<void> deleteApplication(int id) async {
    try {
      var query = _client.from('scheme_applications').delete().eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      await query;
    } catch (_) {}
  }
}
