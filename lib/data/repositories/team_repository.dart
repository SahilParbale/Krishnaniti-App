import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/services/supabase_service.dart';
import '../models/team_model.dart';

final teamRepoProvider = Provider((ref) => TeamRepository());

class TeamRepository {
  final SupabaseClient _client = SupabaseService.instance.client;
  String? get _tenantId => SupabaseService.instance.activeTenantId;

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
        list = list.where((m) {
          final cat = m.category.trim().isEmpty ? 'Office' : m.category.trim();
          return cat.toLowerCase() == category.toLowerCase();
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
          return matchName || matchMobile || matchRole || matchArea;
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

  Future<TeamMemberModel> addTeamMember(TeamMemberModel member) async {
    final payload = member.toJson();
    if (_tenantId != null && _tenantId!.isNotEmpty) payload['tenant_id'] = _tenantId;
    final response = await _client.from('staff').insert(payload).select().single();
    return TeamMemberModel.fromJson(response);
  }

  /// Creates an Auth user, tenant mapping, and staff record via the
  /// `create-staff-user` Edge Function (matching the web StaffList flow).
  Future<TeamMemberModel> createStaffUser({
    required TeamMemberModel member,
    required String email,
    required String password,
  }) async {
    final tenantId = (member.tenantId != null && member.tenantId!.isNotEmpty)
        ? member.tenantId!
        : (_tenantId ?? '');
    if (tenantId.isEmpty) {
      throw Exception('Active tenant ID is missing. Please sign in again.');
    }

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
        'area': member.area ?? '',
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
    final staffPayload = <String, dynamic>{
      'id': staffId,
      'name': member.name.trim(),
      'mobile': member.mobile.trim(),
      'role': effectiveRole,
      'tenant_id': tenantId,
      'area': member.area ?? '',
      'category': member.category,
      'keywords': member.keywords,
      'permissions': member.permissions ?? <String>[],
      'can_assign_work': member.canAssignWork,
      if (member.partyWing != null && member.partyWing!.isNotEmpty)
        'party_wing': member.partyWing,
      if (member.paksh != null && member.paksh!.isNotEmpty)
        'paksh': member.paksh,
      if (member.pad != null && member.pad!.isNotEmpty)
        'pad': member.pad,
      if (member.societyName != null && member.societyName!.isNotEmpty)
        'society_name': member.societyName,
    };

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
    final payload = member.toJson()
      ..remove('id')
      ..remove('created_at');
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

  List<String> getPartyWings() {
    return [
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
      'स्वयंसेवक संघटना'
    ];
  }
}
