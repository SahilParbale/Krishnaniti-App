import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/supabase_service.dart';
import '../../core/utils/server_time_service.dart';
import '../../core/services/delta_sync_cache.dart';
import '../models/gb_register_entry_model.dart';

final gbRegisterRepoProvider = Provider<GbRegisterRepository>((ref) {
  return GbRegisterRepository();
});

class GbRegisterRepository {
  final SupabaseClient _client = SupabaseService.instance.client;

  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId =>
      (_tenantId != null && _tenantId!.trim().isNotEmpty)
          ? _tenantId!.trim()
          : AppConfig.defaultTenantId;
  String get _cacheKey => 'gb_register_$_resolvedTenantId';

  @visibleForTesting
  static Map<String, dynamic> buildEntryInsertPayload(
    GbRegisterEntryModel entry, {
    required String tenantId,
  }) {
    final cleanDate = entry.meetingDate.trim();
    return {
      'meeting_date': cleanDate.isNotEmpty ? cleanDate : null,
      'meeting_type': entry.meetingType,
      'subject': entry.subject.trim(),
      'description': entry.description.trim(),
      'department': entry.department.trim(),
      'area': entry.area.trim(),
      'status': entry.status,
      'beneficiaries': entry.beneficiaries?.trim() ?? '',
      'response': entry.response?.trim() ?? '',
      'tags': entry.tags,
      'tenant_id': tenantId.trim(),
    };
  }

  Future<List<GbRegisterEntryModel>> getEntries() async {
    try {
      final response = await DeltaSyncCache.sync(_cacheKey, (lastSyncedAt) async {
        var q = _client.from('gb_diary').select('*');
        if (_tenantId != null && _tenantId!.isNotEmpty) {
          q = q.eq('tenant_id', _tenantId!);
        }
        if (lastSyncedAt != null) {
          q = q.gt('updated_at', lastSyncedAt);
        }
        final res = await q.order('meeting_date', ascending: false);
        return (res as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
      return (response as List<dynamic>)
          .map((item) => GbRegisterEntryModel.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<GbRegisterEntryModel?> getEntryById(String id) async {
    try {
      var query = _client.from('gb_diary').select('*').eq('id', id);
      if (_tenantId != null) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.maybeSingle();
      if (response == null) return null;
      return GbRegisterEntryModel.fromJson(Map<String, dynamic>.from(response));
    } catch (_) {
      return null;
    }
  }

  Future<GbRegisterEntryModel> addEntry(GbRegisterEntryModel entry) async {
    final payload = buildEntryInsertPayload(entry, tenantId: _resolvedTenantId);

    final res = await _client.from('gb_diary').insert(payload).select().single();
    await DeltaSyncCache.clear(_cacheKey);
    return GbRegisterEntryModel.fromJson(Map<String, dynamic>.from(res));
  }

  Future<GbRegisterEntryModel> updateEntry(GbRegisterEntryModel updatedEntry) async {
    final cleanDate = updatedEntry.meetingDate.trim();
    final serverNow = await ServerTimeService.instance.getServerNowUtcIso();
    final payload = {
      'meeting_date': cleanDate.isNotEmpty ? cleanDate : null,
      'meeting_type': updatedEntry.meetingType,
      'subject': updatedEntry.subject.trim(),
      'description': updatedEntry.description.trim(),
      'department': updatedEntry.department.trim(),
      'area': updatedEntry.area.trim(),
      'status': updatedEntry.status,
      'beneficiaries': updatedEntry.beneficiaries?.trim() ?? '',
      'response': updatedEntry.response?.trim() ?? '',
      'tags': updatedEntry.tags,
      'updated_at': serverNow,
    };

    var query = _client.from('gb_diary').update(payload).eq('id', updatedEntry.id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
    return updatedEntry;
  }

  Future<bool> deleteEntry(String id) async {
    try {
      var query = _client.from('gb_diary').delete().eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      await query;
      await DeltaSyncCache.clear(_cacheKey);
      return true;
    } catch (_) {
      return false;
    }
  }
}
