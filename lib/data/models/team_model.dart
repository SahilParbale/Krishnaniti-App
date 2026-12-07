import '../../core/utils/db_payload_utils.dart';

class TeamMemberModel {
  final String id;
  final String name;
  final String? nameMarathi;
  final String mobile;
  final String? email;
  final String role; // e.g. Office Admin, Sanitation Worker, Driver, Supervisor, Karyakarta
  final String? area;
  final String category; // 'Office', 'Party', 'Cooperative'
  final List<String> keywords; // Auto-assign keywords like 'पाणी', 'लाईट', 'गटार'
  final List<String>? permissions;
  final String? tenantId;
  final String? partyWing; // e.g. युवक आघाडी, महिला आघाडी, सोशल मीडिया सेल
  final String? paksh; // e.g. भाजप, राष्ट्रवादी, इ.
  final String? pad; // e.g. प्रभाग अध्यक्ष, सचिव, संघटक
  final String? societyName; // for Cooperative
  final bool canAssignWork;
  final String? avatarUrl;
  final DateTime? joinedDate;

  TeamMemberModel({
    required this.id,
    required this.name,
    this.nameMarathi,
    required this.mobile,
    this.email,
    required this.role,
    this.area,
    required this.category,
    this.keywords = const [],
    this.permissions,
    this.tenantId,
    this.partyWing,
    this.paksh,
    this.pad,
    this.societyName,
    this.canAssignWork = true,
    this.avatarUrl,
    this.joinedDate,
  });

  String get displayName => (nameMarathi != null && nameMarathi!.isNotEmpty) ? nameMarathi! : name;

