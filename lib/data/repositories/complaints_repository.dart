import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/baileys_bot_service.dart';
import '../../core/services/cloudflare_r2_storage_transport.dart';
import '../../core/services/media_storage_service.dart';
import '../../core/services/realtime_sync_service.dart';
import '../../core/services/supabase_service.dart';
import '../../core/utils/server_time_service.dart';
import '../models/complaint_model.dart';
import '../models/paginated_result.dart';
import '../models/staff_model.dart';
import '../models/tenant_model.dart';

class ComplaintsRefreshNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final complaintsRefreshProvider =
    NotifierProvider<ComplaintsRefreshNotifier, int>(ComplaintsRefreshNotifier.new);

final complaintsRepoProvider = Provider((ref) => ComplaintsRepository());

class ComplaintsRepository {
  ComplaintsRepository({
    SupabaseClient? client,
    String? tenantIdOverride,
  })  : _clientOverride = client,
        _tenantIdOverride = tenantIdOverride;

  final SupabaseClient? _clientOverride;
  final String? _tenantIdOverride;

  static final RegExp _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  SupabaseClient get _client => _clientOverride ?? SupabaseService.instance.client;

  String? get _tenantId {
    final raw = _tenantIdOverride ?? SupabaseService.instance.activeTenantId;
    if (raw != null && raw.trim().isNotEmpty) return raw.trim();
    final snap = TenantModel.activeTenantSnapshot?.id;
    if (snap != null && snap.trim().isNotEmpty) return snap.trim();
    return null;
  }

  String get _resolvedTenantId {
    final direct = _tenantId;
    if (direct != null && direct.isNotEmpty) return direct;
    try {
      final metaTenant = _client.auth.currentUser?.userMetadata?['tenant_id']?.toString().trim();
      if (metaTenant != null && metaTenant.isNotEmpty) return metaTenant;
    } catch (_) {}
    return AppConfig.defaultTenantId;
  }

