import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/realtime_sync_service.dart';
import '../../core/utils/server_time_service.dart';
import '../../core/services/delta_sync_cache.dart';
import '../models/letter_model.dart';
import '../models/letter_type_model.dart';
import '../models/paginated_result.dart';
import '../models/tenant_model.dart';

final lettersRepoProvider = Provider<LettersRepository>((ref) => LettersRepository());

class LettersRepository {
  final SupabaseClient _client = SupabaseService.instance.client;

  String? get _tenantId {
    final direct = SupabaseService.instance.activeTenantId;
    if (direct != null && direct.trim().isNotEmpty) return direct.trim();
    final snap = TenantModel.activeTenantSnapshot?.id;
    if (snap != null && snap.trim().isNotEmpty) return snap.trim();
    return null;
  }

  String get _resolvedTenantId =>
      (_tenantId != null && _tenantId!.trim().isNotEmpty)
          ? _tenantId!.trim()
          : AppConfig.defaultTenantId;

  Future<List<LetterModel>> getLetters({
    required bool isIncoming,
    int limit = 200,
  }) async {
    final tableName = isIncoming ? 'incoming_letters' : 'letter_requests';
    final effectiveTenant = _tenantId;
    final cacheKey = '${tableName}_$_resolvedTenantId';
    try {
      var query = _client.from(tableName).select('*');

      if (effectiveTenant != null && effectiveTenant.isNotEmpty) {
        query = query.eq('tenant_id', effectiveTenant);
      }

      // Note: `incoming_letters` and `letter_requests` only track `created_at` (no `updated_at` column).
      final response = await query.order('created_at', ascending: false).limit(limit);
      final rows = (response as List<dynamic>)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();

      await DeltaSyncCache.mergeAndSave(
        cacheKey,
        const <Map<String, dynamic>>[],
        rows,
        updatedField: 'created_at',
      );

      return rows
          .map((item) => LetterModel.fromJson(item, isIncoming: isIncoming))
          .toList();
    } catch (_) {
      final cached = await DeltaSyncCache.load(cacheKey);
      if (cached.rows.isNotEmpty) {
        return cached.rows
            .map((item) => LetterModel.fromJson(item, isIncoming: isIncoming))
            .toList();
      }
      return [];
    }
  }

  Future<PaginatedResult<LetterModel>> getPaginatedLetters({
    required bool isIncoming,
    int page = 1,
    int pageSize = 20,
    String? statusFilter,
    String? searchQuery,
  }) async {
    try {
      final tableName = isIncoming ? 'incoming_letters' : 'letter_requests';
      var query = _client.from(tableName).select('*');

      if (_tenantId != null) {
        query = query.eq('tenant_id', _tenantId!);
      }

      if (statusFilter != null && statusFilter != 'All' && statusFilter.isNotEmpty) {
        query = query.eq('status', statusFilter);
      }

      if (searchQuery != null && searchQuery.trim().isNotEmpty) {
        final q = searchQuery.trim();
        query = query.or('letter_number.ilike.%$q%,subject.ilike.%$q%,sender_name.ilike.%$q%,recipient_name.ilike.%$q%');
      }

      final zeroBasedPage = page > 0 ? page - 1 : 0;
      final start = zeroBasedPage * pageSize;
      final end = start + pageSize - 1;

      final response = await query
          .order('created_at', ascending: false)
          .range(start, end)
          .count(CountOption.exact);

      final items = (response.data as List<dynamic>)
          .map((item) => LetterModel.fromJson(item as Map<String, dynamic>, isIncoming: isIncoming))
          .toList();

      final total = response.count;

      return PaginatedResult<LetterModel>(
        items: items,
        totalCount: total > 0 ? total : items.length,
        currentPage: page,
        pageSize: pageSize,
      );
    } catch (_) {
      return PaginatedResult<LetterModel>(
        items: const <LetterModel>[],
        totalCount: 0,
        currentPage: 1,
        pageSize: pageSize,
      );
    }
  }

