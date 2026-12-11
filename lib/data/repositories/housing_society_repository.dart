import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/delta_sync_cache.dart';
import '../../core/services/supabase_service.dart';
import '../models/housing_society_model.dart';

final housingSocietyRepoProvider = Provider<HousingSocietyRepository>((ref) {
  return HousingSocietyRepository();
});

class HousingSocietyRepository {
  final SupabaseClient _client = SupabaseService.instance.client;
  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId =>
      (_tenantId != null && _tenantId!.trim().isNotEmpty)
          ? _tenantId!.trim()
          : AppConfig.defaultTenantId;
  String get _cacheKey => 'housing_society_${_resolvedTenantId}';

  /// Builds the `public.housing_societies` insert/update payload matching Web `HousingSocieties.tsx`.
  @visibleForTesting
  static Map<String, dynamic> buildSocietyPayload(
    HousingSocietyModel society, {
    String? tenantId,
    bool forUpdate = false,
  }) {
    final mainName = society.name.trim().isNotEmpty
        ? society.name.trim()
        : ((society.nameMarathi ?? '').trim().isNotEmpty
            ? society.nameMarathi!.trim()
            : (society.nameEnglish ?? '').trim());
    final nameMarathi = (society.nameMarathi ?? '').trim().isNotEmpty
        ? society.nameMarathi!.trim()
        : mainName;
    final nameEnglish = (society.nameEnglish ?? '').trim().isNotEmpty
        ? society.nameEnglish!.trim()
        : mainName;
    final effectiveStatus = society.status.trim().isNotEmpty ? society.status.trim() : 'Active';

    return {
      'name': mainName,
      'name_marathi': nameMarathi,
      'name_english': nameEnglish,
      'chairman_name': society.chairmanName.trim(),
      'chairman_mobile': society.chairmanMobile.trim(),
      'secretary_name': society.secretaryName.trim(),
      'secretary_mobile': society.secretaryMobile.trim(),
      'voter_count': society.voterCount,
      'favourable_voter_count': society.favourableVoterCount,
      'area': society.area.trim(),
      'address': society.address.trim(),
      'notes': society.notes.trim(),
      'status': effectiveStatus,
      if (!forUpdate && tenantId != null && tenantId.trim().isNotEmpty)
        'tenant_id': tenantId.trim(),
    };
  }

  Future<List<HousingSocietyModel>> getSocieties({
    String? searchQuery,
    String? area,
    String? areaFilter,
    String? status,
  }) async {
    final effectiveArea = area ?? areaFilter;
    try {
      Future<List<Map<String, dynamic>>> fetchFromRemote() async {
        var dbQuery = _client.from('housing_societies').select('*');
        if (_tenantId != null && _tenantId!.isNotEmpty) {
          dbQuery = dbQuery.eq('tenant_id', _tenantId!);
        }
        try {
          final res = await dbQuery.order('created_at', ascending: false);
          return (res as List<dynamic>)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        } catch (_) {
          final res = await dbQuery;
          return (res as List<dynamic>)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }

      List<Map<String, dynamic>> rawRows;
      try {
        final remoteRows = await fetchFromRemote();
        await DeltaSyncCache.clear(_cacheKey);
        rawRows = await DeltaSyncCache.mergeAndSave(_cacheKey, const [], remoteRows);
      } catch (_) {
        final cached = await DeltaSyncCache.load(_cacheKey);
        rawRows = cached.rows;
      }

      var list = <HousingSocietyModel>[];
      for (final item in rawRows) {
        try {
          list.add(HousingSocietyModel.fromJson(Map<String, dynamic>.from(item)));
        } catch (_) {}
      }

      if (effectiveArea != null &&
          effectiveArea.trim().isNotEmpty &&
          effectiveArea.trim().toLowerCase() != 'all') {
        final targetArea = effectiveArea.trim().toLowerCase();
        list = list.where((s) => s.area.trim().toLowerCase().contains(targetArea)).toList();
      }

      if (status != null &&
          status.trim().isNotEmpty &&
          status.trim().toLowerCase() != 'all') {
        final targetStatus = status.trim().toLowerCase();
        list = list.where((s) => s.status.trim().toLowerCase() == targetStatus).toList();
      }

      if (searchQuery != null && searchQuery.trim().isNotEmpty) {
        final q = searchQuery.trim().toLowerCase();
        list = list.where((s) {
          return s.name.toLowerCase().contains(q) ||
              (s.nameMarathi?.toLowerCase().contains(q) ?? false) ||
              (s.nameEnglish?.toLowerCase().contains(q) ?? false) ||
              s.chairmanName.toLowerCase().contains(q) ||
              s.secretaryName.toLowerCase().contains(q) ||
              s.chairmanMobile.toLowerCase().contains(q) ||
              s.secretaryMobile.toLowerCase().contains(q) ||
              s.area.toLowerCase().contains(q);
        }).toList();
      }

      return list;
    } catch (_) {
      return [];
    }
  }

  Future<List<String>> getUniqueAreas() async {
    try {
      final societies = await getSocieties();
      final areas = societies.map((s) => s.area.trim()).where((a) => a.isNotEmpty).toSet().toList();
      areas.sort();
      return ['All', ...areas];
    } catch (_) {
      return ['All'];
    }
  }

  Future<HousingSocietyModel?> getSocietyById(String id) async {
    try {
      var query = _client.from('housing_societies').select('*').eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.maybeSingle();
      if (response == null) return null;
      return HousingSocietyModel.fromJson(response);
    } catch (_) {
      return null;
    }
  }

  Future<HousingSocietyModel> addSociety(HousingSocietyModel society) async {
    final data = buildSocietyPayload(
      society,
      tenantId: _resolvedTenantId,
      forUpdate: false,
    );

    final res = await _client
        .from('housing_societies')
        .insert(data)
        .select()
        .single();

    await DeltaSyncCache.clear(_cacheKey);
    return HousingSocietyModel.fromJson(res);
  }

  Future<void> updateSociety(HousingSocietyModel society) async {
    final data = buildSocietyPayload(
      society,
      tenantId: _resolvedTenantId,
      forUpdate: true,
    );
    var query = _client.from('housing_societies').update(data).eq('id', society.id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
  }

  Future<void> deleteSociety(String id) async {
    var query = _client.from('housing_societies').delete().eq('id', id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
  }

  Future<Map<String, dynamic>> getStatistics() async {
    final list = await getSocieties();
    final totalSocieties = list.length;
    final totalVoters = list.fold<int>(0, (sum, s) => sum + s.voterCount);
    final totalFavourable = list.fold<int>(0, (sum, s) => sum + s.favourableVoterCount);
    final avgSupport = totalVoters > 0 ? ((totalFavourable / totalVoters) * 100).round() : 0;
    final activeCount = list.where((s) => s.status == 'Active').length;

    return {
      'total': totalSocieties,
      'voters': totalVoters,
      'favourable': totalFavourable,
      'supportPercentage': avgSupport,
      'active': activeCount,
    };
  }
}
