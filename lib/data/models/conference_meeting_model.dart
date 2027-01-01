import '../../core/utils/server_time_service.dart';

class ConferenceMeetingModel {
  final String id;
  final String? tenantId;
  final String title;
  final String meetLink;
  final DateTime scheduledAt;
  final DateTime createdAt;
  final String? createdBy;
  final String status; // 'scheduled' | 'active' | 'ended'
  final int invitedCount;
  final String? notes;

  const ConferenceMeetingModel({
    required this.id,
    this.tenantId,
    required this.title,
    required this.meetLink,
    required this.scheduledAt,
    required this.createdAt,
    this.createdBy,
    this.status = 'scheduled',
    this.invitedCount = 0,
    this.notes,
  });

  ConferenceMeetingModel copyWith({
    String? id,
    String? tenantId,
    String? title,
    String? meetLink,
    DateTime? scheduledAt,
    DateTime? createdAt,
    String? createdBy,
    String? status,
    int? invitedCount,
    String? notes,
  }) {
    return ConferenceMeetingModel(
      id: id ?? this.id,
      tenantId: tenantId ?? this.tenantId,
      title: title ?? this.title,
      meetLink: meetLink ?? this.meetLink,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      createdAt: createdAt ?? this.createdAt,
      createdBy: createdBy ?? this.createdBy,
      status: status ?? this.status,
      invitedCount: invitedCount ?? this.invitedCount,
      notes: notes ?? this.notes,
    );
  }

  factory ConferenceMeetingModel.fromJson(Map<String, dynamic> json) {
    return ConferenceMeetingModel(
      id: json['id']?.toString() ?? '',
      tenantId: json['tenant_id']?.toString(),
      title: json['title']?.toString() ?? 'Ward Conference Meeting',
      meetLink: json['meet_link']?.toString() ?? '',
      scheduledAt: IstDateTime.parseToIst(
        json['scheduled_at'],
        fallback: ServerTimeService.instance.nowIst(),
      ),
      createdAt: IstDateTime.parseToIst(
        json['created_at'],
        fallback: ServerTimeService.instance.nowIst(),
      ),
      createdBy: json['created_by']?.toString(),
      status: json['status']?.toString() ?? 'scheduled',
      invitedCount: (json['invited_count'] as num?)?.toInt() ?? 0,
      notes: json['notes']?.toString(),
    );
  }

  Map<String, dynamic> toJson({String? tenantId}) => {
        if ((tenantId ?? this.tenantId) != null) 'tenant_id': tenantId ?? this.tenantId,
        'title': title,
        'meet_link': meetLink,
        'scheduled_at': scheduledAt.toIso8601String(),
        'status': status,
        'invited_count': invitedCount,
        if (notes != null) 'notes': notes,
        if (createdBy != null) 'created_by': createdBy,
      };
}

