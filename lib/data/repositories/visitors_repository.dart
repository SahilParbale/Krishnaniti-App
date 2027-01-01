import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/delta_sync_cache.dart';
import '../../core/utils/server_time_service.dart';
import '../models/paginated_result.dart';
import '../models/visitor_model.dart';

class VisitorsRepository {
  final SupabaseClient _client = SupabaseService.instance.client;

  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId =>
      (_tenantId != null && _tenantId!.trim().isNotEmpty)
          ? _tenantId!.trim()
          : AppConfig.defaultTenantId;

  String get _cacheKey => 'visitors_$_resolvedTenantId';

  Future<List<VisitorModel>> getVisitors({
    String? search,
    String? purpose,
    String? area,
    DateTime? date,
  }) async {
    final cacheKey = _cacheKey;
    final cached = await DeltaSyncCache.load(cacheKey);
    try {
      // Fetch directly ordered by visit_date (visitors table may not have updated_at)
      var query = _client.from('visitors').select('*');
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }

      final response = await query.order('visit_date', ascending: false).limit(200);
      final freshRows = (response as List<dynamic>)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();

      await DeltaSyncCache.clear(cacheKey);
      await DeltaSyncCache.mergeAndSave(cacheKey, const [], freshRows);

      return freshRows.map((item) => VisitorModel.fromJson(item)).toList();
    } catch (e) {
      debugPrint('[VisitorsRepository] getVisitors error: $e');
      if (cached.rows.isNotEmpty) {
        return cached.rows.map((item) => VisitorModel.fromJson(item)).toList();
      }
      return [];
    }
  }

  Future<PaginatedResult<VisitorModel>> getPaginatedVisitors({
    int page = 1,
    int pageSize = 20,
    String? search,
    String? purpose,
    String? area,
    DateTime? date,
  }) async {
    try {
      var query = _client.from('visitors').select('*');

      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }

      if (purpose != null && purpose.isNotEmpty && purpose != 'All') {
        query = query.eq('purpose', purpose);
      }

      if (area != null && area.isNotEmpty && area != 'All') {
        query = query.eq('area', area);
      }

      if (search != null && search.trim().isNotEmpty) {
        final q = search.trim();
        query = query.or('name.ilike.%$q%,mobile.ilike.%$q%,purpose.ilike.%$q%,area.ilike.%$q%');
      }

      final zeroBasedPage = page > 0 ? page - 1 : 0;
      final start = zeroBasedPage * pageSize;
      final end = start + pageSize - 1;

      final response = await query
          .order('visit_date', ascending: false)
          .range(start, end)
          .count(CountOption.exact);

      final items = (response.data as List<dynamic>)
          .map((item) => VisitorModel.fromJson(item as Map<String, dynamic>))
          .toList();

      final total = response.count;

      return PaginatedResult<VisitorModel>(
        items: items,
        totalCount: total > 0 ? total : items.length,
        currentPage: page,
        pageSize: pageSize,
      );
    } catch (_) {
      return PaginatedResult<VisitorModel>(
        items: const <VisitorModel>[],
        totalCount: 0,
        currentPage: 1,
        pageSize: pageSize,
      );
    }
  }

  Future<int> getVisitorsCount() async {
    try {
      var query = _client.from('visitors').select('id');
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final res = await query.count(CountOption.exact);
      return res.count;
    } catch (_) {}
    return 0;
  }

  Future<VisitorModel?> addVisitor(VisitorModel visitor) async {
    try {
      // Omit `visit_date` on insert so PostgreSQL applies DEFAULT timezone('utc', now()) on the server.
      final payload = visitor.toJson(tenantId: _resolvedTenantId)..remove('visit_date');
      final response = await _client.from('visitors').insert(payload).select().single();
      await DeltaSyncCache.clear(_cacheKey);
      return VisitorModel.fromJson(response);
    } catch (e) {
      debugPrint('[VisitorsRepository] addVisitor error: $e');
      return null;
    }
  }

  Future<void> updateVisitor(String id, Map<String, dynamic> updates) async {
    try {
      // Refresh server-synced clock before updating when needed
      if (!ServerTimeService.instance.hasSynced) {
        await ServerTimeService.instance.getServerNowUtcIso();
      }
      var query = _client.from('visitors').update(updates).eq('id', id);

      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }

      await query;
      await DeltaSyncCache.clear(_cacheKey);
    } catch (_) {}
  }

  Future<void> deleteVisitor(String id) async {
    try {
      var query = _client.from('visitors').delete().eq('id', id);

      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }

      await query;
      await DeltaSyncCache.clear(_cacheKey);
    } catch (_) {}
  }
}

final visitorsRepoProvider = Provider<VisitorsRepository>((ref) {
  return VisitorsRepository();
});

