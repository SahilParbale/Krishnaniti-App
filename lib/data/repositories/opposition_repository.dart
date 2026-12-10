import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/delta_sync_cache.dart';
import '../../core/services/supabase_service.dart';
import '../models/opposition_model.dart';

final oppositionRepoProvider = Provider<OppositionRepository>((ref) => OppositionRepository());

class OppositionRepository {
  final SupabaseClient _client = SupabaseService.instance.client;
  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId =>
      (_tenantId != null && _tenantId!.trim().isNotEmpty)
          ? _tenantId!.trim()
          : AppConfig.defaultTenantId;
  String get _cacheKey => 'opposition_${_resolvedTenantId}';
  List<OppositionMemberModel> _cachedMembers = [];

  OppositionRepository();

  static const List<({String val, String en, String mr, String hi})> partySuggestions = [
    (val: 'INC', en: 'Congress (INC)', mr: 'काँग्रेस (INC)', hi: 'कांग्रेस (INC)'),
    (val: 'NCP', en: 'NCP', mr: 'राष्ट्रवादी (NCP)', hi: 'राकांपा (NCP)'),
    (val: 'UBT', en: 'Shiv Sena (UBT)', mr: 'शिवसेना (UBT)', hi: 'शिवसेना (UBT)'),
    (val: 'MNS', en: 'MNS', mr: 'मनसे (MNS)', hi: 'मनसे (MNS)'),
    (val: 'BJP', en: 'BJP', mr: 'भाजप (BJP)', hi: 'भाजपा (BJP)'),
    (val: 'Independent', en: 'Independent', mr: 'अपक्ष', hi: 'निर्दलीय'),
  ];

  static const List<String> candidacyStatuses = [
    'Declared',
    'Contesting',
    'Withdrawn',
    'Won',
    'Lost',
  ];

  /// Builds the `public.opposition_karyakartas` insert/update payload matching Web `OppositionManagement.tsx`.
  @visibleForTesting
  static Map<String, dynamic> buildMemberPayload(
    OppositionMemberModel member, {
    String? tenantId,
    bool forUpdate = false,
  }) {
    String? nonEmptyOrNull(String? v) =>
        (v != null && v.trim().isNotEmpty) ? v.trim() : null;

    final isCandidate = member.isCandidate;
    final status = (member.candidacyStatus != null && member.candidacyStatus!.trim().isNotEmpty)
        ? member.candidacyStatus!.trim()
        : 'Declared';

    return {
      'name': member.name.trim(),
      'mobile': nonEmptyOrNull(member.mobile),
      'party': member.party.trim(),
      'role': nonEmptyOrNull(member.role),
      'area': nonEmptyOrNull(member.area),
      'strongholds': member.strongholds
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList(),
      'notes': nonEmptyOrNull(member.notes),
      'is_candidate': isCandidate,
      'constituency': isCandidate ? nonEmptyOrNull(member.constituency) : null,
      'opposing_candidate': isCandidate ? nonEmptyOrNull(member.opposingCandidate) : null,
      'candidacy_status': isCandidate ? status : null,
      'candidate_id': !isCandidate ? nonEmptyOrNull(member.candidateId) : null,
      if (!forUpdate) ...{
        if (member.activities.isNotEmpty)
          'activities': member.activities.map((a) => a.toJson()).toList(),
        if (member.negativeStories.isNotEmpty)
          'negative_stories': member.negativeStories.map((s) => s.toJson()).toList(),
      },
      if (tenantId != null && tenantId.trim().isNotEmpty)
        'tenant_id': tenantId.trim(),
    };
  }