  /// Returns normalized ASCII digits for the member's 10-digit local mobile number.
  String get localMobileDigits {
    const devanagariDigits = ['०', '१', '२', '३', '४', '५', '६', '७', '८', '९'];
    var ascii = mobile.trim();
    for (var i = 0; i < devanagariDigits.length; i++) {
      ascii = ascii.replaceAll(devanagariDigits[i], '$i');
    }
    final digits = ascii.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length > 10 && digits.startsWith('91')) {
      return digits.substring(digits.length - 10);
    }
    return digits;
  }

  /// Displays the mobile number with a single +91 prefix.
  String get displayMobile {
    final trimmed = mobile.trim();
    if (trimmed.isEmpty) return '';
    final digits = localMobileDigits;
    if (digits.length == 10) return '+91 $digits';
    return trimmed.startsWith('+') ? trimmed : '+91 $trimmed';
  }

  String displayNameFor(String lang) {
    if (lang == 'en') {
      return name.trim().isNotEmpty ? name : (nameMarathi ?? '');
    }
    return (nameMarathi != null && nameMarathi!.trim().isNotEmpty) ? nameMarathi! : name;
  }

  String get categoryLabelMarathi => categoryLabel('mr');

  String categoryLabel(String lang) {
    switch (category.toLowerCase()) {
      case 'office':
        return lang == 'mr'
            ? 'कार्यालयीन टीम'
            : (lang == 'hi' ? 'कार्यालय टीम' : 'Office Team');
      case 'party':
        return lang == 'mr'
            ? 'पक्ष कार्यकर्ते'
            : (lang == 'hi' ? 'पार्टी कार्यकर्ता' : 'Party Cadre');
      case 'cooperative':
        return lang == 'mr'
            ? 'शासकीय व सहकार'
            : (lang == 'hi' ? 'शासकीय और सहकार' : 'Govt & Cooperative');
      default:
        return category;
    }
  }

  String get roleLabelMarathi => roleLabel('mr');

  String roleLabel(String lang) {
    switch (role.toLowerCase()) {
      case 'office admin':
        return lang == 'mr'
            ? 'कार्यालय प्रशासक'
            : (lang == 'hi' ? 'कार्यालय प्रशासक' : 'Office Admin');
      case 'supervisor':
        return lang == 'mr'
            ? 'क्षेत्रीय पर्यवेक्षक'
            : (lang == 'hi' ? 'क्षेत्रीय पर्यवेक्षक' : 'Supervisor');
      case 'staff':
      case 'executive':
        return lang == 'mr'
            ? 'कार्यालयीन सहाय्यक'
            : (lang == 'hi' ? 'कार्यालय सहायक' : 'Office Staff');
      case 'driver':
        return lang == 'mr'
            ? 'अधिकृत चालक'
            : (lang == 'hi' ? 'अधिकृत चालक' : 'Driver');
      case 'peon':
        return lang == 'mr'
            ? 'शिपाई व सेवक'
            : (lang == 'hi' ? 'चपरासी व सहायक' : 'Peon');
      case 'helper':
        return lang == 'mr'
            ? 'मदतनीस'
            : (lang == 'hi' ? 'सहायक' : 'Helper');
      case 'sanitation worker':
        return lang == 'mr'
            ? 'स्वच्छता समन्वयक'
            : (lang == 'hi' ? 'स्वच्छता समन्वयक' : 'Sanitation Worker');
      case 'karyakarta':
        return lang == 'mr'
            ? 'सक्रिय कार्यकर्ता'
            : (lang == 'hi' ? 'सक्रिय कार्यकर्ता' : 'Karyakarta');
      case 'it cell head':
        return lang == 'mr'
            ? 'आयटी व सोशल मीडिया प्रमुख'
            : (lang == 'hi' ? 'आईटी और सोशल मीडिया प्रमुख' : 'IT Cell Head');
      case 'pro':
        return lang == 'mr'
            ? 'जनसंपर्क अधिकारी'
            : (lang == 'hi' ? 'जनसंपर्क अधिकारी' : 'PRO');
      default:
        return role;
    }
  }

  TeamMemberModel copyWith({
    String? id,
    String? name,
    String? nameMarathi,
    String? mobile,
    String? email,
    String? role,
    String? area,
    String? category,
    List<String>? keywords,
    List<String>? permissions,
    String? tenantId,
    String? partyWing,
    String? paksh,
    String? pad,
    String? societyName,
    bool? canAssignWork,
    String? avatarUrl,
    DateTime? joinedDate,
  }) {
    return TeamMemberModel(
      id: id ?? this.id,
      name: name ?? this.name,
      nameMarathi: nameMarathi ?? this.nameMarathi,
      mobile: mobile ?? this.mobile,
      email: email ?? this.email,
      role: role ?? this.role,
      area: area ?? this.area,
      category: category ?? this.category,
      keywords: keywords ?? this.keywords,
      permissions: permissions ?? this.permissions,
      tenantId: tenantId ?? this.tenantId,
      partyWing: partyWing ?? this.partyWing,
      paksh: paksh ?? this.paksh,
      pad: pad ?? this.pad,
      societyName: societyName ?? this.societyName,
      canAssignWork: canAssignWork ?? this.canAssignWork,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      joinedDate: joinedDate ?? this.joinedDate,
    );
  }

  factory TeamMemberModel.fromJson(Map<String, dynamic> json) {
    List<String> parsedKeywords = [];
    if (json['keywords'] is List) {
      parsedKeywords = (json['keywords'] as List).map((e) => e.toString()).toList();
    } else if (json['keywords'] is String && (json['keywords'] as String).isNotEmpty) {
      parsedKeywords = (json['keywords'] as String).split(',').map((e) => e.trim()).toList();
    }

    List<String>? parsedPerms;
    if (json['permissions'] is List) {
      parsedPerms = (json['permissions'] as List).map((e) => e.toString()).toList();
    }

    DateTime? joined;
    if (json['created_at'] != null) {
      joined = DateTime.tryParse(json['created_at'].toString());
    }

    return TeamMemberModel(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      nameMarathi: json['name_marathi']?.toString(),
      mobile: json['mobile']?.toString() ?? '',
      email: json['email']?.toString(),
      role: json['role']?.toString() ?? 'Staff',
      area: json['area']?.toString(),
      category: json['category']?.toString() ?? 'Office',
      keywords: parsedKeywords,
      permissions: parsedPerms,
      tenantId: json['tenant_id']?.toString(),
      partyWing: json['party_wing']?.toString(),
      paksh: json['paksh']?.toString(),
      pad: json['pad']?.toString(),
      societyName: json['society_name']?.toString(),
      canAssignWork: json['can_assign_work'] ?? true,
      avatarUrl: json['avatar_url']?.toString(),
      joinedDate: joined,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': (name.isNotEmpty) ? name : (nameMarathi ?? ''),
      'mobile': mobile,
      'role': role,
      if (area != null && area!.isNotEmpty) 'area': area,
      'category': category,
      'keywords': keywords,
      if (permissions != null) 'permissions': permissions,
      if (tenantId != null && tenantId!.isNotEmpty) 'tenant_id': tenantId,
      if (partyWing != null && partyWing!.isNotEmpty) 'party_wing': partyWing,
      if (paksh != null && paksh!.isNotEmpty) 'paksh': paksh,
      if (pad != null && pad!.isNotEmpty) 'pad': pad,
      if (societyName != null && societyName!.isNotEmpty) 'society_name': societyName,
      'can_assign_work': canAssignWork,
      if (joinedDate != null) 'created_at': joinedDate!.toIso8601String(),
    };
  }
}

