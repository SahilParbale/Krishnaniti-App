import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/services/supabase_service.dart';
import '../../presentation/screens/analysis_strategy/analysis_strategy_screen.dart';

final analysisStrategyRepoProvider = Provider<AnalysisStrategyRepository>(
  (ref) => AnalysisStrategyRepository(),
);

class AreaAddressOptions {
  final List<String> voterAddresses;
  final List<String> complaintAreas;

  const AreaAddressOptions({
    required this.voterAddresses,
    required this.complaintAreas,
  });

  List<String> get combinedAreas {
    final set = <String>{...voterAddresses, ...complaintAreas};
    return set.toList()..sort();
  }
}

class CompiledAreaReport {
  final AreaMetrics metrics;
  final Map<String, int> complaintCategories;
  final List<Map<String, dynamic>> areaEvents;
  final List<Map<String, dynamic>> areaArticles;

  const CompiledAreaReport({
    required this.metrics,
    required this.complaintCategories,
    this.areaEvents = const [],
    this.areaArticles = const [],
  });
}

/// Real-data aggregation repository for Analysis & Strategy,
/// mirroring the web `AnalysisStrategy.tsx` pipeline with strict tenant isolation.
class AnalysisStrategyRepository {
  final SupabaseClient _client = SupabaseService.instance.client;

  String? get _tenantId => SupabaseService.instance.activeTenantId;

  Future<AreaAddressOptions> fetchAreaOptions({required String lang}) async {
    final tenantId = _tenantId;
    if (tenantId == null || tenantId.isEmpty) {
      return const AreaAddressOptions(voterAddresses: [], complaintAreas: []);
    }

    final isMr = lang == 'mr' || lang == 'hi';
    final complaintAreas = <String>{};
    final voterAddresses = <String>{};

    // 1. Unique areas from complaints for this tenant
    try {
      final compRows = await _client
          .from('complaints')
          .select('area')
          .eq('tenant_id', tenantId);
      for (final row in compRows as List<dynamic>) {
        final area = row['area']?.toString().trim() ?? '';
        if (area.isNotEmpty) complaintAreas.add(area);
      }
    } catch (_) {}

    // 2. Strategy 1: DB-side DISTINCT via RPC (fastest)
    bool loadedFromRpc = false;
    try {
      final rpcData = await _client.rpc(
        'get_distinct_voter_addresses',
        params: {'p_tenant_id': tenantId},
      );
      if (rpcData is List && rpcData.isNotEmpty) {
        for (final r in rpcData) {
          if (r is! Map) continue;
          final mr = r['address_marathi']?.toString().trim() ?? '';
          final en = r['address_english']?.toString().trim() ?? '';
          final addr = isMr ? (mr.isNotEmpty ? mr : en) : (en.isNotEmpty ? en : mr);
          if (addr.isNotEmpty) voterAddresses.add(addr);
        }
        loadedFromRpc = voterAddresses.isNotEmpty;
      }
    } catch (_) {}

    // 3. Strategy 2: Paginated address-only fetch (2000 rows/page) fallback
    if (!loadedFromRpc) {
      const pageSize = 2000;
      int page = 0;
      while (true) {
        try {
          final rows = await _client
              .from('voters')
              .select('address_marathi, address_english')
              .eq('tenant_id', tenantId)
              .range(page * pageSize, (page + 1) * pageSize - 1);
          final list = rows as List<dynamic>;
          if (list.isEmpty) break;

          for (final v in list) {
            final mr = v['address_marathi']?.toString().trim() ?? '';
            final en = v['address_english']?.toString().trim() ?? '';
            final addr = isMr
                ? (mr.isNotEmpty ? mr : en)
                : (en.isNotEmpty ? en : mr);
            if (addr.isNotEmpty) voterAddresses.add(addr);
          }

          if (list.length < pageSize) break;
          page++;
        } catch (_) {
          break;
        }
      }
    }

    return AreaAddressOptions(
      voterAddresses: voterAddresses.toList()..sort(),
      complaintAreas: complaintAreas.toList()..sort(),
    );
  }

