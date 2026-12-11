import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/delta_sync_cache.dart';
import '../../core/services/supabase_service.dart';
import '../models/social_organization_model.dart';

final socialOrgRepoProvider = Provider<SocialOrganizationRepository>((ref) {
  return SocialOrganizationRepository();
});

class SocialOrganizationRepository {
  final SupabaseClient _client = SupabaseService.instance.client;
  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId =>
      (_tenantId != null && _tenantId!.trim().isNotEmpty)
          ? _tenantId!.trim()
          : AppConfig.defaultTenantId;
  String get _cacheKey => 'social_organization_${_resolvedTenantId}';

  /// Builds the `public.social_organizations` insert/update payload matching Web `SocialOrganizations.tsx`.
  @visibleForTesting
  static Map<String, dynamic> buildOrganizationPayload(
    SocialOrganizationModel org, {
    String? tenantId,
    bool forUpdate = false,
  }) {
    final mainName = org.name.trim().isNotEmpty
        ? org.name.trim()
        : ((org.nameMarathi ?? '').trim().isNotEmpty
            ? org.nameMarathi!.trim()
            : (org.nameEnglish ?? '').trim());
    final nameMarathi = (org.nameMarathi ?? '').trim().isNotEmpty
        ? org.nameMarathi!.trim()
        : mainName;
    final nameEnglish = (org.nameEnglish ?? '').trim().isNotEmpty
        ? org.nameEnglish!.trim()
        : mainName;
    final parsedYear = int.tryParse(org.establishedYear.trim());
    final effectiveType = org.type.trim().isNotEmpty ? org.type.trim() : 'ngo';
    final effectiveStatus = org.status.trim().isNotEmpty ? org.status.trim() : 'Active';

    return {
      'name': mainName,
      'name_marathi': nameMarathi,
      'name_english': nameEnglish,
      'type': effectiveType,
      'president_name': org.presidentName.trim(),
      'president_mobile': org.presidentMobile.trim(),
      'members_count': org.membersCount,
      'area': org.area.trim(),
      'established_year': parsedYear,
      'support_received': org.supportReceived.trim(),
      'events_conducted': org.eventsConducted.map((e) => e.toJson()).toList(),
      'description': org.description.trim(),
      'status': effectiveStatus,
      if (!forUpdate && tenantId != null && tenantId.trim().isNotEmpty)
        'tenant_id': tenantId.trim(),
    };
  }

  Future<List<SocialOrganizationModel>> getOrganizations({
    String? type,
    String? area,
    String? searchQuery,
    String? query,
    String? status,
  }) async {
    final effectiveQuery = query ?? searchQuery;
    try {
      Future<List<Map<String, dynamic>>> fetchFromRemote() async {
        var dbQuery = _client.from('social_organizations').select('*');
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

      var list = <SocialOrganizationModel>[];
      for (final item in rawRows) {
        try {
          list.add(SocialOrganizationModel.fromJson(Map<String, dynamic>.from(item)));
        } catch (_) {}
      }

      if (type != null && type.isNotEmpty && type.toLowerCase() != 'all') {
        final targetType = type.trim().toLowerCase();
        list = list.where((o) => o.type.trim().toLowerCase() == targetType).toList();
      }

      if (area != null && area.isNotEmpty && area.toLowerCase() != 'all') {
        final targetArea = area.trim().toLowerCase();
        list = list.where((o) => o.area.trim().toLowerCase().contains(targetArea)).toList();
      }

      if (status != null && status.isNotEmpty && status.toLowerCase() != 'all') {
        final targetStatus = status.trim().toLowerCase();
        list = list.where((o) => o.status.trim().toLowerCase() == targetStatus).toList();
      }

      if (effectiveQuery != null && effectiveQuery.trim().isNotEmpty) {
        final q = effectiveQuery.trim().toLowerCase();
        list = list.where((o) {
          return o.name.toLowerCase().contains(q) ||
              (o.nameMarathi?.toLowerCase().contains(q) ?? false) ||
              (o.nameEnglish?.toLowerCase().contains(q) ?? false) ||
              o.presidentName.toLowerCase().contains(q) ||
              o.presidentMobile.toLowerCase().contains(q) ||
              o.area.toLowerCase().contains(q);
        }).toList();
      }

      return list;
    } catch (_) {
      return [];
    }
  }

  Future<SocialOrganizationModel?> getOrganizationById(String id) async {
    try {
      var query = _client.from('social_organizations').select('*').eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.maybeSingle();
      if (response == null) return null;
      return SocialOrganizationModel.fromJson(response);
    } catch (_) {
      return null;
    }
  }

  Future<SocialOrganizationModel> addOrganization(SocialOrganizationModel org) async {
    final payload = buildOrganizationPayload(
      org,
      tenantId: _resolvedTenantId,
      forUpdate: false,
    );

    final res = await _client
        .from('social_organizations')
        .insert(payload)
        .select()
        .single();

    await DeltaSyncCache.clear(_cacheKey);
    return SocialOrganizationModel.fromJson(res);
  }

  Future<void> updateOrganization(SocialOrganizationModel org) async {
    final payload = buildOrganizationPayload(
      org,
      tenantId: _resolvedTenantId,
      forUpdate: true,
    );
    var query = _client.from('social_organizations').update(payload).eq('id', org.id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
  }

  Future<void> deleteOrganization(String id) async {
    var query = _client.from('social_organizations').delete().eq('id', id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
  }

  Future<void> addEvent(String orgId, SocialOrgEventModel event) async {
    final org = await getOrganizationById(orgId);
    if (org != null) {
      final updatedEvents = [event, ...org.eventsConducted];
      var query = _client.from('social_organizations').update({
        'events_conducted': updatedEvents.map((e) => e.toJson()).toList(),
      }).eq('id', orgId);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      await query;
      await DeltaSyncCache.clear(_cacheKey);
    }
  }

  Future<void> deleteEvent(String orgId, String eventId) async {
    final org = await getOrganizationById(orgId);
    if (org != null) {
      final updatedEvents = org.eventsConducted.where((e) => e.id != eventId).toList();
      var query = _client.from('social_organizations').update({
        'events_conducted': updatedEvents.map((e) => e.toJson()).toList(),
      }).eq('id', orgId);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      await query;
      await DeltaSyncCache.clear(_cacheKey);
    }
  }

  Future<Map<String, int>> getOrganizationStats() async {
    final list = await getOrganizations();
    int total = list.length;
    int ngos = 0;
    int sports = 0;
    int mandals = 0;

    for (final o in list) {
      if (o.type == 'ngo') {
        ngos++;
      } else if (o.type == 'sports_cricket') {
        sports++;
      } else if (o.type == 'ganpati_mandal' || o.type == 'navratri_mandal') {
        mandals++;
      }
    }

    return {
      'total': total,
      'ngos': ngos,
      'sports': sports,
      'mandals': mandals,
    };
  }
}
