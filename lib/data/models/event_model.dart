import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/localization/app_translations.dart';
import '../../core/utils/server_time_service.dart';

/// Supported Event Types
enum EventType {
  publicMeeting,
  inauguration,
  rally,
  healthCamp,
  doorToDoor,
  cultural,
  other,
}

extension EventTypeX on EventType {
  String get id {
    switch (this) {
      case EventType.publicMeeting:
        return 'Public Meeting';
      case EventType.inauguration:
        return 'Inauguration';
      case EventType.rally:
        return 'Rally';
      case EventType.healthCamp:
        return 'Health Camp';
      case EventType.doorToDoor:
        return 'Door-to-Door';
      case EventType.cultural:
        return 'Cultural';
      case EventType.other:
        return 'Other';
    }
  }

  String get titleMr {
    switch (this) {
      case EventType.publicMeeting:
        return 'सार्वजनिक सभा';
      case EventType.inauguration:
        return 'उद्घाटन';
      case EventType.rally:
        return 'रॅली / मोर्चा';
      case EventType.healthCamp:
        return 'आरोग्य शिबिर';
      case EventType.doorToDoor:
        return 'गाठीभेटी (Door-to-Door)';
      case EventType.cultural:
        return 'सांस्कृतिक महोत्सव';
      case EventType.other:
        return 'इतर';
    }
  }

  String get titleHi {
    switch (this) {
      case EventType.publicMeeting:
        return 'सार्वजनिक सभा';
      case EventType.inauguration:
        return 'उद्घाटन';
      case EventType.rally:
        return 'रैली / मार्च';
      case EventType.healthCamp:
        return 'स्वास्थ्य शिविर';
      case EventType.doorToDoor:
        return 'घर-घर संपर्क';
      case EventType.cultural:
        return 'सांस्कृतिक उत्सव';
      case EventType.other:
        return 'अन्य';
    }
  }

  String title(String lang) =>
      lang == 'mr' ? titleMr : (lang == 'hi' ? titleHi : id);

  IconData get icon {
    switch (this) {
      case EventType.publicMeeting:
        return Icons.groups_rounded;
      case EventType.inauguration:
        return Icons.celebration_rounded;
      case EventType.rally:
        return Icons.campaign_rounded;
      case EventType.healthCamp:
        return Icons.medical_services_rounded;
      case EventType.doorToDoor:
        return Icons.transfer_within_a_station_rounded;
      case EventType.cultural:
        return Icons.festival_rounded;
      case EventType.other:
        return Icons.event_note_rounded;
    }
  }

  Color get color {
    switch (this) {
      case EventType.publicMeeting:
        return const Color(0xFF0284C7); // Sky Blue
      case EventType.inauguration:
        return const Color(0xFF0369A1); // Deep Sky Blue
      case EventType.rally:
        return const Color(0xFF0EA5E9); // Bright Sky Blue
      case EventType.healthCamp:
        return const Color(0xFF075985); // Dark Sky Blue
      case EventType.doorToDoor:
        return const Color(0xFF1D4ED8); // Brand Blue
      case EventType.cultural:
        return const Color(0xFF334155); // Slate
      case EventType.other:
        return const Color(0xFF64748B); // Muted Slate
    }
  }
}

/// RSVP Status for an attendee
enum RsvpStatus {
  going,
  notGoing,
  maybe,
}

extension RsvpStatusX on RsvpStatus {
  String get id {
    switch (this) {
      case RsvpStatus.going:
        return 'Going';
      case RsvpStatus.notGoing:
        return 'Not Going';
      case RsvpStatus.maybe:
        return 'Maybe';
    }
  }

  String get titleMr {
    switch (this) {
      case RsvpStatus.going:
        return 'येणार';
      case RsvpStatus.notGoing:
        return 'येणार नाही';
      case RsvpStatus.maybe:
        return 'कदाचित';
    }
  }

  String get titleHi {
    switch (this) {
      case RsvpStatus.going:
        return 'उपस्थित रहेंगे';
      case RsvpStatus.notGoing:
        return 'उपस्थित नहीं';
      case RsvpStatus.maybe:
        return 'शायद';
    }
  }

  String title(String lang) =>
      lang == 'mr' ? titleMr : (lang == 'hi' ? titleHi : id);

  Color get color {
    switch (this) {
      case RsvpStatus.going:
        return const Color(0xFF0284C7);
      case RsvpStatus.notGoing:
        return const Color(0xFF64748B);
      case RsvpStatus.maybe:
        return const Color(0xFF0369A1);
    }
  }

  IconData get icon {
    switch (this) {
      case RsvpStatus.going:
        return Icons.check_circle_rounded;
      case RsvpStatus.notGoing:
        return Icons.cancel_rounded;
      case RsvpStatus.maybe:
        return Icons.help_rounded;
    }
  }
}

