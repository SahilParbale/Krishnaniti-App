import 'dart:async';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/localization/app_translations.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/delta_sync_cache.dart';
import '../models/event_model.dart';

class ConstituentInviteContact {
  final String id;
  final String name;
  final String nameMr;
  final String mobile;
  final String area;
  final String address;
  final int age;
  final String gender;

  const ConstituentInviteContact({
    required this.id,
    required this.name,
    required this.nameMr,
    required this.mobile,
    required this.area,
    required this.address,
    required this.age,
    required this.gender,
  });
}

class EventsRepository {
  final SupabaseClient _client = SupabaseService.instance.client;

  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId =>
      (_tenantId != null && _tenantId!.trim().isNotEmpty)
          ? _tenantId!.trim()
          : AppConfig.defaultTenantId;
  String get _cacheKey => 'events_$_resolvedTenantId';

  /// Formats hour/minute into 24-hour `HH:mm` for Postgres `time without time zone`.
  @visibleForTesting
  static String formatTime24h(int hour, int minute) {
    final h = hour.clamp(0, 23).toString().padLeft(2, '0');
    final m = minute.clamp(0, 59).toString().padLeft(2, '0');
    return '$h:$m';
  }

  /// Normalizes strings like `10:00`, `10:00 AM`, `02:30 PM`, or `१०:०० AM` to `HH:mm`.
  @visibleForTesting
  static String normalizeEventTimeForDb(String raw) {
    final clean = AppTranslations.normalizeAsciiDigits(raw.trim());
    if (clean.isEmpty) return '';
    final match24 = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?$').firstMatch(clean);
    if (match24 != null) {
      final h = int.tryParse(match24.group(1)!) ?? 0;
      final m = int.tryParse(match24.group(2)!) ?? 0;
      return formatTime24h(h, m);
    }
    final match12 = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)$', caseSensitive: false)
        .firstMatch(clean);
    if (match12 != null) {
      var h = int.tryParse(match12.group(1)!) ?? 0;
      final m = int.tryParse(match12.group(2)!) ?? 0;
      final meridiem = match12.group(3)!.toUpperCase();
      if (meridiem == 'PM' && h < 12) h += 12;
      if (meridiem == 'AM' && h == 12) h = 0;
      return formatTime24h(h, m);
    }
    return clean;
  }

  /// Builds the `public.events` insert/update payload matching Web `EventManagement.tsx`.
  @visibleForTesting
  static Map<String, dynamic> buildEventPayload(
    EventModel event, {
    String? tenantId,
    bool includeTenantId = true,
  }) {
    final normalizedTime = normalizeEventTimeForDb(event.eventTime);
    final payload = <String, dynamic>{
      'title': event.title.trim(),
      'description': event.description.trim(),
      'event_date': event.eventDate.toIso8601String().split('T')[0],
      if (normalizedTime.isNotEmpty) 'event_time': normalizedTime,
      'location': event.location.trim(),
      'area': event.area.trim(),
      'type': event.type.id,
      'target_audience': event.targetAudience.trim().isNotEmpty
          ? event.targetAudience.trim()
          : 'All',
      'status': event.status.trim().isNotEmpty ? event.status.trim() : 'Planned',
      if (includeTenantId && tenantId != null && tenantId.trim().isNotEmpty)
        'tenant_id': tenantId.trim(),
    };
    return payload;
  }

  Future<List<EventModel>> getEvents() async {
    try {
      final response = await DeltaSyncCache.sync(_cacheKey, (_) async {
        var query = _client.from('events').select('*, event_rsvps(*)');
        if (_tenantId != null && _tenantId!.isNotEmpty) {
          query = query.eq('tenant_id', _tenantId!);
        }
        final res = await query.order('event_date', ascending: false);
        return (res as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
      return (response as List<dynamic>)
          .map((item) => EventModel.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
    } catch (_) {
      // Fallback if event_rsvps join fails
      try {
        var query2 = _client.from('events').select('*');
        if (_tenantId != null && _tenantId!.isNotEmpty) {
          query2 = query2.eq('tenant_id', _tenantId!);
        }
        final response2 = await query2.order('event_date', ascending: false);
        return (response2 as List<dynamic>)
            .map((item) => EventModel.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList();
      } catch (_) {
        return [];
      }
    }
  }

  Future<EventModel?> getEventById(String id) async {
    try {
      var query = _client.from('events').select('*, event_rsvps(*)').eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.maybeSingle();
      if (response != null) {
        return EventModel.fromJson(Map<String, dynamic>.from(response));
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<EventModel> createEvent(EventModel event) async {
    final payload = buildEventPayload(
      event,
      tenantId: _resolvedTenantId,
      includeTenantId: true,
    );
    final response = await _client
        .from('events')
        .insert(payload)
        .select('*, event_rsvps(*)')
        .single();
    await DeltaSyncCache.clear(_cacheKey);
    return EventModel.fromJson(Map<String, dynamic>.from(response));
  }

  Future<EventModel> updateEvent(EventModel event) async {
    final payload = buildEventPayload(
      event,
      tenantId: _resolvedTenantId,
      includeTenantId: false,
    );
    var query = _client.from('events').update(payload).eq('id', event.id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    final response = await query.select('*, event_rsvps(*)').single();
    await DeltaSyncCache.clear(_cacheKey);
    return EventModel.fromJson(Map<String, dynamic>.from(response));
  }

  Future<void> deleteEvent(String id) async {
    var query = _client.from('events').delete().eq('id', id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
  }

  Future<void> addRsvp(String eventId, EventRsvpModel rsvp) async {
    try {
      final payload = rsvp.toJson(tenantId: _tenantId, eventId: eventId);
      await _client.from('event_rsvps').insert(payload);
    } catch (_) {}
  }

  Future<List<ConstituentInviteContact>> getVotersForInvites({
    String? nameSearch,
    String? addressSearch,
    int? ageMin,
    int? ageMax,
  }) async {
    try {
      var query = _client
          .from('voters')
          .select('id, name_english, name_marathi, mobile, address_english, address_marathi, age, gender')
          .not('mobile', 'is', null)
          .neq('mobile', '');

      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }

      if (nameSearch != null && nameSearch.trim().length >= 2) {
        final term = nameSearch.trim();
        query = query.or('name_english.ilike.%$term%,name_marathi.ilike.%$term%');
      }

      if (addressSearch != null && addressSearch.trim().length >= 2) {
        final term = addressSearch.trim();
        query = query.or('address_english.ilike.%$term%,address_marathi.ilike.%$term%');
      }

      if (ageMin != null) {
        query = query.gte('age', ageMin);
      }

      if (ageMax != null) {
        query = query.lte('age', ageMax);
      }

      final response = await query.limit(80);
      return (response as List<dynamic>).map((r) {
        final map = Map<String, dynamic>.from(r as Map);
        return ConstituentInviteContact(
          id: map['id']?.toString() ?? '',
          name: map['name_english']?.toString() ?? map['name_marathi']?.toString() ?? '',
          nameMr: map['name_marathi']?.toString() ?? map['name_english']?.toString() ?? '',
          mobile: map['mobile']?.toString() ?? '',
          area: map['address_marathi']?.toString() ?? map['address_english']?.toString() ?? '',
          address: map['address_english']?.toString() ?? map['address_marathi']?.toString() ?? '',
          age: map['age'] is int ? map['age'] : int.tryParse(map['age']?.toString() ?? '0') ?? 0,
          gender: map['gender']?.toString() ?? 'M',
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }
}

final eventsRepoProvider = Provider<EventsRepository>((ref) {
  return EventsRepository();
});