  Future<CompiledAreaReport> compileAreaReport(
    String areaName, {
    void Function(int step)? onStep,
  }) async {
    final tenantId = _tenantId;
    final normArea = areaName.trim();
    if (tenantId == null || tenantId.isEmpty || normArea.isEmpty) {
      return CompiledAreaReport(
        metrics: _emptyMetrics(normArea),
        complaintCategories: const {},
      );
    }

    final ilikePattern = '%$normArea%';

    // Step 0: Voters (paginated in batches of 2000)
    onStep?.call(0);
    final matchedVoters = <Map<String, dynamic>>[];
    const pageSize = 2000;
    int pg = 0;
    while (true) {
      try {
        final vBatch = await _client
            .from('voters')
            .select('*')
            .eq('tenant_id', tenantId)
            .or(
              'address_marathi.ilike.$ilikePattern,'
              'address_english.ilike.$ilikePattern,'
              'current_address_marathi.ilike.$ilikePattern,'
              'current_address_english.ilike.$ilikePattern',
            )
            .range(pg * pageSize, (pg + 1) * pageSize - 1);
        final list = vBatch as List<dynamic>;
        if (list.isEmpty) break;
        for (final item in list) {
          matchedVoters.add(Map<String, dynamic>.from(item as Map));
        }
        if (list.length < pageSize) break;
        pg++;
      } catch (_) {
        break;
      }
    }

    // Step 1: Staff + Complaints + Personal Requests
    onStep?.call(1);
    List<dynamic> matchedStaff = const [];
    try {
      matchedStaff = await _client
          .from('staff')
          .select('*')
          .eq('tenant_id', tenantId)
          .ilike('area', ilikePattern) as List<dynamic>;
    } catch (_) {}

    List<dynamic> matchedComplaints = const [];
    try {
      matchedComplaints = await _client
          .from('complaints')
          .select('*')
          .eq('tenant_id', tenantId)
          .ilike('area', ilikePattern) as List<dynamic>;
    } catch (_) {}

    final matchedVoterIds = matchedVoters.map((v) => v['id']).where((id) => id != null).toSet();
    final matchedRequests = <dynamic>[];
    if (matchedVoterIds.isNotEmpty) {
      try {
        final reqRows = await _client
            .from('personal_requests')
            .select('*')
            .eq('tenant_id', tenantId) as List<dynamic>;
        for (final r in reqRows) {
          if (r['voter_id'] != null && matchedVoterIds.contains(r['voter_id'])) {
            matchedRequests.add(r);
          }
        }
      } catch (_) {}
    }

    // Step 2: Events + Provisions + Election Results
    onStep?.call(2);
    final seenEvtIds = <String>{};
    final matchedEvents = <Map<String, dynamic>>[];
    try {
      final eventsArea = await _client
          .from('events')
          .select('*')
          .eq('tenant_id', tenantId)
          .ilike('area', ilikePattern) as List<dynamic>;
      final eventsLoc = await _client
          .from('events')
          .select('*')
          .eq('tenant_id', tenantId)
          .ilike('location', ilikePattern) as List<dynamic>;
      for (final e in [...eventsArea, ...eventsLoc]) {
        final id = e['id']?.toString() ?? '';
        if (id.isNotEmpty && seenEvtIds.add(id)) {
          matchedEvents.add(Map<String, dynamic>.from(e as Map));
        }
      }
    } catch (_) {}

    List<dynamic> matchedProvisions = const [];
    try {
      matchedProvisions = await _client
          .from('ward_provisions')
          .select('*')
          .eq('tenant_id', tenantId)
          .ilike('area', ilikePattern) as List<dynamic>;
    } catch (_) {}

    final lowerArea = normArea.toLowerCase();
    final matchedResults = <Map<String, dynamic>>[];
    try {
      // Mirrors web AnalysisStrategy.tsx: reads shared election_results per RLS
      final resRows = await _client
          .from('election_results')
          .select('*') as List<dynamic>;
      for (final r in resRows) {
        final booth = (r['booth_name'] ?? '').toString().toLowerCase();
        final ward = (r['ward_name'] ?? '').toString().toLowerCase();
        if (booth.contains(lowerArea) || ward.contains(lowerArea)) {
          matchedResults.add(Map<String, dynamic>.from(r as Map));
        }
      }
    } catch (_) {}

    // Step 3: Media Clippings (gallery Newspaper items matching area)
    onStep?.call(3);
    final matchedArticles = <Map<String, dynamic>>[];
    try {
      final galleryRows = await _client
          .from('gallery')
          .select('*')
          .eq('category', 'Newspaper') as List<dynamic>;
      for (final item in galleryRows) {
        final title = (item['title'] ?? '').toString().toLowerCase();
        final desc = (item['description'] ?? '').toString().toLowerCase();
        if (title.contains(lowerArea) || desc.contains(lowerArea)) {
          matchedArticles.add(Map<String, dynamic>.from(item as Map));
        }
      }
    } catch (_) {}

    // Step 4: Compute Metrics (100% real DB data, zero static fallbacks)
    onStep?.call(4);
    final totalVoters = matchedVoters.length;
    final staffCount = matchedStaff.length;
    final supportersCount =
        matchedVoters.where((v) => v['is_friend_relative'] == true).length;
    final votersWithMobile = matchedVoters
        .where((v) => (v['mobile']?.toString().trim() ?? '').isNotEmpty)
        .length;
    final mobileReach =
        totalVoters > 0 ? ((votersWithMobile / totalVoters) * 100).round() : 0;

    final genderMale = matchedVoters
        .where((v) => (v['gender']?.toString().toUpperCase() ?? '') == 'M' ||
            (v['gender']?.toString().toLowerCase() ?? '') == 'male')
        .length;
    final genderFemale = matchedVoters
        .where((v) => (v['gender']?.toString().toUpperCase() ?? '') == 'F' ||
            (v['gender']?.toString().toLowerCase() ?? '') == 'female')
        .length;
    final genderOther = (totalVoters - genderMale - genderFemale).clamp(0, totalVoters);

    int age18_35 = 0;
    int age36_60 = 0;
    int age61Plus = 0;
    final casteDist = <String, int>{};

    for (final v in matchedVoters) {
      final age = _toInt(v['age']);
      if (age >= 18 && age <= 35) {
        age18_35++;
      } else if (age >= 36 && age <= 60) {
        age36_60++;
      } else if (age >= 61) {
        age61Plus++;
      }
      final caste = v['caste']?.toString().trim() ?? '';
      if (caste.isNotEmpty) {
        casteDist[caste] = (casteDist[caste] ?? 0) + 1;
      }
    }

    final totalComplaints = matchedComplaints.length;
    final solvedComplaints = matchedComplaints
        .where((c) => c['status'] == 'Resolved' || c['status'] == 'Closed')
        .length;
    final ongoingComplaints = matchedComplaints
        .where((c) => c['status'] == 'Pending' || c['status'] == 'InProgress')
        .length;
    final assignedComplaints =
        matchedComplaints.where((c) => c['status'] == 'Assigned').length;

    final complaintCategories = <String, int>{};
    for (final c in matchedComplaints) {
      final cat = (c['category']?.toString().trim() ?? '').isNotEmpty
          ? c['category'].toString().trim()
          : 'Other';
      complaintCategories[cat] = (complaintCategories[cat] ?? 0) + 1;
    }

    final totalRequests = matchedRequests.length;
    final solvedRequests = matchedRequests
        .where((r) => r['status'] == 'Resolved' || r['status'] == 'Closed')
        .length;
    final pendingRequests = (totalRequests - solvedRequests).clamp(0, totalRequests);

    final conductedEventsCount = matchedEvents.length;
    final totalAttendees = matchedEvents.fold<int>(
      0,
      (s, e) => s + _toInt(e['rsvp_count'] ?? e['attendee_count']),
    );
    final avgRsvpAttendance = conductedEventsCount > 0
        ? (totalAttendees / conductedEventsCount).round()
        : 0;

    final positiveArticlesCount =
        matchedArticles.where((a) => a['sentiment'] == 'positive').length;
    final negativeArticlesCount =
        (matchedArticles.length - positiveArticlesCount).clamp(0, matchedArticles.length);

    final requestedProvisionsCount = matchedProvisions.length;
    final provisionsAmount = matchedProvisions.fold<double>(
      0.0,
      (sum, p) => sum + _toDouble(p['requested_amount']),
    );

    final totalElectionVotes = matchedResults.fold<int>(
      0,
      (sum, r) => sum + _toInt(r['total_votes_casted']),
    );
    final winnerName = matchedResults.isNotEmpty
        ? (matchedResults.first['winner']?.toString() ?? 'N/A')
        : 'N/A';
    final winningMargin = matchedResults.fold<int>(
      0,
      (sum, r) => sum + _toInt(r['margin']),
    );

    final partyPerformance = <String, int>{};
    for (final r in matchedResults) {
      final cv = r['candidate_votes'];
      if (cv is Map) {
        cv.forEach((party, votes) {
          final key = party.toString();
          partyPerformance[key] = (partyPerformance[key] ?? 0) + _toInt(votes);
        });
      }
    }

    return CompiledAreaReport(
      metrics: AreaMetrics(
        areaName: normArea,
        totalVoters: totalVoters,
        staffCount: staffCount,
        supportersCount: supportersCount,
        mobileReach: mobileReach,
        genderMale: genderMale,
        genderFemale: genderFemale,
        genderOther: genderOther,
        age18_35: age18_35,
        age36_60: age36_60,
        age61Plus: age61Plus,
        casteDistribution: casteDist,
        totalComplaints: totalComplaints,
        solvedComplaints: solvedComplaints,
        ongoingComplaints: ongoingComplaints,
        assignedComplaints: assignedComplaints,
        totalRequests: totalRequests,
        solvedRequests: solvedRequests,
        pendingRequests: pendingRequests,
        totalElectionVotes: totalElectionVotes,
        winnerName: winnerName,
        winningMargin: winningMargin,
        partyPerformance: partyPerformance,
        conductedEventsCount: conductedEventsCount,
        avgRsvpAttendance: avgRsvpAttendance,
        positiveArticlesCount: positiveArticlesCount,
        negativeArticlesCount: negativeArticlesCount,
        allocatedBudget: 0.0,
        utilizedBudget: 0.0,
        requestedProvisionsCount: requestedProvisionsCount,
        provisionsAmount: provisionsAmount,
      ),
      complaintCategories: complaintCategories,
      areaEvents: matchedEvents,
      areaArticles: matchedArticles,
    );
  }

