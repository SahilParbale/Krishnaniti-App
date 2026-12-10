import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/localization/app_translations.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/delta_sync_cache.dart';
import '../models/voter_application_model.dart';
import '../models/voter_model.dart';
import 'voters_repository.dart';

final voterApplicationsRepoProvider = Provider<VoterApplicationsRepository>((ref) {
  final votersRepo = ref.read(votersRepoProvider);
  return VoterApplicationsRepository(votersRepo);
});

class VoterApplicationsRepository {
  static const List<String> canonicalFormTypes = [
    'Form 6',
    'Form 7',
    'Form 8',
    'Search',
  ];

  static const List<String> canonicalStatuses = [
    'Submitted',
    'Pending',
    'Approved',
    'Rejected',
  ];

  final VotersRepository _votersRepo;
  final SupabaseClient _client = SupabaseService.instance.client;
  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId =>
      (_tenantId != null && _tenantId!.trim().isNotEmpty)
          ? _tenantId!.trim()
          : AppConfig.defaultTenantId;
  String get _cacheKey => 'voter_applications_${_resolvedTenantId}';

  VoterApplicationsRepository(this._votersRepo);

  static String normalizeFormType(String raw) {
    final trimmed = raw.trim();
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('form 6') || lower == 'form6') return 'Form 6';
    if (lower.startsWith('form 7') || lower == 'form7') return 'Form 7';
    if (lower.startsWith('form 8') || lower == 'form8') return 'Form 8';
    if (lower.contains('search')) return 'Search';
    return canonicalFormTypes.contains(trimmed) ? trimmed : 'Form 6';
  }

  static String normalizeStatus(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'pending':
        return 'Pending';
      case 'approved':
        return 'Approved';
      case 'rejected':
        return 'Rejected';
      case 'submitted':
      default:
        return 'Submitted';
    }
  }

  /// Builds the `public.voter_applications` insert/update payload matching Web `VoterForms.tsx`.
  @visibleForTesting
  static Map<String, dynamic> buildApplicationPayload(
    VoterApplicationModel application, {
    String? tenantId,
    String? userId,
    bool forUpdate = false,
  }) {
    final cleanVoterId = (application.voterId ?? '').trim();
    final parsedVoterId = cleanVoterId.isNotEmpty ? int.tryParse(cleanVoterId) : null;
    final cleanMobile = AppTranslations.normalizeAsciiDigits(
      (application.applicantMobile ?? '').trim(),
    ).replaceAll(RegExp(r'\D'), '');
    final cleanNotes = (application.notes ?? '').trim();

    return {
      if (!forUpdate && tenantId != null && tenantId.trim().isNotEmpty)
        'tenant_id': tenantId.trim(),
      'voter_id': parsedVoterId,
      'applicant_name': application.applicantName.trim(),
      'applicant_mobile': cleanMobile.isNotEmpty ? cleanMobile : null,
      'form_type': normalizeFormType(application.formType),
      'status': normalizeStatus(application.status),
      'notes': cleanNotes.isNotEmpty ? cleanNotes : null,
      if (!forUpdate && userId != null && userId.trim().isNotEmpty)
        'created_by': userId.trim(),
    };
  }

  Future<List<VoterApplicationModel>> getApplications({
    String? searchQuery,
    String? statusFilter,
    String? formTypeFilter,
  }) async {
    try {
      var dbQuery = _client.from('voter_applications').select('*');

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
          .map((item) => VoterApplicationModel.fromJson(item as Map<String, dynamic>))
          .toList();

      if (statusFilter != null && statusFilter.trim().isNotEmpty && statusFilter != 'All') {
        final targetStatus = statusFilter.trim().toLowerCase();
        list = list.where((a) => a.status.trim().toLowerCase() == targetStatus).toList();
      }

      if (formTypeFilter != null && formTypeFilter.trim().isNotEmpty && formTypeFilter != 'All') {
        final targetForm = normalizeFormType(formTypeFilter);
        list = list.where((a) => normalizeFormType(a.formType) == targetForm).toList();
      }

      if (searchQuery != null && searchQuery.trim().isNotEmpty) {
        final q = searchQuery.trim().toLowerCase();
        list = list.where((a) {
          return a.applicantName.toLowerCase().contains(q) ||
              (a.applicantMobile?.toLowerCase().contains(q) ?? false) ||
              (a.notes?.toLowerCase().contains(q) ?? false);
        }).toList();
      }

      return list;
    } catch (_) {
      return [];
    }
  }

  Future<VoterApplicationModel?> getApplicationById(String id) async {
    try {
      var query = _client.from('voter_applications').select('*').eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.maybeSingle();
      if (response == null) return null;
      return VoterApplicationModel.fromJson(response);
    } catch (_) {
      return null;
    }
  }

  Future<VoterApplicationModel> addApplication(VoterApplicationModel application) async {
    final data = buildApplicationPayload(
      application,
      tenantId: _resolvedTenantId,
      userId: _client.auth.currentUser?.id,
      forUpdate: false,
    );

    final res = await _client
        .from('voter_applications')
        .insert(data)
        .select()
        .single();

    await DeltaSyncCache.clear(_cacheKey);
    return VoterApplicationModel.fromJson(res);
  }

  Future<void> updateApplication(VoterApplicationModel application) async {
    final data = buildApplicationPayload(
      application,
      tenantId: _resolvedTenantId,
      forUpdate: true,
    );
    var query = _client.from('voter_applications').update(data).eq('id', application.id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
  }

  Future<void> deleteApplication(String id) async {
    var query = _client.from('voter_applications').delete().eq('id', id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
  }

  Future<List<VoterModel>> searchVoters(String query) async {
    if (query.trim().length < 2) return [];
    return _votersRepo.getVoters(query: query, pageSize: 20);
  }

  Future<Map<String, dynamic>> getStatistics() async {
    final list = await getApplications();
    final total = list.length;
    final submitted = list.where((a) => a.status.toLowerCase() == 'submitted').length;
    final pending = list.where((a) => a.status.toLowerCase() == 'pending').length;
    final approved = list.where((a) => a.status.toLowerCase() == 'approved').length;
    final rejected = list.where((a) => a.status.toLowerCase() == 'rejected').length;

    return {
      'total': total,
      'submitted': submitted,
      'pending': pending,
      'approved': approved,
      'rejected': rejected,
    };
  }
}
