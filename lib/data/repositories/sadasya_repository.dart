import 'dart:async';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/localization/app_translations.dart';
import '../../core/services/supabase_service.dart';
import '../../core/utils/server_time_service.dart';
import '../../core/services/delta_sync_cache.dart';
import '../models/sadasya_model.dart';

class SadasyaRepository {
  final SupabaseClient _client = SupabaseService.instance.client;
  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId =>
      (_tenantId != null && _tenantId!.trim().isNotEmpty)
          ? _tenantId!.trim()
          : AppConfig.defaultTenantId;
  String get _cacheKey => 'sadasya_$_resolvedTenantId';

  /// Extracts local 10 digits when available so mobile fields never double-prefix `+91`.
  @visibleForTesting
  static String extractLocalMobileDigits(String raw) {
    final digits = AppTranslations.normalizeAsciiDigits(raw)
        .replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length > 10 && digits.startsWith('91')) {
      return digits.substring(digits.length - 10);
    }
    return digits;
  }

  /// Normalizes mobile into `+91 <10 digits>` (matching Web SadasyaList) or trimmed string.
  @visibleForTesting
  static String formatMobileForDb(String raw) {
    final trimmed = AppTranslations.normalizeAsciiDigits(raw.trim());
    if (trimmed.isEmpty) return '';
    final local = extractLocalMobileDigits(trimmed);
    if (local.length == 10) return '+91 $local';
    return trimmed;
  }

  /// Builds the exact `public.sadasya` insert/update payload matching Web `SadasyaList.tsx`.
  @visibleForTesting
  static Map<String, dynamic> buildSadasyaPayload(
    SadasyaModel member, {
    String? tenantId,
    bool includeTenantId = true,
  }) {
    final cleanName = member.name.trim();
    final cleanGender = member.gender.trim();
    final parsedLinkedVoter = member.linkedVoterId != null
        ? int.tryParse(member.linkedVoterId!.trim())
        : null;

    final payload = <String, dynamic>{
      'name': cleanName,
      if (member.nameMarathi != null && member.nameMarathi!.trim().isNotEmpty)
        'name_marathi': member.nameMarathi!.trim(),
      if (member.nameEnglish != null && member.nameEnglish!.trim().isNotEmpty)
        'name_english': member.nameEnglish!.trim(),
      'mobile': formatMobileForDb(member.mobile),
      'age': member.age,
      'gender': cleanGender.isNotEmpty ? cleanGender : null,
      'ward': (member.ward ?? '').trim(),
      'area': (member.area ?? '').trim(),
      'address': member.address.trim(),
      if (member.addressMarathi != null && member.addressMarathi!.trim().isNotEmpty)
        'address_marathi': member.addressMarathi!.trim(),
      if (member.addressEnglish != null && member.addressEnglish!.trim().isNotEmpty)
        'address_english': member.addressEnglish!.trim(),
      if (includeTenantId) ...{
        'is_voter': member.isVoter,
        if (member.voterId != null && member.voterId!.trim().isNotEmpty)
          'voter_id': member.voterId!.trim(),
        if (parsedLinkedVoter != null) 'linked_voter_id': parsedLinkedVoter,
        'status': member.status.trim().isNotEmpty ? member.status.trim() : 'Active',
        if (tenantId != null && tenantId.trim().isNotEmpty) 'tenant_id': tenantId.trim(),
      } else ...{
        'updated_at': ServerTimeService.instance.nowUtcIso(),
      },
    };
    return payload;
  }

  Future<List<SadasyaModel>> getSadasyas({
    String? searchQuery,
    String? areaFilter,
    String? addressFilter,
    String? voterFilter,
  }) async {
    try {
      final response = await DeltaSyncCache.sync(_cacheKey, (_) async {
        var dbQuery = _client.from('sadasya').select('*');
        if (_tenantId != null && _tenantId!.isNotEmpty) {
          dbQuery = dbQuery.eq('tenant_id', _tenantId!);
        }
        final res = await dbQuery.order('created_at', ascending: false);
        return (res as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
      var list = (response as List<dynamic>)
          .map((item) => SadasyaModel.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();

      if (areaFilter != null && areaFilter.isNotEmpty && areaFilter != 'All') {
        list = list
            .where((s) => (s.area ?? '').toLowerCase() == areaFilter.toLowerCase())
            .toList();
      }

      if (voterFilter == 'voter') {
        list = list.where((s) => s.isVoter).toList();
      } else if (voterFilter == 'non-voter') {
        list = list.where((s) => !s.isVoter).toList();
      }

      if (addressFilter != null && addressFilter.isNotEmpty && addressFilter != 'All') {
        list = list.where((s) => s.address.toLowerCase().contains(addressFilter.toLowerCase())).toList();
      }

      if (searchQuery != null && searchQuery.trim().isNotEmpty) {
        final q = searchQuery.trim().toLowerCase();
        list = list.where((s) {
          final matchName = s.name.toLowerCase().contains(q) ||
              (s.nameMarathi?.toLowerCase().contains(q) ?? false) ||
              (s.nameEnglish?.toLowerCase().contains(q) ?? false);
          final matchMobile = s.mobile.contains(q);
          final matchArea = (s.area?.toLowerCase().contains(q) ?? false);
          final matchAddress = s.address.toLowerCase().contains(q);
          return matchName || matchMobile || matchArea || matchAddress;
        }).toList();
      }

      return list;
    } catch (_) {
      return [];
    }
  }

  Future<SadasyaModel?> getSadasyaById(String id) async {
    try {
      var query = _client.from('sadasya').select('*').eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.maybeSingle();
      if (response != null) {
        return SadasyaModel.fromJson(response);
      }
    } catch (_) {}
    return null;
  }

  Future<SadasyaModel> addSadasya(SadasyaModel member) async {
    final payload = buildSadasyaPayload(
      member,
      tenantId: _resolvedTenantId,
      includeTenantId: true,
    );

    final response = await _client.from('sadasya').insert(payload).select().single();
    await DeltaSyncCache.clear(_cacheKey);
    return SadasyaModel.fromJson(response);
  }

  Future<SadasyaModel> updateSadasya(SadasyaModel member) async {
    final payload = buildSadasyaPayload(
      member,
      tenantId: _resolvedTenantId,
      includeTenantId: false,
    );

    var query = _client.from('sadasya').update(payload).eq('id', member.id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    final response = await query.select().single();
    await DeltaSyncCache.clear(_cacheKey);
    return SadasyaModel.fromJson(response);
  }

  Future<void> deleteSadasya(String id) async {
    var query = _client.from('sadasya').delete().eq('id', id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
  }

  Future<Map<String, int>> getAreasWithCount() async {
    final list = await getSadasyas();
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
    final list = await getSadasyas();
    final total = list.length;
    final voters = list.where((s) => s.isVoter).length;
    final nonVoters = total - voters;
    final distinctAreas = list.map((s) => s.area).where((a) => a != null && a.isNotEmpty).toSet().length;

    return {
      'total': total,
      'voters': voters,
      'nonVoters': nonVoters,
      'areas': distinctAreas,
    };
  }
}

final sadasyaRepoProvider = Provider<SadasyaRepository>((ref) {
  return SadasyaRepository();
});
