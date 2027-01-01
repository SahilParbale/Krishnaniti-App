import 'dart:convert';
import '../../core/utils/server_time_service.dart';

class ComplaintAttachment {
  final String url;
  final String type; // 'image/jpeg', 'video/mp4', 'application/pdf', etc.
  final String name;
  final int size;
  final int? originalSize;

  ComplaintAttachment({
    required this.url,
    required this.type,
    required this.name,
    this.size = 0,
    this.originalSize,
  });

  bool get isImage {
    final lowerType = type.toLowerCase().trim();
    if (lowerType.startsWith('image/') || lowerType == 'image' || lowerType == 'photo') {
      return true;
    }
    final lowerUrl = url.toLowerCase().split('?').first.split('#').first.trim();
    return lowerUrl.endsWith('.jpg') ||
        lowerUrl.endsWith('.jpeg') ||
        lowerUrl.endsWith('.png') ||
        lowerUrl.endsWith('.webp') ||
        lowerUrl.endsWith('.gif') ||
        lowerUrl.endsWith('.bmp') ||
        lowerUrl.endsWith('.svg');
  }

  bool get isVideo {
    final lowerType = type.toLowerCase().trim();
    if (lowerType.startsWith('video/') || lowerType == 'video') return true;
    final lowerUrl = url.toLowerCase().split('?').first.split('#').first.trim();
    return lowerUrl.endsWith('.mp4') ||
        lowerUrl.endsWith('.mov') ||
        lowerUrl.endsWith('.webm') ||
        lowerUrl.endsWith('.mkv') ||
        lowerUrl.endsWith('.avi');
  }

  bool get isAudio {
    final lowerType = type.toLowerCase().trim();
    if (lowerType.startsWith('audio/') || lowerType == 'audio') return true;
    final lowerUrl = url.toLowerCase().split('?').first.split('#').first.trim();
    return lowerUrl.endsWith('.mp3') ||
        lowerUrl.endsWith('.wav') ||
        lowerUrl.endsWith('.m4a') ||
        lowerUrl.endsWith('.aac') ||
        lowerUrl.endsWith('.ogg');
  }

  bool get isPdf {
    final lowerType = type.toLowerCase().trim();
    if (lowerType.contains('pdf')) return true;
    final lowerUrl = url.toLowerCase().split('?').first.split('#').first.trim();
    return lowerUrl.endsWith('.pdf');
  }