  Future<List<OppositionMemberModel>> getMembers({
    String? party,
    String? area,
    String? type,
    String? searchQuery,
    String? query,
  }) async {
    final effectiveQuery = query ?? searchQuery;
    try {
      var dbQuery = _client.from('opposition_karyakartas').select('*');
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        dbQuery = dbQuery.eq('tenant_id', _tenantId!);
      }

      final response = await DeltaSyncCache.sync(_cacheKey, (lastSyncedAt) async {
        var q = dbQuery;
        if (lastSyncedAt != null) {
          q = q.gt('updated_at', lastSyncedAt);
        }
        final res = await q.order('created_at', ascending: false);
        return (res as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });

      var list = (response as List<dynamic>)
          .map((item) => OppositionMemberModel.fromJson(item as Map<String, dynamic>))
          .toList();

      if (party != null && party.isNotEmpty && party.toLowerCase() != 'all') {
        final targetParty = party.trim().toLowerCase();
        list = list.where((m) => m.party.trim().toLowerCase() == targetParty).toList();
      }

      if (area != null && area.isNotEmpty && area.toLowerCase() != 'all') {
        final targetArea = area.trim().toLowerCase();
        list = list
            .where((m) => (m.area ?? '').toLowerCase().contains(targetArea))
            .toList();
      }

      if (type != null && type.isNotEmpty && type.toLowerCase() != 'all') {
        final targetType = type.trim().toLowerCase();
        if (targetType == 'candidate' || targetType == 'candidates') {
          list = list.where((m) => m.isCandidate).toList();
        } else if (targetType == 'worker' || targetType == 'workers') {
          list = list.where((m) => !m.isCandidate).toList();
        }
      }

      if (effectiveQuery != null && effectiveQuery.trim().isNotEmpty) {
        final q = effectiveQuery.trim().toLowerCase();
        list = list.where((m) {
          final matchName = m.name.toLowerCase().contains(q);
          final matchMobile = m.mobile?.toLowerCase().contains(q) ?? false;
          final matchParty = m.party.toLowerCase().contains(q);
          final matchArea = m.area?.toLowerCase().contains(q) ?? false;
          final matchRole = m.role?.toLowerCase().contains(q) ?? false;
          final matchNotes = m.notes?.toLowerCase().contains(q) ?? false;
          final matchConstituency = m.constituency?.toLowerCase().contains(q) ?? false;
          final matchOpposing = m.opposingCandidate?.toLowerCase().contains(q) ?? false;
          final matchStrongholds = m.strongholds.any((s) => s.toLowerCase().contains(q));
          return matchName ||
              matchMobile ||
              matchParty ||
              matchArea ||
              matchRole ||
              matchNotes ||
              matchConstituency ||
              matchOpposing ||
              matchStrongholds;
        }).toList();
      }

      if ((party == null || party.isEmpty || party.toLowerCase() == 'all') &&
          (area == null || area.isEmpty || area.toLowerCase() == 'all') &&
          (type == null || type.isEmpty || type.toLowerCase() == 'all') &&
          (effectiveQuery == null || effectiveQuery.trim().isEmpty)) {
        _cachedMembers = list;
      }
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<OppositionMemberModel?> getMemberById(String id) async {
    try {
      var query = _client.from('opposition_karyakartas').select('*').eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.maybeSingle();
      if (response == null) return null;
      return OppositionMemberModel.fromJson(response);
    } catch (_) {
      return null;
    }
  }

  Future<OppositionMemberModel> addMember(OppositionMemberModel member) async {
    final payload = buildMemberPayload(
      member,
      tenantId: _resolvedTenantId,
      forUpdate: false,
    );

    final res = await _client.from('opposition_karyakartas').insert(payload).select().single();
    await DeltaSyncCache.clear(_cacheKey);
    return OppositionMemberModel.fromJson(res);
  }

  Future<OppositionMemberModel> updateMember(OppositionMemberModel member) async {
    final payload = buildMemberPayload(
      member,
      tenantId: _resolvedTenantId,
      forUpdate: true,
    );

    var query = _client.from('opposition_karyakartas').update(payload).eq('id', member.id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    final res = await query.select().single();
    await DeltaSyncCache.clear(_cacheKey);
    return OppositionMemberModel.fromJson(res);
  }

  Future<void> deleteMember(String id) async {
    var query = _client.from('opposition_karyakartas').delete().eq('id', id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
  }

  Future<void> addActivity(String memberId, OppositionActivityModel activity) async {
    final member = await getMemberById(memberId);
    if (member != null) {
      final updatedActivities = [activity, ...member.activities];
      var query = _client.from('opposition_karyakartas').update({
        'activities': updatedActivities.map((a) => a.toJson()).toList(),
      }).eq('id', memberId);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      await query;
      await DeltaSyncCache.clear(_cacheKey);
    }
  }

  Future<void> deleteActivity(String memberId, String activityId) async {
    final member = await getMemberById(memberId);
    if (member != null) {
      final updatedActivities = member.activities.where((a) => a.id != activityId).toList();
      var query = _client.from('opposition_karyakartas').update({
        'activities': updatedActivities.map((a) => a.toJson()).toList(),
      }).eq('id', memberId);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      await query;
      await DeltaSyncCache.clear(_cacheKey);
    }
  }

  Future<void> addNegativeStory(String memberId, OppositionNegativeStoryModel story) async {
    final member = await getMemberById(memberId);
    if (member != null) {
      final updatedStories = [story, ...member.negativeStories];
      var query = _client.from('opposition_karyakartas').update({
        'negative_stories': updatedStories.map((s) => s.toJson()).toList(),
      }).eq('id', memberId);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      await query;
      await DeltaSyncCache.clear(_cacheKey);
    }
  }

  Future<void> updateNegativeStory(String memberId, OppositionNegativeStoryModel story) async {
    final member = await getMemberById(memberId);
    if (member != null) {
      final updatedStories = member.negativeStories.map((s) => s.id == story.id ? story : s).toList();
      var query = _client.from('opposition_karyakartas').update({
        'negative_stories': updatedStories.map((s) => s.toJson()).toList(),
      }).eq('id', memberId);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      await query;
      await DeltaSyncCache.clear(_cacheKey);
    }
  }

  Future<void> deleteNegativeStory(String memberId, String storyId) async {
    final member = await getMemberById(memberId);
    if (member != null) {
      final updatedStories = member.negativeStories.where((s) => s.id != storyId).toList();
      var query = _client.from('opposition_karyakartas').update({
        'negative_stories': updatedStories.map((s) => s.toJson()).toList(),
      }).eq('id', memberId);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      await query;
      await DeltaSyncCache.clear(_cacheKey);
    }
  }

  Future<void> linkWorkerToCandidate(String workerId, String candidateId) async {
    var query = _client.from('opposition_karyakartas').update({
      'candidate_id': candidateId,
    }).eq('id', workerId);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
  }

  Future<void> unlinkWorker(String workerId) async {
    var query = _client.from('opposition_karyakartas').update({
      'candidate_id': null,
    }).eq('id', workerId);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
  }

  List<OppositionMemberModel> getCandidateTeam(String candidateId) {
    return _cachedMembers.where((m) => !m.isCandidate && m.candidateId == candidateId).toList();
  }

  List<OppositionMemberModel> getUnassignedWorkers() {
    return _cachedMembers.where((m) => !m.isCandidate && (m.candidateId == null || m.candidateId!.isEmpty)).toList();
  }

  String getCandidateName(String candidateId) {
    final cand = _cachedMembers.where((m) => m.id == candidateId);
    if (cand.isNotEmpty) return cand.first.name;
    return candidateId;
  }

  Future<Map<String, int>> getOppositionStats() async {
    final members = await getMembers();
    int total = members.length;
    int candidates = 0;
    int workers = 0;
    int totalControversies = 0;
    int totalActivities = 0;

    for (final m in members) {
      if (m.isCandidate) {
        candidates++;
      } else {
        workers++;
      }
      totalControversies += m.negativeStories.length;
      totalActivities += m.activities.length;
    }

    return {
      'total': total,
      'candidates': candidates,
      'workers': workers,
      'controversies': totalControversies,
      'activities': totalActivities,
    };
  }
}