  static String get _defaultSource =>
      (!kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux))
          ? 'Desktop App'
          : 'Mobile App';

  static String? _formatWardLocation(String? ward, String? effectiveArea) {
    final trimmedWard = ward?.trim() ?? '';
    if (trimmedWard.isNotEmpty) {
      if (trimmedWard.startsWith('Sector') || trimmedWard.startsWith('Ward')) {
        return trimmedWard;
      }
      return 'Ward $trimmedWard';
    }
    final trimmedArea = effectiveArea?.trim() ?? '';
    return trimmedArea.isNotEmpty ? trimmedArea : null;
  }

  /// Builds an insert payload strictly aligned with the Postgres `public.complaints` schema
  /// (never sending non-existent columns such as `ward`, `citizen_name`, `citizen_mobile`,
  /// `title`, `description`, or `photos` which cause PostgREST PGRST204 insert failures).
  @visibleForTesting
  static Map<String, dynamic> buildComplaintInsertPayload({
    required String tenantId,
    required String title,
    required String description,
    required String category,
    String? ward,
    String? area,
    String? society,
    String? citizenName,
    String? citizenMobile,
    String? voterId,
    String? addedByStaffId,
    String? priority,
    String? peopleAffected,
    String? source,
    String? assignedTo,
    List<String> photos = const [],
    List<ComplaintAttachment> attachments = const [],
  }) {
    final trimmedArea = area?.trim() ?? '';
    final trimmedSociety = society?.trim() ?? '';
    final effectiveArea = trimmedSociety.isNotEmpty
        ? (trimmedArea.isNotEmpty ? '$trimmedSociety, $trimmedArea' : trimmedSociety)
        : (trimmedArea.isNotEmpty ? trimmedArea : null);

    final locationStr = _formatWardLocation(ward, effectiveArea);
    final trimmedName = citizenName?.trim();
    final trimmedMobile = citizenMobile?.trim();
    final trimmedVoter = voterId?.trim();
    final trimmedStaff = addedByStaffId?.trim();
    final trimmedAffected = peopleAffected?.trim();
    final trimmedAssigned = assignedTo?.trim();

    final firstAttachmentImage = attachments
        .where((a) => a.isImage && a.url.trim().isNotEmpty)
        .map((a) => a.url.trim())
        .firstOrNull;
    final firstPhoto = photos
        .where((p) => p.trim().isNotEmpty)
        .map((p) => p.trim())
        .firstOrNull;
    final imageUrl = firstPhoto ?? firstAttachmentImage;

    final meta = <String, dynamic>{
      if (trimmedName != null && trimmedName.isNotEmpty) 'submitter_name': trimmedName,
      if (trimmedMobile != null && trimmedMobile.isNotEmpty) 'submitter_mobile': trimmedMobile,
      if (trimmedAffected != null && trimmedAffected.isNotEmpty) 'people_affected': trimmedAffected,
      'original_title': title.trim(),
      'original_description': description.trim(),
      if (trimmedSociety.isNotEmpty) 'society': trimmedSociety,
    };

    return <String, dynamic>{
      'tenant_id': tenantId,
      'problem': description.trim().isNotEmpty ? '${title.trim()}\n${description.trim()}' : title.trim(),
      'category': category,
      'status': 'Pending',
      'priority': (priority != null && priority.trim().isNotEmpty) ? priority.trim() : 'Medium',
      if (locationStr != null && locationStr.isNotEmpty) 'location': locationStr,
      if (effectiveArea != null && effectiveArea.isNotEmpty) 'area': effectiveArea,
      'source': (source != null && source.trim().isNotEmpty) ? source.trim() : _defaultSource,
      if (trimmedName != null && trimmedName.isNotEmpty) 'user_name': trimmedName,
      if (trimmedVoter != null && trimmedVoter.isNotEmpty) 'voter_id': trimmedVoter,
      if (trimmedStaff != null && _uuidRegex.hasMatch(trimmedStaff))
        'added_by_staff_id': trimmedStaff,
      if (trimmedAssigned != null && trimmedAssigned.isNotEmpty) 'assigned_to': trimmedAssigned,
      if (imageUrl != null && imageUrl.isNotEmpty) 'image_url': imageUrl,
      if (attachments.isNotEmpty) 'attachments': attachments.map((a) => a.toJson()).toList(),
      'description_meta': meta,
    };
  }

  /// Builds an insert payload strictly aligned with `public.personal_requests`.
  @visibleForTesting
  static Map<String, dynamic> buildPersonalRequestInsertPayload({
    required String tenantId,
    required String reporterName,
    required String reporterMobile,
    required String requestType,
    required String description,
    String? voterId,
    List<ComplaintAttachment> attachments = const [],
  }) {
    final parsedVoterId = voterId != null ? int.tryParse(voterId.trim()) : null;
    return <String, dynamic>{
      'tenant_id': tenantId,
      'user_id': 'Manual',
      'reporter_name': reporterName.trim(),
      'reporter_mobile': reporterMobile.trim(),
      'request_type': requestType,
      'category': requestType,
      'description': description.trim(),
      'status': 'Pending',
      if (attachments.isNotEmpty) 'attachments': attachments.map((a) => a.toJson()).toList(),
      if (parsedVoterId != null) 'voter_id': parsedVoterId,
    };
  }

  String _getTableForId(String id) {
    if (id.startsWith('pr-')) return 'personal_requests';
    if (id.startsWith('ap-')) return 'area_problems';
    return 'complaints';
  }

  String _getActualId(String id) {
    if (id.startsWith('pr-')) return id.substring(3);
    if (id.startsWith('ap-')) return id.substring(3);
    return id;
  }

  static const String _complaintsSelectWithVoter =
      '*, voter:voters(name_english, name_marathi, mobile)';

  /// Hydrates `assignedStaffName`, `assignedStaffMobile`, `addedByStaffName`,
  /// and missing `voter` (`citizenName`, `citizenNameMarathi`, `citizenMobile`)
  /// matching Web (`ComplaintList.tsx` / `ComplaintDetail.tsx`).
  Future<List<ComplaintModel>> _hydrateComplaints(List<ComplaintModel> items) async {
    if (items.isEmpty) return items;

    final needsStaff = items.any((c) =>
        (c.assignedTo != null &&
            c.assignedTo!.trim().isNotEmpty &&
            (c.assignedStaffName == null || c.assignedStaffName!.trim().isEmpty)) ||
        (c.addedByStaffId != null &&
            c.addedByStaffId!.trim().isNotEmpty &&
            (c.addedByStaffName == null || c.addedByStaffName!.trim().isEmpty)));

    final Map<String, StaffModel> staffById = {};
    if (needsStaff) {
      final staff = await getStaffList();
      for (final s in staff) {
        staffById[s.id] = s;
      }
    }

    final missingVoterIds = items
        .where((c) =>
            c.voterId != null &&
            c.voterId!.trim().isNotEmpty &&
            (c.citizenName == null || c.citizenName!.trim().isEmpty) &&
            (c.citizenNameMarathi == null || c.citizenNameMarathi!.trim().isEmpty))
        .map((c) => c.voterId!.trim())
        .toSet()
        .toList();

    final Map<String, Map<String, dynamic>> voterById = {};
    if (missingVoterIds.isNotEmpty) {
      try {
        final dynamicFilterIds = missingVoterIds
            .map((id) => int.tryParse(id) ?? id)
            .toList();
        final vRes = await _client
            .from('voters')
            .select('id, name_english, name_marathi, mobile')
            .inFilter('id', dynamicFilterIds);
        for (final row in (vRes as List<dynamic>)) {
          final map = Map<String, dynamic>.from(row as Map);
          final vid = map['id']?.toString();
          if (vid != null) voterById[vid] = map;
        }
      } catch (_) {}
    }

    return items.map((c) {
      String? assignedName = c.assignedStaffName;
      String? assignedMobile = c.assignedStaffMobile;
      if ((assignedName == null || assignedName.trim().isEmpty) &&
          c.assignedTo != null &&
          c.assignedTo!.trim().isNotEmpty) {
        final s = staffById[c.assignedTo!.trim()];
        if (s != null) {
          assignedName = s.name;
          assignedMobile = s.mobile;
        }
      }

      String? addedByName = c.addedByStaffName;
      if ((addedByName == null || addedByName.trim().isEmpty) &&
          c.addedByStaffId != null &&
          c.addedByStaffId!.trim().isNotEmpty) {
        addedByName = staffById[c.addedByStaffId!.trim()]?.name;
      }

      String? citizenName = c.citizenName;
      String? citizenNameMr = c.citizenNameMarathi;
      String? citizenMobile = c.citizenMobile;
      if ((citizenName == null || citizenName.trim().isEmpty) &&
          c.voterId != null &&
          c.voterId!.trim().isNotEmpty) {
        final v = voterById[c.voterId!.trim()];
        if (v != null) {
          final vEn = v['name_english']?.toString().trim();
          final vMr = v['name_marathi']?.toString().trim();
          citizenName = (vEn != null && vEn.isNotEmpty) ? vEn : ((vMr != null && vMr.isNotEmpty) ? vMr : null);
          citizenNameMr = (vMr != null && vMr.isNotEmpty) ? vMr : null;
          if (citizenMobile == null || citizenMobile.trim().isEmpty) {
            final vm = v['mobile']?.toString().trim();
            if (vm != null && vm.isNotEmpty) citizenMobile = vm;
          }
        }
      }

      return c.copyWith(
        assignedStaffName: assignedName,
        assignedStaffMobile: assignedMobile,
        addedByStaffName: addedByName,
        citizenName: citizenName,
        citizenNameMarathi: citizenNameMr,
        citizenMobile: citizenMobile,
      );
    }).toList();
  }

  Future<List<ComplaintModel>> getComplaints({
    String? statusFilter,
    String? searchQuery,
    int limit = 100,
  }) async {
    try {
      dynamic response;
      try {
        var query = _client.from('complaints').select(_complaintsSelectWithVoter);
        if (_tenantId != null) {
          query = query.eq('tenant_id', _tenantId!);
        }
        if (statusFilter != null && statusFilter != 'All' && statusFilter.isNotEmpty) {
          query = query.eq('status', statusFilter);
        }
        response = await query.order('created_at', ascending: false).limit(limit);
      } catch (_) {
        var fallbackQuery = _client.from('complaints').select('*');
        if (_tenantId != null) {
          fallbackQuery = fallbackQuery.eq('tenant_id', _tenantId!);
        }
        if (statusFilter != null && statusFilter != 'All' && statusFilter.isNotEmpty) {
          fallbackQuery = fallbackQuery.eq('status', statusFilter);
        }
        response = await fallbackQuery.order('created_at', ascending: false).limit(limit);
      }

      final list = (response as List<dynamic>)
          .map((item) => ComplaintModel.fromJson(item as Map<String, dynamic>))
          .toList();
      return await _hydrateComplaints(list);
    } catch (e) {
      return [];
    }
  }

  Future<PaginatedResult<ComplaintModel>> getPaginatedComplaints({
    int page = 1,
    int pageSize = 20,
    String? statusFilter,
    String? searchQuery,
    String? categoryFilter,
    String? priorityFilter,
  }) async {
    try {
      var query = _client.from('complaints').select('*');

      if (_tenantId != null) {
        query = query.eq('tenant_id', _tenantId!);
      }

      if (statusFilter != null && statusFilter != 'All' && statusFilter.isNotEmpty) {
        query = query.eq('status', statusFilter);
      }

      if (categoryFilter != null && categoryFilter != 'All' && categoryFilter.isNotEmpty) {
        query = query.eq('category', categoryFilter);
      }

      if (priorityFilter != null && priorityFilter != 'All' && priorityFilter.isNotEmpty) {
        query = query.eq('priority', priorityFilter);
      }

      if (searchQuery != null && searchQuery.trim().isNotEmpty) {
        final q = searchQuery.trim();
        query = query.or('problem.ilike.%$q%,user_name.ilike.%$q%,user_id.ilike.%$q%,area.ilike.%$q%,location.ilike.%$q%');
      }

      final zeroBasedPage = page > 0 ? page - 1 : 0;
      final start = zeroBasedPage * pageSize;
      final end = start + pageSize - 1;

      final response = await query
          .order('created_at', ascending: false)
          .range(start, end)
          .count(CountOption.exact);

      final items = (response.data as List<dynamic>)
          .map((item) => ComplaintModel.fromJson(item as Map<String, dynamic>))
          .toList();
      final hydrated = await _hydrateComplaints(items);

      final total = response.count;

      return PaginatedResult<ComplaintModel>(
        items: hydrated,
        totalCount: total > 0 ? total : hydrated.length,
        currentPage: page,
        pageSize: pageSize,
      );
    } catch (_) {
      return PaginatedResult<ComplaintModel>(
        items: const <ComplaintModel>[],
        totalCount: 0,
        currentPage: 1,
        pageSize: pageSize,
      );
    }
  }

  Future<ComplaintModel?> getComplaintById(String id) async {
    try {
      final table = _getTableForId(id);
      final actualId = _getActualId(id);

      if (table == 'complaints') {
        Map<String, dynamic>? res;
        try {
          var query = _client.from('complaints').select(_complaintsSelectWithVoter).eq('id', actualId);
          if (_tenantId != null) {
            query = query.eq('tenant_id', _tenantId!);
          }
          res = await query.maybeSingle();
        } catch (_) {
          var fallbackQuery = _client.from('complaints').select('*').eq('id', actualId);
          if (_tenantId != null) {
            fallbackQuery = fallbackQuery.eq('tenant_id', _tenantId!);
          }
          res = await fallbackQuery.maybeSingle();
        }
        if (res != null) {
          final hydrated = await _hydrateComplaints([ComplaintModel.fromJson(res)]);
          return hydrated.first;
        }
      } else {
        var query = _client.from(table).select('*').eq('id', actualId);
        if (_tenantId != null) {
          query = query.eq('tenant_id', _tenantId!);
        }
        final res = await query.maybeSingle();
        if (res != null) {
          final data = Map<String, dynamic>.from(res);
          // Preserve prefix id
          data['id'] = id;
          final hydrated = await _hydrateComplaints([ComplaintModel.fromJson(data)]);
          return hydrated.first;
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  List<StaffModel>? _cachedStaff;
  String? _cachedStaffTenantId;

  Future<List<StaffModel>> getStaffList({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _cachedStaff != null &&
        _cachedStaffTenantId == _tenantId) {
      return _cachedStaff!;
    }
    try {
      var query = _client.from('staff').select('*');
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.order('name');
      final list = (response as List<dynamic>)
          .map((item) => StaffModel.fromJson(item as Map<String, dynamic>))
          .toList();

      _cachedStaff = list;
      _cachedStaffTenantId = _tenantId;
      return _cachedStaff!;
    } catch (_) {
      return _cachedStaffTenantId == _tenantId ? (_cachedStaff ?? []) : [];
    }
  }

  Future<void> assignStaff(
    String complaintId,
    String staffId, {
    String? staffMobile,
    String? staffName,
  }) async {
    final table = _getTableForId(complaintId);
    final actualId = _getActualId(complaintId);
    final serverNow = table != 'complaints'
        ? await ServerTimeService.instance.getServerNowUtcIso()
        : null;

    var query = _client.from(table).update({
      'assigned_to': staffId,
      'status': 'Assigned',
      if (table != 'complaints') 'updated_at': serverNow,
    }).eq('id', actualId);

    if (_tenantId != null) {
      query = query.eq('tenant_id', _tenantId!);
    }

    await query;
    RealtimeSyncService.instance.notifyLocalMutation([table]);

    // Trigger Baileys staff WhatsApp notification (works from Desktop & Mobile
    // whenever the tenant's Baileys bot session is linked on Desktop).
    final tenantId = _tenantId;
    if (tenantId != null && tenantId.isNotEmpty) {
      unawaited(
        BaileysBotService.instance.notifyStaffAssignment(
          tenantId: tenantId,
          complaintId: actualId,
          table: table,
          staffId: staffId,
          staffMobile: staffMobile,
          staffName: staffName,
        ),
      );
    }
  }

  Future<void> addProgressLog({
    required String complaintId,
    required String note,
    required String status,
    required String updatedBy,
    List<ComplaintAttachment> images = const [],
  }) async {
    final table = _getTableForId(complaintId);
    final actualId = _getActualId(complaintId);

    // Fetch existing description_meta
    var query = _client.from(table).select('description_meta').eq('id', actualId);
    if (_tenantId != null) query = query.eq('tenant_id', _tenantId!);
    final current = await query.maybeSingle();

    Map<String, dynamic> meta = {};
    if (current != null && current['description_meta'] != null) {
      if (current['description_meta'] is Map) {
        meta = Map<String, dynamic>.from(current['description_meta'] as Map);
      } else if (current['description_meta'] is String && (current['description_meta'] as String).isNotEmpty) {
        try {
          meta = Map<String, dynamic>.from(jsonDecode(current['description_meta'] as String) as Map);
        } catch (_) {}
      }
    }

    final timestamp = await ServerTimeService.instance.getServerNowUtcIso();
    final newRecord = {
      'note': note,
      'images': images.map((i) => i.toJson()).toList(),
      'status': status,
      'timestamp': timestamp,
      'updated_by': updatedBy,
    };

    final existingUpdates = meta['progress_updates'] is List
        ? List<dynamic>.from(meta['progress_updates'] as List)
        : <dynamic>[];
    existingUpdates.add(newRecord);
    meta['progress_updates'] = existingUpdates;

    if (status == 'InProgress') {
      meta['work_in_progress'] = {
        'note': note,
        'images': images.map((i) => i.toJson()).toList(),
        'updated_at': timestamp,
        'updated_by': updatedBy,
      };
    } else if (status == 'Resolved') {
      meta['resolution_details'] = {
        'note': note,
        'images': images.map((i) => i.toJson()).toList(),
        'resolved_at': timestamp,
        'resolved_by': updatedBy,
      };
    }

    var updateQuery = _client.from(table).update({
      'status': status,
      'description_meta': meta,
      if (table != 'complaints') 'updated_at': timestamp,
    }).eq('id', actualId);

    if (_tenantId != null) updateQuery = updateQuery.eq('tenant_id', _tenantId!);
    await updateQuery;
    RealtimeSyncService.instance.notifyLocalMutation([table]);
  }

  Future<void> editProgressLog({
    required String complaintId,
    required int logIndex,
    required String note,
    required String status,
    required String updatedBy,
    required List<ComplaintAttachment> images,
  }) async {
    final table = _getTableForId(complaintId);
    final actualId = _getActualId(complaintId);

    var query = _client.from(table).select('description_meta').eq('id', actualId);
    if (_tenantId != null) query = query.eq('tenant_id', _tenantId!);
    final current = await query.maybeSingle();

    Map<String, dynamic> meta = {};
    if (current != null && current['description_meta'] != null) {
      if (current['description_meta'] is Map) {
        meta = Map<String, dynamic>.from(current['description_meta'] as Map);
      } else if (current['description_meta'] is String && (current['description_meta'] as String).isNotEmpty) {
        try {
          meta = Map<String, dynamic>.from(jsonDecode(current['description_meta'] as String) as Map);
        } catch (_) {}
      }
    }

    final existingUpdates = meta['progress_updates'] is List
        ? List<dynamic>.from(meta['progress_updates'] as List)
        : <dynamic>[];

    final original = (logIndex >= 0 && logIndex < existingUpdates.length)
        ? Map<String, dynamic>.from(existingUpdates[logIndex] as Map)
        : <String, dynamic>{};

    final updatedRecord = {
      ...original,
      'note': note,
      'status': status,
      'images': images.map((i) => i.toJson()).toList(),
      'updated_by': updatedBy,
    };

    if (logIndex >= 0 && logIndex < existingUpdates.length) {
      existingUpdates[logIndex] = updatedRecord;
    } else {
      existingUpdates.add(updatedRecord);
    }
    meta['progress_updates'] = existingUpdates;

    final serverNow = await ServerTimeService.instance.getServerNowUtcIso();

    // If updating latest log, sync work_in_progress or resolution_details
    if (logIndex == existingUpdates.length - 1) {
      if (status == 'InProgress') {
        meta['work_in_progress'] = {
          'note': note,
          'images': images.map((i) => i.toJson()).toList(),
          'updated_at': original['timestamp'] ?? serverNow,
          'updated_by': updatedBy,
        };
      } else if (status == 'Resolved') {
        meta['resolution_details'] = {
          'note': note,
          'images': images.map((i) => i.toJson()).toList(),
          'resolved_at': original['timestamp'] ?? serverNow,
          'resolved_by': updatedBy,
        };
      }
    }

    var updateQuery = _client.from(table).update({
      'description_meta': meta,
      if (table != 'complaints') 'updated_at': serverNow,
    }).eq('id', actualId);

    if (_tenantId != null) updateQuery = updateQuery.eq('tenant_id', _tenantId!);
    await updateQuery;
    RealtimeSyncService.instance.notifyLocalMutation([table]);
  }

  Future<void> deleteProgressLog({
    required String complaintId,
    required int logIndex,
  }) async {
    final table = _getTableForId(complaintId);
    final actualId = _getActualId(complaintId);

    var query = _client.from(table).select('description_meta').eq('id', actualId);
    if (_tenantId != null) query = query.eq('tenant_id', _tenantId!);
    final current = await query.maybeSingle();

    Map<String, dynamic> meta = {};
    if (current != null && current['description_meta'] != null) {
      if (current['description_meta'] is Map) {
        meta = Map<String, dynamic>.from(current['description_meta'] as Map);
      } else if (current['description_meta'] is String && (current['description_meta'] as String).isNotEmpty) {
        try {
          meta = Map<String, dynamic>.from(jsonDecode(current['description_meta'] as String) as Map);
        } catch (_) {}
      }
    }

    final existingUpdates = meta['progress_updates'] is List
        ? List<dynamic>.from(meta['progress_updates'] as List)
        : <dynamic>[];

    if (logIndex >= 0 && logIndex < existingUpdates.length) {
      existingUpdates.removeAt(logIndex);
    }
    meta['progress_updates'] = existingUpdates;
    final serverNow = table != 'complaints'
        ? await ServerTimeService.instance.getServerNowUtcIso()
        : null;

    var updateQuery = _client.from(table).update({
      'description_meta': meta,
      if (table != 'complaints') 'updated_at': serverNow,
    }).eq('id', actualId);

    if (_tenantId != null) updateQuery = updateQuery.eq('tenant_id', _tenantId!);
    await updateQuery;
    RealtimeSyncService.instance.notifyLocalMutation([table]);
  }

  Future<void> updateComplaint({
    required String complaintId,
    required String problem,
    required String category,
  }) async {
    final table = _getTableForId(complaintId);
    final actualId = _getActualId(complaintId);

    Map<String, dynamic> updateData = {};
    if (table == 'personal_requests' || table == 'area_problems') {
      final serverNow = await ServerTimeService.instance.getServerNowUtcIso();
      updateData = {
        'description': problem,
        'updated_at': serverNow,
      };
    } else {
      updateData = {
        'problem': problem,
        'category': category,
      };
    }

    var updateQuery = _client.from(table).update(updateData).eq('id', actualId);
    if (_tenantId != null) updateQuery = updateQuery.eq('tenant_id', _tenantId!);
    await updateQuery;
    RealtimeSyncService.instance.notifyLocalMutation([table]);
  }

  static String canonicalMediaKey(String url) {
    final r2Key = CloudflareR2MediaStorageTransport.tryExtractR2Key(url);
    if (r2Key != null) return r2Key;
    final noQuery = url.trim().split('#').first.split('?').first.trim();
    if (noQuery.isEmpty) return '';
    for (final marker in const ['/object/sign/documents/', '/object/public/documents/']) {
      final idx = noQuery.indexOf(marker);
      if (idx != -1) {
        return noQuery.substring(idx + marker.length);
      }
    }
    return noQuery;
  }

  Future<ComplaintModel?> removeAttachmentFromComplaint({
    required String complaintId,
    required String targetUrl,
  }) async {
    final table = _getTableForId(complaintId);
    final actualId = _getActualId(complaintId);
    final targetKey = canonicalMediaKey(targetUrl);
    if (targetKey.isEmpty) return null;

    var fetchQuery = _client.from(table).select('*').eq('id', actualId);
    if (_tenantId != null) fetchQuery = fetchQuery.eq('tenant_id', _tenantId!);
    final row = await fetchQuery.maybeSingle();
    if (row == null) return null;

    final updateData = <String, dynamic>{};
    List<Map<String, dynamic>> remainingAttachments = [];

    if (row.containsKey('attachments')) {
      final rawAttachments = row['attachments'];
      List<dynamic> parsedList = const [];
      if (rawAttachments is List) {
        parsedList = rawAttachments;
      } else if (rawAttachments is String && rawAttachments.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(rawAttachments);
          if (decoded is List) parsedList = decoded;
        } catch (_) {}
      }

      for (final entry in parsedList) {
        if (entry is Map) {
          final map = Map<String, dynamic>.from(entry);
          final entryUrl = (map['url'] ?? '').toString();
          if (canonicalMediaKey(entryUrl) == targetKey) continue;
          remainingAttachments.add(map);
        } else if (entry is String) {
          if (canonicalMediaKey(entry) == targetKey) continue;
          remainingAttachments.add({'url': entry, 'type': 'image/jpeg', 'name': 'Attachment'});
        }
      }
      updateData['attachments'] = remainingAttachments;
    }

    List<String> remainingPhotos = [];
    if (row.containsKey('photos')) {
      final rawPhotos = row['photos'];
      if (rawPhotos is List) {
        remainingPhotos = rawPhotos
            .map((p) => p.toString())
            .where((p) => canonicalMediaKey(p) != targetKey)
            .toList();
      }
      updateData['photos'] = remainingPhotos;
    }

    if (row.containsKey('image_url')) {
      final currentImage = (row['image_url'] ?? '').toString().trim();
      if (canonicalMediaKey(currentImage) == targetKey) {
        String? replacement;
        for (final att in remainingAttachments) {
          final url = (att['url'] ?? '').toString().trim();
          final type = (att['type'] ?? '').toString().toLowerCase();
          if (url.isNotEmpty && (type.startsWith('image/') || type == 'image')) {
            replacement = url;
            break;
          }
        }
        replacement ??= remainingPhotos.firstOrNull;
        updateData['image_url'] = replacement;
      }
    }

    if (row.containsKey('video_url')) {
      final currentVideo = (row['video_url'] ?? '').toString().trim();
      if (canonicalMediaKey(currentVideo) == targetKey) {
        updateData['video_url'] = null;
      }
    }

    if (updateData.isNotEmpty) {
      if (table != 'complaints') {
        updateData['updated_at'] = await ServerTimeService.instance.getServerNowUtcIso();
      }
      var updateQuery = _client.from(table).update(updateData).eq('id', actualId);
      if (_tenantId != null) updateQuery = updateQuery.eq('tenant_id', _tenantId!);
      await updateQuery;
    }

    // Best-effort cleanup in Cloudflare R2 / Supabase Storage when not still referenced in progress logs.
    final isManagedStorageKey = CloudflareR2MediaStorageTransport.isR2Key(targetKey) ||
        (!targetKey.startsWith('http://') &&
            !targetKey.startsWith('https://') &&
            !targetKey.startsWith('data:') &&
            !targetKey.startsWith('blob:'));
    if (isManagedStorageKey) {
      final metaStr = jsonEncode(row['description_meta'] ?? const {});
      if (!metaStr.contains(targetKey)) {
        await SupabaseService.instance.deleteStorageObject(
          targetKey,
          bucket: 'documents',
        );
      }
    }

    return getComplaintById(complaintId);
  }

  Future<void> deleteComplaint(String complaintId) async {
    final table = _getTableForId(complaintId);
    final actualId = _getActualId(complaintId);

    var deleteQuery = _client.from(table).delete().eq('id', actualId);
    if (_tenantId != null) deleteQuery = deleteQuery.eq('tenant_id', _tenantId!);
    await deleteQuery;
    RealtimeSyncService.instance.notifyLocalMutation([table]);
  }

  /// Cross-platform compressed attachment upload (routes to Cloudflare R2 when enabled).
  Future<StoredMediaReference> uploadAttachmentFile(XFile xFile) {
    return SupabaseService.instance.uploadXFile(
      xFile: xFile,
      module: 'complaints',
      bucket: 'documents',
      upsert: true,
    );
  }

  /// Cross-platform media upload (works on Android, iOS, Desktop, and Web).
  Future<String?> uploadMediaBytes(
    Uint8List bytes,
    String fileName, {
    String? contentType,
  }) async {
    try {
      return await SupabaseService.instance.uploadBytes(
        bucket: 'documents',
        module: 'complaints',
        bytes: bytes,
        fileName: fileName,
        contentType: contentType,
      );
    } catch (_) {
      return null;
    }
  }

  Future<String?> uploadMedia(String filePath, String fileName) async {
    try {
      final file = File(filePath);
      if (!file.existsSync()) return null;
      return await SupabaseService.instance.uploadFile(
        bucket: 'documents',
        module: 'complaints',
        file: file,
      );
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, int>> getComplaintStats() async {
    try {
      var query = _client.from('complaints').select('status');
      if (_tenantId != null) {
        query = query.eq('tenant_id', _tenantId!);
      }

      var personalQuery = _client.from('personal_requests').select('status');
      if (_tenantId != null) {
        personalQuery = personalQuery.eq('tenant_id', _tenantId!);
      }

      final responses = await Future.wait([
        query.then((r) => r as List<dynamic>).catchError((_) => <dynamic>[]),
        personalQuery.then((r) => r as List<dynamic>).catchError((_) => <dynamic>[]),
      ]);

      final allRows = [...responses[0], ...responses[1]];

      int pending = 0;
      int inProgress = 0;
      int resolved = 0;

      for (final item in allRows) {
        final status = item['status']?.toString();
        if (status == 'Pending') {
          pending++;
        } else if (status == 'InProgress' || status == 'Assigned') {
          inProgress++;
        } else if (status == 'Resolved' || status == 'Closed') {
          resolved++;
        }
      }

      if (allRows.isEmpty) {
        return {
          'total': 0,
          'pending': 0,
          'inProgress': 0,
          'resolved': 0,
        };
      }
      return {
        'total': allRows.length,
        'pending': pending,
        'inProgress': inProgress,
        'resolved': resolved,
      };
    } catch (_) {
      return {'total': 0, 'pending': 0, 'inProgress': 0, 'resolved': 0};
    }
  }

  Future<List<ComplaintModel>> getPersonalRequests({
    String? statusFilter,
    String? searchQuery,
    int limit = 100,
  }) async {
    try {
      var query = _client.from('personal_requests').select('*');

      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }

      if (statusFilter != null && statusFilter != 'All' && statusFilter.isNotEmpty) {
        query = query.eq('status', statusFilter);
      }

      final response = await query.order('created_at', ascending: false).limit(limit);

      final list = (response as List<dynamic>).map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        map['id'] = 'pr-${map['id']}';
        return ComplaintModel.fromJson(map);
      }).toList();
      return await _hydrateComplaints(list);
    } catch (_) {
      return [];
    }
  }

  Future<ComplaintModel> createComplaint({
    required String title,
    required String description,
    required String category,
    String? ward,
    String? area,
    String? society,
    String? citizenName,
    String? citizenMobile,
    String? voterId,
    String? addedByStaffId,
    String? priority,
    String? peopleAffected,
    List<String> photos = const [],
    List<ComplaintAttachment> attachments = const [],
  }) async {
    final payload = buildComplaintInsertPayload(
      tenantId: _resolvedTenantId,
      title: title,
      description: description,
      category: category,
      ward: ward,
      area: area,
      society: society,
      citizenName: citizenName,
      citizenMobile: citizenMobile,
      voterId: voterId,
      addedByStaffId: addedByStaffId,
      priority: priority,
      peopleAffected: peopleAffected,
      photos: photos,
      attachments: attachments,
    );
    final res = await _client.from('complaints').insert(payload).select().single();
    RealtimeSyncService.instance.notifyLocalMutation(const ['complaints']);
    return ComplaintModel.fromJson(res);
  }

  Future<ComplaintModel> createPersonalRequest({
    required String reporterName,
    required String reporterMobile,
    required String requestType,
    required String description,
    String? voterId,
    String? addedByStaffId,
    List<String> photos = const [],
    List<ComplaintAttachment> attachments = const [],
  }) async {
    final tenantId = _resolvedTenantId;
    final payload = buildPersonalRequestInsertPayload(
      tenantId: tenantId,
      reporterName: reporterName,
      reporterMobile: reporterMobile,
      requestType: requestType,
      description: description,
      voterId: voterId,
      attachments: attachments,
    );

    try {
      final res = await _client.from('personal_requests').insert(payload).select().single();
      final map = Map<String, dynamic>.from(res);
      map['id'] = 'pr-${map['id']}';
      RealtimeSyncService.instance.notifyLocalMutation(const ['personal_requests']);
      return ComplaintModel.fromJson(map);
    } catch (_) {
      // Fallback insert into complaints using strictly valid `complaints` columns
      final fallbackPayload = buildComplaintInsertPayload(
        tenantId: tenantId,
        title: '$requestType - ${reporterName.trim()}',
        description: description,
        category: requestType,
        citizenName: reporterName,
        citizenMobile: reporterMobile,
        voterId: voterId,
        addedByStaffId: addedByStaffId,
        photos: photos,
        attachments: attachments,
      );
      final res = await _client.from('complaints').insert(fallbackPayload).select().single();
      RealtimeSyncService.instance.notifyLocalMutation(const ['complaints']);
      return ComplaintModel.fromJson(res);
    }
  }

  Future<void> updateStatus(String complaintId, String newStatus) async {
    final table = _getTableForId(complaintId);
    final actualId = _getActualId(complaintId);
    final serverNow = table != 'complaints'
        ? await ServerTimeService.instance.getServerNowUtcIso()
        : null;

    var updateQuery = _client.from(table).update({
      'status': newStatus,
      if (table != 'complaints') 'updated_at': serverNow,
    }).eq('id', actualId);

    if (_tenantId != null) updateQuery = updateQuery.eq('tenant_id', _tenantId!);
    await updateQuery;
    RealtimeSyncService.instance.notifyLocalMutation([table]);
  }

  Future<List<ComplaintModel>> getWardProblems() async {
    try {
      final List<ComplaintModel> allProblems = [];

      // 1. Fetch complaints where category is SelfIdentified or general civic issues
      try {
        var cQuery = _client.from('complaints').select('*');
        if (_tenantId != null) {
          cQuery = cQuery.eq('tenant_id', _tenantId!);
        }
        final cRes = await cQuery.order('created_at', ascending: false).limit(80);
        final cList = (cRes as List<dynamic>)
            .map((item) => ComplaintModel.fromJson(item as Map<String, dynamic>))
            .toList();

        final civicComplaints = cList.where((c) {
          final cat = c.category.toLowerCase();
          return cat != 'help' && cat != 'personal help';
        }).toList();

        final selfIdentified = civicComplaints.where((c) => c.category.toLowerCase() == 'selfidentified').toList();
        if (selfIdentified.isNotEmpty) {
          allProblems.addAll(selfIdentified);
        } else {
          allProblems.addAll(civicComplaints);
        }
      } catch (_) {}

      // 2. Fetch area_problems
      try {
        var aQuery = _client.from('area_problems').select('*');
        if (_tenantId != null) {
          aQuery = aQuery.eq('tenant_id', _tenantId!);
        }
        final aRes = await aQuery.order('created_at', ascending: false);
        for (final item in (aRes as List<dynamic>)) {
          final map = Map<String, dynamic>.from(item as Map);
          map['id'] = 'ap-${map['id']}';
          map['category'] = 'SelfIdentified';
          allProblems.add(ComplaintModel.fromJson(map));
        }
      } catch (_) {}

      allProblems.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return await _hydrateComplaints(allProblems);
    } catch (_) {
      return [];
    }
  }

  Future<ComplaintModel> createWardProblem({
    required String title,
    required String description,
    required String category,
    String? area,
    String? location,
    String? citizenName,
    String? citizenMobile,
    String? voterId,
    String? assignedTo,
    List<String> photos = const [],
  }) async {
    final payload = buildComplaintInsertPayload(
      tenantId: _resolvedTenantId,
      title: title,
      description: description,
      category: category.isEmpty ? 'SelfIdentified' : category,
      ward: location ?? '',
      area: area,
      citizenName: citizenName,
      citizenMobile: citizenMobile,
      voterId: voterId,
      assignedTo: assignedTo,
      photos: photos,
    );
    final res = await _client.from('complaints').insert(payload).select().single();
    RealtimeSyncService.instance.notifyLocalMutation(const ['complaints', 'area_problems']);
    return ComplaintModel.fromJson(res);
  }
}