/// RSVP Record
class EventRsvpModel {
  final String id;
  final String voterName;
  final String voterNameMr;
  final String mobile;
  final String address;
  final RsvpStatus status;
  final String responseSource; // 'WhatsApp Bot', 'Direct', 'SMS', 'Call'
  final DateTime respondedAt;

  const EventRsvpModel({
    required this.id,
    required this.voterName,
    required this.voterNameMr,
    required this.mobile,
    required this.address,
    required this.status,
    required this.responseSource,
    required this.respondedAt,
  });

  EventRsvpModel copyWith({
    String? id,
    String? voterName,
    String? voterNameMr,
    String? mobile,
    String? address,
    RsvpStatus? status,
    String? responseSource,
    DateTime? respondedAt,
  }) {
    return EventRsvpModel(
      id: id ?? this.id,
      voterName: voterName ?? this.voterName,
      voterNameMr: voterNameMr ?? this.voterNameMr,
      mobile: mobile ?? this.mobile,
      address: address ?? this.address,
      status: status ?? this.status,
      responseSource: responseSource ?? this.responseSource,
      respondedAt: respondedAt ?? this.respondedAt,
    );
  }

  factory EventRsvpModel.fromJson(Map<String, dynamic> json) {
    RsvpStatus parseStatus(String? s) {
      if (s == null) return RsvpStatus.going;
      final lower = s.toLowerCase();
      if (lower.contains('not')) return RsvpStatus.notGoing;
      if (lower.contains('maybe')) return RsvpStatus.maybe;
      return RsvpStatus.going;
    }

    DateTime parseDate(dynamic d) {
      return IstDateTime.parseToIst(
        d,
        fallback: ServerTimeService.instance.nowIst(),
      );
    }

    return EventRsvpModel(
      id: json['id']?.toString() ?? '',
      voterName: json['voter_name']?.toString() ?? json['name']?.toString() ?? '',
      voterNameMr: json['voter_name_mr']?.toString() ?? json['voter_name']?.toString() ?? '',
      mobile: json['mobile']?.toString() ?? '',
      address: json['address']?.toString() ?? '',
      status: parseStatus(json['status']?.toString()),
      responseSource: json['response_source']?.toString() ?? 'Direct',
      respondedAt: parseDate(json['responded_at'] ?? json['created_at']),
    );
  }

  Map<String, dynamic> toJson({String? tenantId, String? eventId}) {
    return {
      if (eventId != null) 'event_id': eventId,
      'voter_name': voterName,
      'mobile': mobile,
      'address': address,
      'status': status.id,
      'response_source': responseSource,
      if (tenantId != null) 'tenant_id': tenantId,
    };
  }
}

/// Main Event Model
class EventModel {
  final String id;
  final String title;
  final String titleMr;
  final String description;
  final DateTime eventDate;
  final String eventTime; // e.g. "सकाळी १०:०० वा."
  final String location;
  final String locationMr;
  final EventType type;
  final String rawType;
  final String status; // 'Planned', 'Completed', 'Cancelled'
  final String area;
  final String targetAudience; // 'All', 'Senior Citizens', 'Women', 'Youth', etc.
  final DateTime createdAt;
  final List<EventRsvpModel> rsvps;

  const EventModel({
    required this.id,
    required this.title,
    required this.titleMr,
    required this.description,
    required this.eventDate,
    required this.eventTime,
    required this.location,
    required this.locationMr,
    required this.type,
    String? rawType,
    this.status = 'Planned',
    required this.area,
    this.targetAudience = 'All',
    required this.createdAt,
    this.rsvps = const [],
  }) : rawType = rawType ?? '';

  String get displayTypeId => rawType.trim().isNotEmpty ? rawType.trim() : type.id;

