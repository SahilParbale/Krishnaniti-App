import 'dart:math';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/realtime_sync_service.dart';
import '../../core/services/supabase_service.dart';
import '../../core/utils/server_time_service.dart';
import '../models/conference_meeting_model.dart';
import '../models/voter_model.dart';

final conferenceRepoProvider = Provider<ConferenceRepository>((ref) {
  return ConferenceRepository();
});

class ConferenceRepository {
  final SupabaseClient _client = SupabaseService.instance.client;
  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId {
    final direct = _tenantId?.trim() ?? '';
    if (direct.isNotEmpty) return direct;
    try {
      final metaTenant =
          _client.auth.currentUser?.userMetadata?['tenant_id']?.toString().trim();
      if (metaTenant != null && metaTenant.isNotEmpty) return metaTenant;
    } catch (_) {}
    return AppConfig.defaultTenantId;
  }

  static const List<String> canonicalStatuses = [
    'scheduled',
    'active',
    'ended',
  ];

  static String normalizeStatus(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'active':
        return 'active';
      case 'ended':
        return 'ended';
      case 'scheduled':
      default:
        return 'scheduled';
    }
  }

  /// Generates a unique Jitsi Meet room link matching Web `ConferenceRoom.tsx`.
  static String generateMeetLink(String title) {
    final slug = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '-');
    final cleanSlug = slug.isEmpty
        ? 'meeting'
        : (slug.length > 30 ? slug.substring(0, 30) : slug);
    final rand = (Random().nextInt(900000) + 100000).toRadixString(36);
    return 'https://meet.jit.si/nagarsevak-$cleanSlug-$rand';
  }

  /// Builds the `public.conference_rooms` insert payload matching Web `ConferenceRoom.tsx`.
  @visibleForTesting
  static Map<String, dynamic> buildCreatePayload({
    required String title,
    required String meetLink,
    required DateTime scheduledAt,
    String? notes,
    String status = 'scheduled',
    int invitedCount = 0,
    String? tenantId,
    String? userId,
  }) {
    final cleanNotes = (notes ?? '').trim();
    return {
      if (tenantId != null && tenantId.trim().isNotEmpty)
        'tenant_id': tenantId.trim(),
      'title': title.trim(),
      'meet_link': meetLink.trim(),
      'scheduled_at': IstDateTime.toUtcIso(scheduledAt),
      'notes': cleanNotes.isNotEmpty ? cleanNotes : null,
      'status': normalizeStatus(status),
      'invited_count': invitedCount,
      if (userId != null && userId.trim().isNotEmpty)
        'created_by': userId.trim(),
    };
  }

  Future<List<ConferenceMeetingModel>> getMeetings() async {
    try {
      final response = await _client
          .from('conference_rooms')
          .select('*')
          .eq('tenant_id', _resolvedTenantId)
          .order('scheduled_at', ascending: false)
          .limit(100);
      return (response as List<dynamic>)
          .map((item) => ConferenceMeetingModel.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<ConferenceMeetingModel> createMeeting({
    required String title,
    required String meetLink,
    required DateTime scheduledAt,
    String? notes,
  }) async {
    final payload = buildCreatePayload(
      title: title,
      meetLink: meetLink,
      scheduledAt: scheduledAt,
      notes: notes,
      status: 'scheduled',
      invitedCount: 0,
      tenantId: _resolvedTenantId,
      userId: _client.auth.currentUser?.id,
    );

    final res = await _client
        .from('conference_rooms')
        .insert(payload)
        .select()
        .single();
    RealtimeSyncService.instance.notifyLocalMutation(const ['conference_rooms']);
    return ConferenceMeetingModel.fromJson(res);
  }

  Future<void> updateInvitedCount(String meetingId, int newCount) async {
    if (meetingId.trim().isEmpty) return;
    try {
      await _client
          .from('conference_rooms')
          .update({'invited_count': newCount})
          .eq('id', meetingId)
          .eq('tenant_id', _resolvedTenantId);
      RealtimeSyncService.instance.notifyLocalMutation(const ['conference_rooms']);
    } catch (_) {}
  }

  Future<List<VoterModel>> getInvitableVoters({
    String? nameSearch,
    String? addressSearch,
    int? ageMin,
    int? ageMax,
    int limit = 200,
  }) async {
    try {
      var query = _client
          .from('voters')
          .select('*')
          .not('mobile', 'is', null)
          .neq('mobile', '');

      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      if (nameSearch != null && nameSearch.trim().length >= 2) {
        final q = nameSearch.trim();
        query = query.or('name_english.ilike.%$q%,name_marathi.ilike.%$q%');
      }
      if (addressSearch != null && addressSearch.trim().length >= 2) {
        final q = addressSearch.trim();
        query = query.or('address_english.ilike.%$q%,address_marathi.ilike.%$q%');
      }
      if (ageMin != null) {
        query = query.gte('age', ageMin);
      }
      if (ageMax != null) {
        query = query.lte('age', ageMax);
      }

      final res = await query.limit(limit);
      return (res as List<dynamic>)
          .map((item) => VoterModel.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }
}