  Future<LetterModel?> getLetterById(String id, {required bool isIncoming}) async {
    try {
      final tableName = isIncoming ? 'incoming_letters' : 'letter_requests';
      var query = _client.from(tableName).select('*').eq('id', id);

      if (_tenantId != null) {
        query = query.eq('tenant_id', _tenantId!);
      }

      final response = await query.maybeSingle();
      if (response != null) {
        return LetterModel.fromJson(response, isIncoming: isIncoming);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> updateLetterStatus(String id, String newStatus) async {
    var query = _client.from('letter_requests').update({
      'status': newStatus,
    }).eq('id', id);

    if (_tenantId != null) {
      query = query.eq('tenant_id', _tenantId!);
    }

    await query;
    RealtimeSyncService.instance.notifyLocalMutation(const ['letter_requests']);
  }

  Future<void> deleteLetter(String id, {required bool isIncoming}) async {
    final tableName = isIncoming ? 'incoming_letters' : 'letter_requests';
    var query = _client.from(tableName).delete().eq('id', id);

    if (_tenantId != null) {
      query = query.eq('tenant_id', _tenantId!);
    }

    await query;
    RealtimeSyncService.instance.notifyLocalMutation([tableName]);
  }

  @visibleForTesting
  static Map<String, dynamic> buildLetterRequestInsertPayload({
    required String tenantId,
    required String type,
    required String name,
    required String subject,
    required String address,
    required String purpose,
    String? area,
    String? mobile,
    String? gender,
    String? voterId,
    String? addedByStaffId,
    List<String> attachments = const [],
    Map<String, dynamic>? additionalDetails,
  }) {
    final parsedVoterId = voterId != null ? int.tryParse(voterId.trim()) : null;
    final cleanMobile = mobile?.trim() ?? '';
    return <String, dynamic>{
      'type': type,
      'user_id': cleanMobile.isNotEmpty ? cleanMobile : name.trim(),
      if (area != null && area.trim().isNotEmpty) 'area': area.trim(),
      if (parsedVoterId != null) 'voter_id': parsedVoterId,
      'details': {
        'name': name.trim(),
        'subject': subject.trim(),
        'text': address.trim(),
        'address': address.trim(),
        'purpose': purpose.trim(),
        if (cleanMobile.isNotEmpty) 'mobile': cleanMobile,
        if (gender != null && gender.trim().isNotEmpty) 'gender': gender.trim(),
        if (voterId != null && voterId.trim().isNotEmpty) 'voter_id': voterId.trim(),
        if (addedByStaffId != null && addedByStaffId.trim().isNotEmpty)
          'added_by_staff_id': addedByStaffId.trim(),
        if (attachments.isNotEmpty) 'attachments': attachments,
        if (additionalDetails != null) ...additionalDetails,
      },
      'status': 'Pending',
      'tenant_id': tenantId,
    };
  }

  Future<LetterModel> createLetterRequest({
    required String type,
    required String name,
    required String subject,
    required String address,
    required String purpose,
    String? area,
    String? mobile,
    String? gender,
    String? voterId,
    String? addedByStaffId,
    List<String> attachments = const [],
    Map<String, dynamic>? additionalDetails,
  }) async {
    final payload = buildLetterRequestInsertPayload(
      tenantId: _resolvedTenantId,
      type: type,
      name: name,
      subject: subject,
      address: address,
      purpose: purpose,
      area: area,
      mobile: mobile,
      gender: gender,
      voterId: voterId,
      addedByStaffId: addedByStaffId,
      attachments: attachments,
      additionalDetails: additionalDetails,
    );

    final res = await _client.from('letter_requests').insert(payload).select().single();
    RealtimeSyncService.instance.notifyLocalMutation(const ['letter_requests']);
    return LetterModel.fromJson(res, isIncoming: false);
  }

  @visibleForTesting
  static Map<String, dynamic> buildIncomingLetterInsertPayload({
    required String tenantId,
    required String title,
    required String description,
    String? area,
    required DateTime receivedDate,
    required String fileUrl,
    required String fileType,
    String? bearerName,
    String? bearerMobile,
  }) {
    String finalDesc = description;
    if (bearerName != null && bearerName.isNotEmpty) {
      finalDesc += '\n\n--- Bearer Details ---\nName: $bearerName';
      if (bearerMobile != null && bearerMobile.isNotEmpty) {
        finalDesc += '\nMobile: $bearerMobile';
      }
    }

    return <String, dynamic>{
      'title': title.trim(),
      'description': finalDesc,
      if (area != null && area.trim().isNotEmpty) 'area': area.trim(),
      'scanned_file_url': fileUrl,
      'file_type': fileType,
      'received_date': IstDateTime.toUtcIso(receivedDate),
      'tenant_id': tenantId,
    };
  }

  Future<LetterModel> uploadIncomingLetter({
    required String title,
    required String description,
    String? area,
    required DateTime receivedDate,
    required String fileUrl,
    required String fileType,
    String? bearerName,
    String? bearerMobile,
    String? addedByStaffId,
    String? voterId,
  }) async {
    final payload = buildIncomingLetterInsertPayload(
      tenantId: _resolvedTenantId,
      title: title,
      description: description,
      area: area,
      receivedDate: receivedDate,
      fileUrl: fileUrl,
      fileType: fileType,
      bearerName: bearerName,
      bearerMobile: bearerMobile,
    );

    final res = await _client.from('incoming_letters').insert(payload).select().single();
    RealtimeSyncService.instance.notifyLocalMutation(const ['incoming_letters']);
    return LetterModel.fromJson(res, isIncoming: true);
  }

  Future<String?> uploadLetterBytes(
    Uint8List bytes,
    String fileName, {
    String? contentType,
  }) async {
    try {
      return await SupabaseService.instance.uploadBytes(
        bucket: 'documents',
        module: 'letters',
        bytes: bytes,
        fileName: fileName,
        contentType: contentType,
      );
    } catch (_) {
      return null;
    }
  }

  Future<String?> uploadLetterFile(String localPath, String fileName) async {
    try {
      return await SupabaseService.instance.uploadFile(
        bucket: 'documents',
        module: 'letters',
        file: File(localPath),
      );
    } catch (_) {
      return null;
    }
  }

  Future<int> getLettersCount() async {
    try {
      var query = _client.from('letter_requests').select('id');
      if (_tenantId != null) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query;
      return (response as List<dynamic>).length;
    } catch (_) {
      return 0;
    }
  }

  // ─────────────────────────────────────────────────────────────
  // Letter Types Management (from table: letter_types)
  // ─────────────────────────────────────────────────────────────

  Future<List<LetterTypeModel>> getLetterTypes() async {
    try {
      var query = _client.from('letter_types').select('*');
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.or('tenant_id.eq.${_tenantId},tenant_id.is.null');
      }
      final response = await query.order('name');
      final list = (response as List<dynamic>)
          .map((item) => LetterTypeModel.fromJson(item as Map<String, dynamic>))
          .toList();
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<LetterTypeModel?> createLetterType({
    required String name,
    String? nameMarathi,
    String? description,
    String? templateContent,
  }) async {
    final payload = {
      'name': name,
      if (nameMarathi != null) 'name_marathi': nameMarathi,
      if (description != null) 'description': description,
      if (templateContent != null) 'template_content': templateContent,
      'is_active': true,
      if (_tenantId != null) 'tenant_id': _tenantId,
    };

    try {
      final res = await _client.from('letter_types').insert(payload).select().single();
      return LetterTypeModel.fromJson(res);
    } catch (_) {
      return null;
    }
  }

  Future<bool> updateLetterType(LetterTypeModel type) async {
    try {
      final payload = {
        'name': type.name,
        'name_marathi': type.nameMarathi,
        'description': type.description,
        'template_content': type.templateContent,
        'is_active': type.isActive,
      };

      var query = _client.from('letter_types').update(payload).eq('id', type.id);
      if (_tenantId != null) {
        query = query.eq('tenant_id', _tenantId!);
      }
      await query;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> deleteLetterType(String id) async {
    try {
      var query = _client.from('letter_types').delete().eq('id', id);
      if (_tenantId != null) {
        query = query.eq('tenant_id', _tenantId!);
      }
      await query;
      return true;
    } catch (_) {
      return false;
    }
  }

}