  factory EventModel.fromJson(Map<String, dynamic> json) {
    final rawTypeStr = json['type']?.toString().trim() ?? '';
    EventType parseType(String? t) {
      if (t == null) return EventType.other;
      final lower = t.toLowerCase();
      if (lower.contains('inaugur')) return EventType.inauguration;
      if (lower.contains('meet')) return EventType.publicMeeting;
      if (lower.contains('rally')) return EventType.rally;
      if (lower.contains('health')) return EventType.healthCamp;
      if (lower.contains('door')) return EventType.doorToDoor;
      if (lower.contains('cultur')) return EventType.cultural;
      return EventType.other;
    }

    DateTime parseDate(dynamic d) {
      return IstDateTime.parseToIst(
        d,
        fallback: ServerTimeService.instance.nowIst(),
      );
    }

    List<EventRsvpModel> parseRsvps(dynamic list) {
      if (list is List) {
        return list.map((item) => EventRsvpModel.fromJson(Map<String, dynamic>.from(item as Map))).toList();
      }
      return const [];
    }

    final parsedType = parseType(rawTypeStr);
    return EventModel(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      titleMr: json['title_mr']?.toString() ?? json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      eventDate: parseDate(json['event_date'] ?? json['created_at']),
      eventTime: json['event_time']?.toString() ?? '',
      location: json['location']?.toString() ?? '',
      locationMr: json['location_mr']?.toString() ?? json['location']?.toString() ?? '',
      type: parsedType,
      rawType: rawTypeStr.isNotEmpty ? rawTypeStr : parsedType.id,
      status: json['status']?.toString() ?? 'Planned',
      area: json['area']?.toString() ?? '',
      targetAudience: json['target_audience']?.toString() ?? 'All',
      createdAt: parseDate(json['created_at']),
      rsvps: parseRsvps(json['event_rsvps']),
    );
  }

  Map<String, dynamic> toJson({String? tenantId}) {
    return {
      'title': title,
      'description': description,
      'event_date': eventDate.toIso8601String().split('T')[0],
      'event_time': eventTime,
      'location': location,
      'type': displayTypeId,
      'status': status,
      'area': area,
      'target_audience': targetAudience,
      if (tenantId != null) 'tenant_id': tenantId,
    };
  }

  int get goingCount =>
      rsvps.where((r) => r.status == RsvpStatus.going).length;

  int get notGoingCount =>
      rsvps.where((r) => r.status == RsvpStatus.notGoing).length;

  int get maybeCount =>
      rsvps.where((r) => r.status == RsvpStatus.maybe).length;

  int get totalRsvps => rsvps.length;

  double get goingPercentage {
    if (totalRsvps == 0) return 0.0;
    return (goingCount / totalRsvps) * 100;
  }

  bool get isCompleted =>
      status.toLowerCase() == 'completed' ||
      IstDateTime.toIst(eventDate)
          .isBefore(ServerTimeService.instance.nowIst().subtract(const Duration(days: 1)));

  bool get isUpcoming => !isCompleted && status.toLowerCase() != 'cancelled';

  String get formattedDate => DateFormat('d MMMM yyyy').format(eventDate);

  String get formattedDateShort => DateFormat('dd/MM/yyyy').format(eventDate);

  String get monthShortMr {
    final months = [
      'जाने', 'फेब्रु', 'मार्च', 'एप्रिल', 'मे', 'जून',
      'जुलै', 'ऑगस्ट', 'सप्टें', 'ऑक्टो', 'नोव्हें', 'डिसें'
    ];
    return months[eventDate.month - 1];
  }

  String get monthShortEn => DateFormat('MMM').format(eventDate).toUpperCase();

  String get dayNum => DateFormat('d').format(eventDate);

  String formattedDateFor(String lang) =>
      AppTranslations.formatDate(eventDate, lang, pattern: 'd MMMM yyyy');

  String formattedDateShortFor(String lang) =>
      AppTranslations.formatDate(eventDate, lang, pattern: 'dd/MM/yyyy');

  String monthShortFor(String lang) {
    if (lang == 'mr') return monthShortMr;
    if (lang == 'hi') {
      const monthsHi = [
        'जन', 'फर', 'मार्च', 'अप्रै', 'मई', 'जून',
        'जुल', 'अग', 'सितं', 'अक्टू', 'नवं', 'दिसं'
      ];
      return monthsHi[eventDate.month - 1];
    }
    return monthShortEn;
  }

  String dayNumFor(String lang) => AppTranslations.formatDigits(eventDate.day, lang);

  EventModel copyWith({
    String? id,
    String? title,
    String? titleMr,
    String? description,
    DateTime? eventDate,
    String? eventTime,
    String? location,
    String? locationMr,
    EventType? type,
    String? status,
    String? area,
    String? targetAudience,
    DateTime? createdAt,
    List<EventRsvpModel>? rsvps,
  }) {
    return EventModel(
      id: id ?? this.id,
      title: title ?? this.title,
      titleMr: titleMr ?? this.titleMr,
      description: description ?? this.description,
      eventDate: eventDate ?? this.eventDate,
      eventTime: eventTime ?? this.eventTime,
      location: location ?? this.location,
      locationMr: locationMr ?? this.locationMr,
      type: type ?? this.type,
      status: status ?? this.status,
      area: area ?? this.area,
      targetAudience: targetAudience ?? this.targetAudience,
      createdAt: createdAt ?? this.createdAt,
      rsvps: rsvps ?? this.rsvps,
    );
  }
}