  factory ComplaintAttachment.fromJson(Map<String, dynamic> json) {
    return ComplaintAttachment(
      url: json['url']?.toString() ?? '',
      type: json['type']?.toString() ?? 'image/jpeg',
      name: json['name']?.toString() ?? 'Attachment',
      size: (json['size'] as num?)?.toInt() ?? 0,
      originalSize: (json['original_size'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
    'url': url,
    'type': type,
    'name': name,
    'size': size,
    if (originalSize != null) 'original_size': originalSize,
  };
}

class ComplaintProgressUpdate {
  final String note;
  final String status; // 'InProgress', 'Resolved'
  final DateTime timestamp;
  final String? updatedBy;
  final List<ComplaintAttachment> images;

  ComplaintProgressUpdate({
    required this.note,
    required this.status,
    required this.timestamp,
    this.updatedBy,
    this.images = const [],
  });

  factory ComplaintProgressUpdate.fromJson(Map<String, dynamic> json) {
    final imgs = <ComplaintAttachment>[];
    dynamic rawImages = json['images'] ?? json['photos'];
    if (rawImages is String && rawImages.trim().startsWith('[')) {
      try {
        rawImages = jsonDecode(rawImages);
      } catch (_) {}
    }
    if (rawImages is List) {
      for (final item in rawImages) {
        if (item is Map<String, dynamic>) {
          imgs.add(ComplaintAttachment.fromJson(item));
        } else if (item is Map) {
          imgs.add(ComplaintAttachment.fromJson(Map<String, dynamic>.from(item)));
        } else if (item is String && item.isNotEmpty) {
          imgs.add(ComplaintAttachment(
            url: item,
            type: 'image/jpeg',
            name: 'Photo',
          ));
        }
      }
    }

    DateTime parseTs(dynamic raw) {
      return IstDateTime.parseToIst(
        raw,
        fallback: ServerTimeService.instance.nowIst(),
      );
    }

    DateTime parsedDate;
    if (json['timestamp'] != null) {
      parsedDate = parseTs(json['timestamp']);
    } else if (json['updated_at'] != null) {
      parsedDate = parseTs(json['updated_at']);
    } else if (json['resolved_at'] != null) {
      parsedDate = parseTs(json['resolved_at']);
    } else {
      parsedDate = ServerTimeService.instance.nowIst();
    }

    return ComplaintProgressUpdate(
      note: json['note']?.toString() ?? '',
      status: json['status']?.toString() ?? 'InProgress',
      timestamp: parsedDate,
      updatedBy: json['updated_by']?.toString() ??
          json['updatedBy']?.toString() ??
          json['resolved_by']?.toString(),
      images: imgs,
    );
  }

  Map<String, dynamic> toJson() => {
    'note': note,
    'status': status,
    'timestamp': IstDateTime.toUtcIso(timestamp),
    if (updatedBy != null) 'updated_by': updatedBy,
    'images': images.map((i) => i.toJson()).toList(),
  };

  ComplaintProgressUpdate copyWith({
    String? note,
    String? status,
    DateTime? timestamp,
    String? updatedBy,
    List<ComplaintAttachment>? images,
  }) {
    return ComplaintProgressUpdate(
      note: note ?? this.note,
      status: status ?? this.status,
      timestamp: timestamp ?? this.timestamp,
      updatedBy: updatedBy ?? this.updatedBy,
      images: images ?? this.images,
    );
  }
}

class ComplaintModel {
  final String id;
  final String title;
  final String description;
  final String category;
  final String status; // 'Pending', 'Assigned', 'InProgress', 'Resolved', 'Closed'
  final String? ward;
  final String? area;
  final String? location;
  final String? voterId;
  final String? citizenName;
  final String? citizenNameMarathi;
  final String? citizenMobile;
  final String? assignedTo; // Staff UUID
  final String? assignedStaffName;
  final String? assignedStaffMobile;
  final String? addedByStaffId;
  final String? addedByStaffName;
  final List<String> photos;
  final String? imageUrl;
  final String? videoUrl;
  final String? audioUrl;
  final List<ComplaintAttachment> attachments;
  final List<ComplaintProgressUpdate> progressUpdates;
  final ComplaintProgressUpdate? workInProgress;
  final ComplaintProgressUpdate? resolutionDetails;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final String? tenantId;

  ComplaintModel({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.status,
    this.ward,
    this.area,
    this.location,
    this.voterId,
    this.citizenName,
    this.citizenNameMarathi,
    this.citizenMobile,
    this.assignedTo,
    this.assignedStaffName,
    this.assignedStaffMobile,
    this.addedByStaffId,
    this.addedByStaffName,
    this.photos = const [],
    this.imageUrl,
    this.videoUrl,
    this.audioUrl,
    this.attachments = const [],
    this.progressUpdates = const [],
    this.workInProgress,
    this.resolutionDetails,
    required this.createdAt,
    this.updatedAt,
    this.tenantId,
  });

  bool get isPending => status.toLowerCase() == 'pending';
  bool get isAssigned => status.toLowerCase() == 'assigned';
  bool get isInProgress => status.toLowerCase() == 'inprogress' || status.toLowerCase() == 'assigned';
  bool get isResolved => status.toLowerCase() == 'resolved' || status.toLowerCase() == 'closed';

  /// Resolves the citizen display name matching Web (`ComplaintList.tsx` / `ComplaintDetail.tsx`):
  /// prefers `name_marathi` when [lang] is `'mr'`, otherwise `name_english` (with Marathi fallback).
  String? resolvedCitizenName(String lang) {
    final mr = citizenNameMarathi?.trim() ?? '';
    final en = citizenName?.trim() ?? '';
    if (lang == 'mr' && mr.isNotEmpty) return mr;
    if (en.isNotEmpty) return en;
    if (mr.isNotEmpty) return mr;
    return null;
  }

  factory ComplaintModel.fromJson(Map<String, dynamic> json) {
    // Parse description_meta if present
    Map<String, dynamic>? meta;
    if (json['description_meta'] != null) {
      if (json['description_meta'] is Map) {
        meta = Map<String, dynamic>.from(json['description_meta'] as Map);
      } else if (json['description_meta'] is String && (json['description_meta'] as String).trim().isNotEmpty) {
        try {
          meta = Map<String, dynamic>.from(jsonDecode(json['description_meta'] as String) as Map);
        } catch (_) {}
      }
    }

    // Citizen details matching Web (`ComplaintList.tsx` / `ComplaintDetail.tsx`)
    String? nonEmpty(dynamic v) {
      if (v == null) return null;
      final s = v.toString().trim();
      return s.isEmpty ? null : s;
    }

    String? validMobile(dynamic v) {
      final s = nonEmpty(v);
      if (s == null) return null;
      final lower = s.toLowerCase();
      if (lower == 'manual' || lower == 'whatsapp' || s == '+91' || s == '91') return null;
      return s;
    }

    String? name;
    String? nameMarathi;
    String? mobile;
    if (json['voter'] != null && json['voter'] is Map) {
      final v = json['voter'] as Map<String, dynamic>;
      final vEn = nonEmpty(v['name_english']);
      final vMr = nonEmpty(v['name_marathi']);
      final vFallback = nonEmpty(v['name']);
      name = vEn ?? vMr ?? vFallback;
      nameMarathi = vMr;
      mobile = nonEmpty(v['mobile']);
    }

    if (name == null && mobile == null) {
      // Priority 1: Direct user_name / user_id or reporter_name / reporter_mobile
      name = nonEmpty(json['user_name']) ??
          nonEmpty(json['reporter_name']) ??
          nonEmpty(json['citizen_name']) ??
          nonEmpty(json['name']);
      mobile = validMobile(json['reporter_mobile']) ??
          validMobile(json['citizen_mobile']) ??
          validMobile(json['mobile']) ??
          validMobile(json['user_id']) ??
          validMobile(json['reporter_id']);
    }

    // Priority 2: Metadata fields (`submitter_name`, `userName`, `mobile`, `submitter_mobile`, `userMobile`)
    if (name == null || mobile == null) {
      if (meta != null) {
        name ??= nonEmpty(meta['submitter_name']) ?? nonEmpty(meta['userName']);
        mobile ??= validMobile(meta['mobile']) ??
            validMobile(meta['submitter_mobile']) ??
            validMobile(meta['userMobile']);
      } else if (json['description_meta'] is String) {
        final cleanMeta = (json['description_meta'] as String).trim();
        if (RegExp(r'^\d{10}$').hasMatch(cleanMeta)) {
          mobile ??= cleanMeta;
        }
      }
    }

    // Final fallback on explicit columns
    name ??= nonEmpty(json['citizen_name']) ??
        nonEmpty(json['user_name']) ??
        nonEmpty(json['reporter_name']) ??
        nonEmpty(json['name']);
    mobile ??= validMobile(json['citizen_mobile']) ??
        validMobile(json['mobile']) ??
        validMobile(json['reporter_mobile']) ??
        validMobile(json['user_id']);

    // Extract Title & Description matching ComplaintDetail.tsx logic
    String title = 'Request';
    String description = '';

    if (meta != null && meta['original_title'] != null && meta['original_title'].toString().trim().isNotEmpty) {
      title = meta['original_title'].toString().trim();
      description = meta['original_description']?.toString().trim() ?? json['description']?.toString().trim() ?? '';
    } else if (json['title'] != null && json['title'].toString().trim().isNotEmpty) {
      title = json['title'].toString().trim();
      description = json['description']?.toString().trim() ?? '';
    } else if (json['request_type'] != null && json['request_type'].toString().trim().isNotEmpty) {
      title = json['request_type'].toString().trim();
      description = json['description']?.toString().trim() ?? '';
    } else if (json['problem'] != null && json['problem'].toString().trim().isNotEmpty) {
      final problemStr = json['problem'].toString().trim();
      final parts = problemStr.split('\n');
      if (parts.length > 1) {
        title = parts[0].trim();
        description = parts.sublist(1).join('\n').trim();
      } else {
        title = parts[0].trim();
        description = json['description']?.toString().trim() ?? parts[0].trim();
      }
    } else {
      title = json['description']?.toString().trim() ?? 'Civic Issue';
      description = json['description']?.toString().trim() ?? '';
    }

    if (description.isEmpty && title.isNotEmpty) {
      description = title;
    }

    // Photos & Attachments
    final photosList = <String>[];
    void addPhoto(dynamic p) {
      if (p == null) return;
      if (p is String && p.trim().isNotEmpty) {
        final trimmed = p.trim();
        if (!photosList.contains(trimmed)) photosList.add(trimmed);
      }
    }

    if (json['photos'] != null) {
      if (json['photos'] is List) {
        for (final p in json['photos']) {
          addPhoto(p);
        }
      } else if (json['photos'] is String) {
        final pStr = json['photos'] as String;
        try {
          final decoded = jsonDecode(pStr);
          if (decoded is List) {
            for (final p in decoded) {
              addPhoto(p);
            }
          } else {
            addPhoto(pStr);
          }
        } catch (_) {
          addPhoto(pStr);
        }
      }
    }

    if (json['images'] != null) {
      if (json['images'] is List) {
        for (final p in json['images']) {
          addPhoto(p);
        }
      } else if (json['images'] is String) {
        addPhoto(json['images']);
      }
    }

    if (json['image_url'] != null && json['image_url'].toString().trim().isNotEmpty) {
      addPhoto(json['image_url'].toString());
    }

    final attachmentsList = <ComplaintAttachment>[];
    final seenAttUrls = <String>{};

    void addAttachmentItem(dynamic item) {
      if (item == null) return;
      if (item is Map) {
        final att = ComplaintAttachment.fromJson(Map<String, dynamic>.from(item));
        if (att.url.isNotEmpty && !seenAttUrls.contains(att.url)) {
          seenAttUrls.add(att.url);
          attachmentsList.add(att);
        }
      } else if (item is String && item.trim().isNotEmpty) {
        final trimmed = item.trim();
        if (!seenAttUrls.contains(trimmed)) {
          seenAttUrls.add(trimmed);
          attachmentsList.add(ComplaintAttachment(
            url: trimmed,
            type: 'image/jpeg',
            name: 'Attachment',
          ));
        }
      }
    }

    if (json['attachments'] != null) {
      List rawList = [];
      if (json['attachments'] is List) {
        rawList = json['attachments'] as List;
      } else if (json['attachments'] is String) {
        try {
          final decoded = jsonDecode(json['attachments'] as String);
          if (decoded is List) rawList = decoded;
        } catch (_) {}
      }
      for (final att in rawList) {
        addAttachmentItem(att);
      }
    }

    // Also check meta attachments / photos if any
    if (meta != null) {
      if (meta['attachments'] is List) {
        for (final att in meta['attachments']) {
          addAttachmentItem(att);
        }
      }
      if (meta['photos'] is List) {
        for (final p in meta['photos']) {
          addPhoto(p);
        }
      }
      if (meta['images'] is List) {
        for (final p in meta['images']) {
          addPhoto(p);
        }
      }
    }

    // Progress updates from meta
    ComplaintProgressUpdate? wip;
    if (meta != null && meta['work_in_progress'] != null && meta['work_in_progress'] is Map) {
      wip = ComplaintProgressUpdate.fromJson(Map<String, dynamic>.from(meta['work_in_progress'] as Map));
    }

    ComplaintProgressUpdate? resDetails;
    if (meta != null && meta['resolution_details'] != null && meta['resolution_details'] is Map) {
      resDetails = ComplaintProgressUpdate.fromJson(Map<String, dynamic>.from(meta['resolution_details'] as Map));
    }

    final updatesList = <ComplaintProgressUpdate>[];
    if (meta != null && meta['progress_updates'] != null && meta['progress_updates'] is List) {
      for (final u in meta['progress_updates']) {
        if (u is Map) {
          updatesList.add(ComplaintProgressUpdate.fromJson(Map<String, dynamic>.from(u)));
        }
      }
    } else {
      // Fallback matching ComplaintDetail.tsx
      if (wip != null) updatesList.add(wip);
      if (resDetails != null) updatesList.add(resDetails);
    }

    // Staff details
    String? staffName;
    String? staffMobile;
    if (json['staff'] != null && json['staff'] is Map) {
      final s = json['staff'] as Map;
      staffName = s['name']?.toString();
      staffMobile = s['mobile']?.toString();
    } else if (json['assigned_staff_name'] != null) {
      staffName = json['assigned_staff_name']?.toString();
    }

    String? addedByStaffName;
    if (json['added_by_staff'] != null && json['added_by_staff'] is Map) {
      addedByStaffName = (json['added_by_staff'] as Map)['name']?.toString();
    }

    return ComplaintModel(
      id: json['id']?.toString() ?? '',
      title: title,
      description: description,
      category: json['category'] ?? json['type'] ?? json['request_type'] ?? 'General',
      status: json['status'] ?? 'Pending',
      ward: json['ward']?.toString() ?? json['location']?.toString(),
      area: json['area']?.toString(),
      location: json['location']?.toString(),
      voterId: json['voter_id']?.toString(),
      citizenName: name,
      citizenNameMarathi: nameMarathi,
      citizenMobile: mobile,
      assignedTo: json['assigned_to']?.toString(),
      assignedStaffName: staffName,
      assignedStaffMobile: staffMobile,
      addedByStaffId: json['added_by_staff_id']?.toString(),
      addedByStaffName: addedByStaffName,
      photos: photosList,
      imageUrl: json['image_url']?.toString(),
      videoUrl: json['video_url']?.toString(),
      audioUrl: json['audio_url']?.toString(),
      attachments: attachmentsList,
      progressUpdates: updatesList,
      workInProgress: wip,
      resolutionDetails: resDetails,
      createdAt: IstDateTime.parseToIst(
        json['created_at'],
        fallback: ServerTimeService.instance.nowIst(),
      ),
      updatedAt: IstDateTime.tryParseToIst(json['updated_at']),
      tenantId: json['tenant_id']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'problem': title,
      'description': description,
      'category': category,
      'status': status,
      'ward': ward,
      'area': area,
      'location': location,
      'voter_id': voterId,
      'photos': photos,
      'image_url': imageUrl,
      'video_url': videoUrl,
      'audio_url': audioUrl,
      'attachments': attachments.map((a) => a.toJson()).toList(),
      'tenant_id': tenantId,
      if (assignedTo != null) 'assigned_to': assignedTo,
      if (addedByStaffId != null) 'added_by_staff_id': addedByStaffId,
    };
  }

  ComplaintModel copyWith({
    String? id,
    String? title,
    String? description,
    String? category,
    String? status,
    String? ward,
    String? area,
    String? location,
    String? voterId,
    String? citizenName,
    String? citizenNameMarathi,
    String? citizenMobile,
    String? assignedTo,
    String? assignedStaffName,
    String? assignedStaffMobile,
    String? addedByStaffId,
    String? addedByStaffName,
    List<String>? photos,
    String? imageUrl,
    String? videoUrl,
    String? audioUrl,
    List<ComplaintAttachment>? attachments,
    List<ComplaintProgressUpdate>? progressUpdates,
    ComplaintProgressUpdate? workInProgress,
    ComplaintProgressUpdate? resolutionDetails,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? tenantId,
    bool clearImageUrl = false,
    bool clearVideoUrl = false,
  }) {
    return ComplaintModel(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      category: category ?? this.category,
      status: status ?? this.status,
      ward: ward ?? this.ward,
      area: area ?? this.area,
      location: location ?? this.location,
      voterId: voterId ?? this.voterId,
      citizenName: citizenName ?? this.citizenName,
      citizenNameMarathi: citizenNameMarathi ?? this.citizenNameMarathi,
      citizenMobile: citizenMobile ?? this.citizenMobile,
      assignedTo: assignedTo ?? this.assignedTo,
      assignedStaffName: assignedStaffName ?? this.assignedStaffName,
      assignedStaffMobile: assignedStaffMobile ?? this.assignedStaffMobile,
      addedByStaffId: addedByStaffId ?? this.addedByStaffId,
      addedByStaffName: addedByStaffName ?? this.addedByStaffName,
      photos: photos ?? this.photos,
      imageUrl: clearImageUrl ? null : (imageUrl ?? this.imageUrl),
      videoUrl: clearVideoUrl ? null : (videoUrl ?? this.videoUrl),
      audioUrl: audioUrl ?? this.audioUrl,
      attachments: attachments ?? this.attachments,
      progressUpdates: progressUpdates ?? this.progressUpdates,
      workInProgress: workInProgress ?? this.workInProgress,
      resolutionDetails: resolutionDetails ?? this.resolutionDetails,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      tenantId: tenantId ?? this.tenantId,
    );
  }
}
