import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/supabase_service.dart';
import '../models/team_model.dart';

final teamRepoProvider = Provider((ref) => TeamRepository());

class TeamRepository {
  final SupabaseClient _client = SupabaseService.instance.client;
  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId =>
      (_tenantId != null && _tenantId!.trim().isNotEmpty)
          ? _tenantId!.trim()
          : AppConfig.defaultTenantId;

  /// Builds the `public.staff` payload matching Web `GovernmentOffice.tsx` cooperative staff form.
  @visibleForTesting
  static Map<String, dynamic> buildCooperativeStaffPayload({
    required String name,
    required String mobile,
    required String role,
    String? area,
    List<String> keywords = const [],
    String? tenantId,
    bool includeTenantId = true,
  }) {
    return {
      'name': name.trim(),
      'mobile': mobile.trim(),
      'role': role.trim(),
      'area': (area ?? '').trim(),
      'keywords': keywords,
      'category': 'Cooperative',
      if (includeTenantId && tenantId != null && tenantId.trim().isNotEmpty)
        'tenant_id': tenantId.trim(),
    };
  }

  Future<List<TeamMemberModel>> getTeamMembers({
    String? category,
    String? area,
    String? searchQuery,
    String? query,
    String? partyWing,
  }) async {
    final effectiveQuery = query ?? searchQuery;
    try {
      var dbQuery = _client.from('staff').select('*');

      if (_tenantId != null && _tenantId!.isNotEmpty) {
        dbQuery = dbQuery.eq('tenant_id', _tenantId!);
      }

      List<dynamic> response;
      try {
        response = await dbQuery.order('created_at', ascending: false) as List<dynamic>;
      } catch (_) {
        response = await dbQuery.order('name') as List<dynamic>;
      }

      var list = response
          .map((json) => TeamMemberModel.fromJson(Map<String, dynamic>.from(json as Map)))
          .toList();

      if (category != null && category.isNotEmpty && category != 'All') {
        final targetCat = category.trim().toLowerCase();
        list = list.where((m) {
          final cat = m.category.trim().isEmpty ? 'office' : m.category.trim().toLowerCase();
          if (targetCat == 'office') {
            return cat == 'office' || cat == 'nagarsevak';
          }
          return cat == targetCat;
        }).toList();
      }

      if (area != null && area.isNotEmpty && area != 'All') {
        list = list
            .where((m) => (m.area ?? '').toLowerCase() == area.toLowerCase())
            .toList();
      }

      if (partyWing != null && partyWing.isNotEmpty && partyWing != 'All') {
        list = list
            .where((m) => (m.partyWing ?? '').toLowerCase() == partyWing.toLowerCase())
            .toList();
      }

      if (effectiveQuery != null && effectiveQuery.trim().isNotEmpty) {
        final q = effectiveQuery.trim().toLowerCase();
        list = list.where((m) {
          final matchName = m.name.toLowerCase().contains(q) ||
              (m.nameMarathi?.toLowerCase().contains(q) ?? false);
          final matchMobile = m.mobile.contains(q);
          final matchRole = m.role.toLowerCase().contains(q);
          final matchArea = (m.area?.toLowerCase().contains(q) ?? false);
          final matchWing = (m.partyWing?.toLowerCase().contains(q) ?? false);
          final matchSociety = (m.societyName?.toLowerCase().contains(q) ?? false);
          final matchKeywords = m.keywords.any((k) => k.toLowerCase().contains(q));
          return matchName ||
              matchMobile ||
              matchRole ||
              matchArea ||
              matchWing ||
              matchSociety ||
              matchKeywords;
        }).toList();
      }

      return list;
    } catch (_) {
      return [];
    }
  }

  Future<TeamMemberModel?> getMemberById(String id) async {
    try {
      var query = _client.from('staff').select('*').eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.maybeSingle();
      if (response != null) {
        return TeamMemberModel.fromJson(response);
      }
    } catch (_) {}
    return null;
  }

  Future<TeamMemberModel> addCooperativeStaff({
    required String name,
    required String mobile,
    required String role,
    String? area,
    List<String> keywords = const [],
  }) async {
    final payload = buildCooperativeStaffPayload(
      name: name,
      mobile: mobile,
      role: role,
      area: area,
      keywords: keywords,
      tenantId: _resolvedTenantId,
      includeTenantId: true,
    );
    final response = await _client.from('staff').insert(payload).select().single();
    return TeamMemberModel.fromJson(Map<String, dynamic>.from(response));
  }