class TeamTaskModel {
  final String id;
  final String staffId;
  final String title;
  final String? description;
  final String priority; // 'Low', 'Medium', 'High'
  final String status; // 'Pending', 'In Progress', 'Completed'
  final DateTime? dueDate;
  final String? location;
  final DateTime createdAt;

  TeamTaskModel({
    required this.id,
    required this.staffId,
    required this.title,
    this.description,
    this.priority = 'Medium',
    this.status = 'Pending',
    this.dueDate,
    this.location,
    required this.createdAt,
  });

  String get statusLabelMarathi => statusLabel('mr');

  String statusLabel(String lang) {
    switch (status.toLowerCase()) {
      case 'completed':
      case 'resolved':
        return lang == 'mr'
            ? 'पूर्ण झाले'
            : (lang == 'hi' ? 'पूर्ण हुआ' : 'Completed');
      case 'in progress':
      case 'inprogress':
        return lang == 'mr'
            ? 'प्रगतीपथावर'
            : (lang == 'hi' ? 'प्रगति पर' : 'In Progress');
      case 'pending':
      default:
        return lang == 'mr'
            ? 'प्रलंबित'
            : (lang == 'hi' ? 'लंबित' : 'Pending');
    }
  }

  String get priorityLabelMarathi => priorityLabel('mr');

  String priorityLabel(String lang) {
    switch (priority.toLowerCase()) {
      case 'high':
        return lang == 'mr'
            ? 'तात्काळ'
            : (lang == 'hi' ? 'तत्काल' : 'High');
      case 'medium':
        return lang == 'mr'
            ? 'मध्यम'
            : (lang == 'hi' ? 'मध्यम' : 'Medium');
      case 'low':
      default:
        return lang == 'mr'
            ? 'सामान्य'
            : (lang == 'hi' ? 'सामान्य' : 'Low');
    }
  }

  TeamTaskModel copyWith({
    String? id,
    String? staffId,
    String? title,
    String? description,
    String? priority,
    String? status,
    DateTime? dueDate,
    String? location,
    DateTime? createdAt,
  }) {
    return TeamTaskModel(
      id: id ?? this.id,
      staffId: staffId ?? this.staffId,
      title: title ?? this.title,
      description: description ?? this.description,
      priority: priority ?? this.priority,
      status: status ?? this.status,
      dueDate: dueDate ?? this.dueDate,
      location: location ?? this.location,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory TeamTaskModel.fromJson(Map<String, dynamic> json) {
    return TeamTaskModel(
      id: json['id']?.toString() ?? '',
      staffId: json['staff_id']?.toString() ?? json['assigned_to']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString(),
      priority: json['priority']?.toString() ?? 'Medium',
      status: json['status']?.toString() ?? 'Pending',
      dueDate: json['due_date'] != null ? DateTime.tryParse(json['due_date'].toString()) : null,
      location: json['location']?.toString() ?? json['address']?.toString(),
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now() : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    final validStaffId = DbPayloadUtils.nullableUuid(staffId);
    final normalizedStatus = status == 'InProgress' ? 'In Progress' : status;
    return {
      if (validStaffId != null) 'assigned_staff_id': validStaffId,
      'assigned_to': staffId,
      'title': title,
      'description': description,
      'priority': priority,
      'status': normalizedStatus,
      'due_date': dueDate?.toIso8601String().split('T').first,
      'address': DbPayloadUtils.nullableText(location),
    };
  }
}