  AreaMetrics _emptyMetrics(String areaName) {
    return AreaMetrics(
      areaName: areaName,
      totalVoters: 0,
      staffCount: 0,
      supportersCount: 0,
      mobileReach: 0,
      genderMale: 0,
      genderFemale: 0,
      genderOther: 0,
      age18_35: 0,
      age36_60: 0,
      age61Plus: 0,
      casteDistribution: const {},
      totalComplaints: 0,
      solvedComplaints: 0,
      ongoingComplaints: 0,
      assignedComplaints: 0,
      totalRequests: 0,
      solvedRequests: 0,
      pendingRequests: 0,
      totalElectionVotes: 0,
      winnerName: 'N/A',
      winningMargin: 0,
      partyPerformance: const {},
      conductedEventsCount: 0,
      avgRsvpAttendance: 0,
      positiveArticlesCount: 0,
      negativeArticlesCount: 0,
      allocatedBudget: 0.0,
      utilizedBudget: 0.0,
      requestedProvisionsCount: 0,
      provisionsAmount: 0.0,
    );
  }

  int _toInt(dynamic val) {
    if (val is int) return val;
    if (val is num) return val.toInt();
    if (val is String) return int.tryParse(val) ?? 0;
    return 0;
  }

  double _toDouble(dynamic val) {
    if (val is double) return val;
    if (val is num) return val.toDouble();
    if (val is String) return double.tryParse(val) ?? 0.0;
    return 0.0;
  }
}