  Future<TeamMemberModel> updateCooperativeStaff({
    required String id,
    required String name,
    required String mobile,
    required String role,
    String? area,
    List<String> keywords = const [],
  }) async {
    final payload = buildCooperativeStaffPayload(
      name: name,
      mobile: mobile,
      role: role,
      area: area,
      keywords: keywords,
      tenantId: _resolvedTenantId,
      includeTenantId: false,
    )..remove('category');
    var query = _client.from('staff').update(payload).eq('id', id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    final response = await query.select().single();
    return TeamMemberModel.fromJson(Map<String, dynamic>.from(response));
  }

  Future<TeamMemberModel> addTeamMember(TeamMemberModel member) async {
    final payload = member.toJson();
    if ((payload['id']?.toString() ?? '').trim().isEmpty) {
      payload.remove('id');
    }
    if ((payload['tenant_id']?.toString() ?? '').trim().isEmpty) {
      payload['tenant_id'] = _resolvedTenantId;
    }
    final response = await _client.from('staff').insert(payload).select().single();
    return TeamMemberModel.fromJson(response);
  }

  /// Builds the `public.staff` upsert payload after `create-staff-user` creates auth/mapping.
  /// Mirrors Web `StaffList.tsx` (`handleSaveStaff` + optional political/society columns).
  @visibleForTesting
  static Map<String, dynamic> buildStaffUpsertPayload({
    required String staffId,
    required TeamMemberModel member,
    required String tenantId,
  }) {
    final effectiveRole = member.role.trim().isNotEmpty ? member.role.trim() : 'staff';
    final effectiveCategory = member.category.trim().isNotEmpty ? member.category.trim() : 'Office';
    return {
      'id': staffId.trim(),
      'name': member.name.trim(),
      'mobile': member.mobile.trim(),
      'role': effectiveRole,
      'tenant_id': tenantId.trim(),
      'area': (member.area ?? '').trim(),
      'category': effectiveCategory,
      'keywords': member.keywords,
      'permissions': member.permissions ?? const <String>[],
      'can_assign_work': member.canAssignWork,
      if (member.partyWing != null && member.partyWing!.trim().isNotEmpty)
        'party_wing': member.partyWing!.trim(),
      if (member.paksh != null && member.paksh!.trim().isNotEmpty)
        'paksh': member.paksh!.trim(),
      if (member.pad != null && member.pad!.trim().isNotEmpty)
        'pad': member.pad!.trim(),
      if (member.societyName != null && member.societyName!.trim().isNotEmpty)
        'society_name': member.societyName!.trim(),
    };
  }

  /// Builds the `public.staff` update payload matching Web `StaffList.tsx` edit mode
  /// while persisting optional political party / wing / post / society fields (including clearing).
  @visibleForTesting
  static Map<String, dynamic> buildStaffUpdatePayload(TeamMemberModel member) {
    final effectiveRole = member.role.trim().isNotEmpty ? member.role.trim() : 'staff';
    final effectiveCategory = member.category.trim().isNotEmpty ? member.category.trim() : 'Office';
    String? nonEmptyOrNull(String? v) =>
        (v != null && v.trim().isNotEmpty) ? v.trim() : null;

    return {
      'name': member.name.trim(),
      'mobile': member.mobile.trim(),
      'role': effectiveRole,
      'area': (member.area ?? '').trim(),
      'category': effectiveCategory,
      'keywords': member.keywords,
      'permissions': member.permissions ?? const <String>[],
      'can_assign_work': member.canAssignWork,
      'party_wing': nonEmptyOrNull(member.partyWing),
      'paksh': nonEmptyOrNull(member.paksh),
      'pad': nonEmptyOrNull(member.pad),
      'society_name': nonEmptyOrNull(member.societyName),
    };
  }

  /// Creates an Auth user, tenant mapping, and staff record via the
  /// `create-staff-user` Edge Function (matching the web StaffList flow).
  Future<TeamMemberModel> createStaffUser({
    required TeamMemberModel member,
    required String email,
    required String password,
  }) async {
    final tenantId = (member.tenantId != null && member.tenantId!.trim().isNotEmpty)
        ? member.tenantId!.trim()
        : _resolvedTenantId;

    var session = _client.auth.currentSession;
    if (session != null && session.isExpired) {
      try {
        final refreshed = await _client.auth.refreshSession();
        session = refreshed.session ?? session;
      } catch (_) {}
    }

    final accessToken = session?.accessToken;
    final headers = <String, String>{
      if (accessToken != null && accessToken.isNotEmpty)
        'Authorization': 'Bearer $accessToken',
    };

    final cleanEmail = email.trim();
    final effectiveRole = member.role.trim().isNotEmpty ? member.role.trim() : 'staff';

    final response = await _client.functions.invoke(
      'create-staff-user',
      headers: headers.isNotEmpty ? headers : null,
      body: {
        'email': cleanEmail,
        'password': password,
        'name': member.name.trim(),
        'mobile': member.mobile.trim(),
        'role': effectiveRole,
        'tenant_id': tenantId,
        'area': (member.area ?? '').trim(),
        'category': member.category,
        'keywords': member.keywords,
        'permissions': member.permissions ?? <String>[],
        'can_assign_work': member.canAssignWork,
      },
    );

    final dynamic rawData = response.data;
    Map<String, dynamic>? data;
    if (rawData is Map) {
      data = Map<String, dynamic>.from(rawData);
    } else if (rawData is String && rawData.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawData);
        if (decoded is Map) {
          data = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }

    if (response.status >= 400) {
      final errMsg = data?['error']?.toString() ??
          'Failed to create staff user (HTTP ${response.status})';
      throw Exception(errMsg);
    }

    if (data != null && data['error'] != null) {
      throw Exception(data['error'].toString());
    }

    final staffId = data?['user']?['id']?.toString() ??
        data?['staff']?['id']?.toString() ??
        data?['id']?.toString();

    if (staffId == null || staffId.isEmpty) {
      throw Exception('Failed to retrieve created user ID.');
    }

    // Mirror web StaffList.tsx upsert so all optional fields (party_wing, paksh, pad, society_name) persist.
    final staffPayload = buildStaffUpsertPayload(
      staffId: staffId,
      member: member,
      tenantId: tenantId,
    );

    try {
      final upserted = await _client.from('staff').upsert(staffPayload).select().single();
      return TeamMemberModel.fromJson(Map<String, dynamic>.from(upserted));
    } catch (_) {
      return member.copyWith(id: staffId, tenantId: tenantId);
    }
  }

  /// Formats edge-function / auth errors to match web StaffList.tsx messages.
  static String formatCreateStaffError(Object error) {
    var msg = error.toString().replaceFirst(RegExp(r'^Exception:\s*'), '').trim();
    if (msg.contains('already been registered') || msg.contains('already registered')) {
      return 'A user with this email address is already registered. Please use a different email address.';
    }
    if (msg.contains('Database error creating new user')) {
      return 'Failed to create user. Make sure the password is at least 6 characters and the email is unique.';
    }
    return msg.isNotEmpty ? msg : 'Failed to create staff member';
  }

  Future<TeamMemberModel> updateTeamMember(TeamMemberModel member) async {
    final payload = buildStaffUpdatePayload(member);
    final effectiveTenantId =
        (member.tenantId != null && member.tenantId!.isNotEmpty)
            ? member.tenantId
            : _tenantId;
    var query = _client.from('staff').update(payload).eq('id', member.id);
    if (effectiveTenantId != null && effectiveTenantId.isNotEmpty) {
      query = query.eq('tenant_id', effectiveTenantId);
    }
    final response = await query.select().single();
    return TeamMemberModel.fromJson(Map<String, dynamic>.from(response));
  }

  /// Updates only the feature access permissions and delegation capability for a staff member.
  Future<TeamMemberModel> updateMemberAccess({
    required String memberId,
    required List<String> permissions,
    required bool canAssignWork,
    String? tenantId,
  }) async {
    final effectiveTenantId =
        (tenantId != null && tenantId.isNotEmpty) ? tenantId : _tenantId;
    var query = _client.from('staff').update({
      'permissions': permissions,
      'can_assign_work': canAssignWork,
    }).eq('id', memberId);
    if (effectiveTenantId != null && effectiveTenantId.isNotEmpty) {
      query = query.eq('tenant_id', effectiveTenantId);
    }
    final response = await query.select().single();
    return TeamMemberModel.fromJson(Map<String, dynamic>.from(response));
  }

  Future<void> deleteTeamMember(String id) async {
    var query = _client.from('staff').delete().eq('id', id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
  }

  Future<List<TeamTaskModel>> getMemberTasks(String staffId, {int limit = 50}) async {
    try {
      var query = _client
          .from('tasks')
          .select('id, title, description, priority, status, due_date, created_at')
          .eq('assigned_to', staffId);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.order('created_at', ascending: false).limit(limit);
      return (response as List<dynamic>)
          .map((json) => TeamTaskModel.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> assignTask(String staffId, TeamTaskModel task) async {
    final payload = task.toJson();
    payload['assigned_to'] = staffId;
    if (_tenantId != null && _tenantId!.isNotEmpty) payload['tenant_id'] = _tenantId;
    await _client.from('tasks').insert(payload);
  }

  Future<void> updateTaskStatus(String staffId, String taskId, String status) async {
    var query = _client.from('tasks').update({'status': status}).eq('id', taskId);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
  }

  Future<Map<String, int>> getTeamStats() async {
    try {
      var sQuery = _client.from('staff').select('category');
      var tQuery = _client.from('tasks').select('status');
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        sQuery = sQuery.eq('tenant_id', _tenantId!);
        tQuery = tQuery.eq('tenant_id', _tenantId!);
      }
      final staffList = (await sQuery) as List<dynamic>;
      final taskList = (await tQuery) as List<dynamic>;

      int office = 0;
      int party = 0;
      int coop = 0;

      for (final m in staffList) {
        final cat = m['category']?.toString();
        if (cat == 'Office') {
          office++;
        } else if (cat == 'Party') {
          party++;
        } else if (cat == 'Cooperative') {
          coop++;
        }
      }

      int totalTasks = taskList.length;
      int completedTasks = taskList
          .where((t) => t['status'] == 'Completed' || t['status'] == 'Resolved')
          .length;

      return {
        'total': staffList.length,
        'office': office,
        'party': party,
        'cooperative': coop,
        'total_tasks': totalTasks,
        'completed_tasks': completedTasks,
      };
    } catch (_) {
      return {
        'total': 0,
        'office': 0,
        'party': 0,
        'cooperative': 0,
        'total_tasks': 0,
        'completed_tasks': 0,
      };
    }
  }

  static const List<String> defaultPartyWings = [
    'युवक आघाडी',
    'महिला आघाडी',
    'विद्यार्थी आघाडी',
    'शेतकरी आघाडी',
    'कामगार आघाडी',
    'व्यापारी आघाडी',
    'अल्पसंख्याक आघाडी',
    'ओबीसी आघाडी',
    'ज्येष्ठ नागरिक आघाडी',
    'क्रीडा आघाडी',
    'आयटी सेल',
    'सोशल मीडिया सेल',
    'जनसंपर्क विभाग',
    'स्वयंसेवक संघटना',
  ];

  static const List<({String val, String en, String mr, String hi})> partyWingsOptions = [
    (val: 'युवक आघाडी', en: 'Youth Wing', mr: 'युवक आघाडी', hi: 'युवा मोर्चा'),
    (val: 'महिला आघाडी', en: 'Women Wing', mr: 'महिला आघाडी', hi: 'महिला मोर्चा'),
    (val: 'विद्यार्थी आघाडी', en: 'Student Wing', mr: 'विद्यार्थी आघाडी', hi: 'छात्र मोर्चा'),
    (val: 'शेतकरी आघाडी', en: 'Farmers Wing', mr: 'शेतकरी आघाडी', hi: 'किसान मोर्चा'),
    (val: 'कामगार आघाडी', en: 'Labour Wing', mr: 'कामगार आघाडी', hi: 'मजदूर मोर्चा'),
    (val: 'व्यापारी आघाडी', en: 'Traders Wing', mr: 'व्यापारी आघाडी', hi: 'व्यापारी प्रकोष्ठ'),
    (val: 'अल्पसंख्याक आघाडी', en: 'Minority Wing', mr: 'अल्पसंख्याक आघाडी', hi: 'अल्पसंख्यक मोर्चा'),
    (val: 'ओबीसी आघाडी', en: 'OBC Wing', mr: 'ओबीसी आघाडी', hi: 'ओबीसी मोर्चा'),
    (val: 'ज्येष्ठ नागरिक आघाडी', en: 'Senior Citizens Wing', mr: 'ज्येष्ठ नागरिक आघाडी', hi: 'वरिष्ठ नागरिक प्रकोष्ठ'),
    (val: 'क्रीडा आघाडी', en: 'Sports Wing', mr: 'क्रीडा आघाडी', hi: 'खेल प्रकोष्ठ'),
    (val: 'आयटी सेल', en: 'IT Cell', mr: 'आयटी सेल', hi: 'आईटी सेल'),
    (val: 'सोशल मीडिया सेल', en: 'Social Media Cell', mr: 'सोशल मीडिया सेल', hi: 'सोशल मीडिया सेल'),
    (val: 'जनसंपर्क विभाग', en: 'Public Relations Dept', mr: 'जनसंपर्क विभाग', hi: 'जनसंपर्क विभाग'),
    (val: 'स्वयंसेवक संघटना', en: 'Volunteers Organization', mr: 'स्वयंसेवक संघटना', hi: 'स्वयंसेवक संगठन'),
  ];

  static const List<({String val, String en, String mr, String hi})> politicalParties = [
    (val: 'BJP', en: 'BJP (Bharatiya Janata Party)', mr: 'भाजप (भारतीय जनता पक्ष)', hi: 'भाजपा (भारतीय जनता पार्टी)'),
    (val: 'INC', en: 'INC (Congress)', mr: 'काँग्रेस (आय)', hi: 'कांग्रेस (INC)'),
    (val: 'NCP', en: 'NCP (Nationalist Congress Party)', mr: 'राष्ट्रवादी काँग्रेस', hi: 'राकांपा (NCP)'),
    (val: 'SHS', en: 'Shiv Sena', mr: 'शिवसेना', hi: 'शिवसेना'),
    (val: 'UBT', en: 'Shivsena (UBT)', mr: 'शिवसेना (उद्धव बाळासाहेब ठाकरे)', hi: 'शिवसेना (UBT)'),
    (val: 'MNS', en: 'MNS (Maharashtra Navnirman Sena)', mr: 'मनसे (महाराष्ट्र नवनिर्माण सेना)', hi: 'मनसे (MNS)'),
    (val: 'AAP', en: 'AAP (Aam Aadmi Party)', mr: 'आप (आम आदमी पक्ष)', hi: 'आप (AAP)'),
    (val: 'Independent', en: 'Independent', mr: 'अपक्ष', hi: 'निर्दलीय'),
    (val: 'Other', en: 'Other / None', mr: 'इतर / कोणताही नाही', hi: 'अन्य / कोई नहीं'),
  ];

  static const List<({String val, String en, String mr, String hi})> roleSuggestions = [
    (val: 'Office Admin', en: 'Office Admin', mr: 'कार्यालय प्रशासक', hi: 'कार्यालय प्रशासक'),
    (val: 'Personal Assistant', en: 'Personal Assistant', mr: 'स्वीय सहाय्यक', hi: 'निजी सहायक'),
    (val: 'Ward President', en: 'Ward President', mr: 'प्रभाग अध्यक्ष', hi: 'वार्ड अध्यक्ष'),
    (val: 'Booth Pramukh', en: 'Booth Pramukh', mr: 'बूथ प्रमुख', hi: 'बूथ प्रमुख'),
    (val: 'Electrician', en: 'Electrician', mr: 'इलेक्ट्रिशियन', hi: 'इलेक्ट्रीशियन'),
    (val: 'Plumber', en: 'Plumber', mr: 'प्लंबर', hi: 'प्लंबर'),
    (val: 'Sanitation Worker', en: 'Sanitation Worker', mr: 'स्वच्छता कर्मचारी', hi: 'सफाई कर्मचारी'),
  ];

  static const List<({String val, String en, String mr, String hi})> partyPostSuggestions = [
    (val: 'President', en: 'President', mr: 'अध्यक्ष', hi: 'अध्यक्ष'),
    (val: 'Vice President', en: 'Vice President', mr: 'उपाध्यक्ष', hi: 'उपाध्यक्ष'),
    (val: 'Secretary', en: 'Secretary', mr: 'सचिव', hi: 'सचिव'),
    (val: 'Joint Secretary', en: 'Joint Secretary', mr: 'सहसचिव', hi: 'सह-सचिव'),
    (val: 'Treasurer', en: 'Treasurer', mr: 'कोषाध्यक्ष', hi: 'कोषाध्यक्ष'),
    (val: 'Organizer', en: 'Organizer', mr: 'संघटक', hi: 'संगठक'),
    (val: 'Member', en: 'Member', mr: 'सदस्य', hi: 'सदस्य'),
  ];

  static const List<({String id, String label})> complaintCategories = [
    (id: 'Road', label: 'Roads (रस्ते)'),
    (id: 'Water', label: 'Water Supply (पाणीपुरवठा)'),
    (id: 'StreetLight', label: 'Electricity/Street Lights (वीज/लाईट)'),
    (id: 'Cleaning', label: 'Cleaning/Waste (कचरा/स्वच्छता)'),
    (id: 'Drainage', label: 'Drainage (गटार/ड्रेनेज)'),
    (id: 'Other', label: 'Other (इतर)'),
  ];

  List<String> getPartyWings() => List<String>.from(defaultPartyWings);
}
