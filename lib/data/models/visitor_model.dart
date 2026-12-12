import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class VisitorModel {
  static const List<String> invitationTypes = [
    'Marriage',
    'Birthday',
    'Opening',
    'Engagement',
    'House Warming',
    'Naming Ceremony',
    'Felicitation',
    'Other',
  ];

  final String id;
  final String name;
  final String mobile;
  final String purpose; // 'Complaint', 'Meeting', 'Invitation', 'Greeting', 'Donation', 'Help', 'Other'
  final String? reference;
  final String? area;
  final String? remarks;
  final DateTime visitDate;
  final String status;
  final String? invitationType; // 'Marriage', 'Birthday', 'Opening', etc.
  final String? eventTitle;
  final String? eventVenue;
  final String? eventDate;
  final String? eventTime;
  final String? amount;
  final String? tenantId;

  VisitorModel({
    required this.id,
    required this.name,
    required this.mobile,
    required this.purpose,
    this.reference,
    this.area,
    this.remarks,
    required this.visitDate,
    this.status = 'CheckedIn',
    this.invitationType,
    this.eventTitle,
    this.eventVenue,
    this.eventDate,
    this.eventTime,
    this.amount,
    this.tenantId,
  });

  bool get isInvitation {
    final p = purpose.trim().toLowerCase();
    return p == 'invitation' || p == 'greeting';
  }

  bool get isToday {
    final now = DateTime.now();
    return visitDate.year == now.year &&
        visitDate.month == now.month &&
        visitDate.day == now.day;
  }

  String get formattedDate {
    return DateFormat('dd MMM yyyy').format(visitDate);
  }

  String get formattedTime {
    return DateFormat('hh:mm a').format(visitDate);
  }

  Color get purposeColor {
    switch (purpose.toLowerCase()) {
      case 'complaint':
        return const Color(0xFFDC2626); // red-600
      case 'meeting':
        return const Color(0xFF0284C7); // blue-600
      case 'greeting':
      case 'invitation':
        return const Color(0xFF7C3AED); // purple-600
      case 'donation':
      case 'help':
        return const Color(0xFF16A34A); // green-600
      default:
        return const Color(0xFF475569); // slate-600
    }
  }

  Color get purposeBgColor {
    switch (purpose.toLowerCase()) {
      case 'complaint':
        return const Color(0xFFFEF2F2);
      case 'meeting':
        return const Color(0xFFF0F9FF);
      case 'greeting':
      case 'invitation':
        return const Color(0xFFF5F3FF);
      case 'donation':
      case 'help':
        return const Color(0xFFF0FDF4);
      default:
        return const Color(0xFFF8FAFC);
    }
  }

  factory VisitorModel.fromJson(Map<String, dynamic> json) {
    DateTime parseDate(dynamic val) {
      if (val == null) return DateTime.now();
      if (val is DateTime) return val;
      try {
        return DateTime.parse(val.toString());
      } catch (_) {
        return DateTime.now();
      }
    }

    // Handle metadata or message JSON (Map or JSON-encoded string)
    Map<String, dynamic>? meta;
    final rawMeta = json['metadata'] ?? json['message'];
    if (rawMeta is Map) {
      meta = Map<String, dynamic>.from(rawMeta);
    } else if (rawMeta is String && rawMeta.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(rawMeta);
        if (decoded is Map) {
          meta = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }

    return VisitorModel(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      mobile: json['mobile']?.toString() ?? '',
      purpose: json['purpose']?.toString() ?? 'Meeting',
      reference: json['reference']?.toString(),
      area: json['area']?.toString(),
      remarks: json['remarks']?.toString(),
      visitDate: parseDate(json['visit_date'] ?? json['created_at']),
      status: json['status']?.toString() ?? 'CheckedIn',
      invitationType: meta?['invitation_type']?.toString() ?? json['invitation_type']?.toString(),
      eventTitle: meta?['event_title']?.toString() ?? json['event_title']?.toString(),
      eventVenue: meta?['event_venue']?.toString() ?? json['event_venue']?.toString(),
      eventDate: meta?['event_date']?.toString(),
      eventTime: meta?['event_time']?.toString(),
      amount: meta?['amount']?.toString(),
      tenantId: json['tenant_id']?.toString(),
    );
  }

  Map<String, dynamic> toJson({String? tenantId}) {
    return {
      'name': name,
      'mobile': mobile,
      'purpose': purpose,
      'reference': reference,
      'area': area,
      'remarks': remarks,
      'visit_date': visitDate.toIso8601String(),
      'status': status,
      'metadata': {
        if (invitationType != null && invitationType!.trim().isNotEmpty)
          'invitation_type': invitationType!.trim(),
        if (eventTitle != null && eventTitle!.trim().isNotEmpty)
          'event_title': eventTitle!.trim(),
        if (eventVenue != null && eventVenue!.trim().isNotEmpty)
          'event_venue': eventVenue!.trim(),
        if (eventDate != null && eventDate!.isNotEmpty) 'event_date': eventDate,
        if (eventTime != null && eventTime!.isNotEmpty) 'event_time': eventTime,
        if (amount != null && amount!.isNotEmpty) 'amount': amount,
      },
      if (tenantId != null) 'tenant_id': tenantId,
    };
  }

  VisitorModel copyWith({
    String? id,
    String? name,
    String? mobile,
    String? purpose,
    String? reference,
    String? area,
    String? remarks,
    DateTime? visitDate,
    String? status,
    String? invitationType,
    String? eventTitle,
    String? eventVenue,
    String? eventDate,
    String? eventTime,
    String? amount,
    String? tenantId,
  }) {
    return VisitorModel(
      id: id ?? this.id,
      name: name ?? this.name,
      mobile: mobile ?? this.mobile,
      purpose: purpose ?? this.purpose,
      reference: reference ?? this.reference,
      area: area ?? this.area,
      remarks: remarks ?? this.remarks,
      visitDate: visitDate ?? this.visitDate,
      status: status ?? this.status,
      invitationType: invitationType ?? this.invitationType,
      eventTitle: eventTitle ?? this.eventTitle,
      eventVenue: eventVenue ?? this.eventVenue,
      eventDate: eventDate ?? this.eventDate,
      eventTime: eventTime ?? this.eventTime,
      amount: amount ?? this.amount,
      tenantId: tenantId ?? this.tenantId,
    );
  }
}

