import 'package:flutter/material.dart';
import 'complaint_model.dart';
import 'letter_model.dart';
import 'visitor_model.dart';

class VoterWorkItem {
  final String id;
  /// 'complaint' | 'personal_request' | 'ward_problem' | 'letter' | 'scheme' | 'voter_form' | 'visitor'
  final String sourceType;
  final String title;
  final String description;
  final String status;
  final String? location;
  final DateTime createdAt;
  final ComplaintModel? complaint;
  final LetterModel? letter;
  final VisitorModel? visitor;

  const VoterWorkItem({
    required this.id,
    required this.sourceType,
    required this.title,
    required this.description,
    required this.status,
    this.location,
    required this.createdAt,
    this.complaint,
    this.letter,
    this.visitor,
  });

  bool get isSolved {
    final s = status.toLowerCase().trim();
    return s == 'resolved' ||
        s == 'closed' ||
        s == 'approved' ||
        s == 'completed' ||
        s == 'visited' ||
        s == 'checkedin';
  }

  String sourceLabel(String lang) {
    switch (sourceType) {
      case 'letter':
        return lang == 'mr' ? 'पत्र' : (lang == 'hi' ? 'पत्र' : 'Letter');
      case 'personal_request':
        return lang == 'mr'
            ? 'वैयक्तिक मदत'
            : (lang == 'hi' ? 'व्यक्तिगत सहायता' : 'Personal Help');
      case 'ward_problem':
        return lang == 'mr'
            ? 'प्रभाग समस्या'
            : (lang == 'hi' ? 'वार्ड समस्या' : 'Ward Problem');
      case 'scheme':
        return lang == 'mr'
            ? 'शासकीय योजना'
            : (lang == 'hi' ? 'सरकारी योजना' : 'Govt Scheme');
      case 'voter_form':
        return lang == 'mr'
            ? 'मतदार अर्ज'
            : (lang == 'hi' ? 'मतदाता फॉर्म' : 'Voter Form');
      case 'visitor':
        return lang == 'mr'
            ? 'कार्यालय भेट'
            : (lang == 'hi' ? 'आगंतुक लॉग' : 'Visitor Log');
      default:
        return lang == 'mr'
            ? 'तक्रार'
            : (lang == 'hi' ? 'शिकायत' : 'Complaint');
    }
  }

  Color get typeColor {
    switch (sourceType) {
      case 'letter':
        return const Color(0xFF7E22CE);
      case 'personal_request':
        return const Color(0xFF0F766E);
      case 'ward_problem':
        return const Color(0xFFC2410C);
      case 'scheme':
        return const Color(0xFF15803D);
      case 'voter_form':
        return const Color(0xFF4338CA);
      case 'visitor':
        return const Color(0xFF0E7490);
      default:
        return const Color(0xFF0369A1);
    }
  }

  Color get typeBgColor {
    switch (sourceType) {
      case 'letter':
        return const Color(0xFFF3E8FF);
      case 'personal_request':
        return const Color(0xFFCCFBF1);
      case 'ward_problem':
        return const Color(0xFFFFEDD5);
      case 'scheme':
        return const Color(0xFFDCFCE7);
      case 'voter_form':
        return const Color(0xFFE0E7FF);
      case 'visitor':
        return const Color(0xFFCFFAFE);
      default:
        return const Color(0xFFE0F2FE);
    }
  }

  Color get statusColor {
    final sLower = status.toLowerCase().trim();
    if (isSolved) return const Color(0xFF16A34A);
    if (sLower == 'pending' || sLower == 'submitted') {
      return const Color(0xFFD97706);
    }
    if (sLower == 'rejected') return const Color(0xFFDC2626);
    return const Color(0xFF0284C7);
  }

  Color get statusBgColor {
    final sLower = status.toLowerCase().trim();
    if (isSolved) return const Color(0xFFDCFCE7);
    if (sLower == 'pending' || sLower == 'submitted') {
      return const Color(0xFFFEF3C7);
    }
    if (sLower == 'rejected') return const Color(0xFFFEE2E2);
    return const Color(0xFFE0F2FE);
  }
}

class VoterModel {
  final String id;
  final String nameMarathi;
  final String nameEnglish;
  final String epicNo;
  final String booth;
  final int? serialNo;
  final String address;
  final String? houseNo;
  final int age;
  final String gender; // 'M', 'F', 'O'
  final String? mobile;
  final String? caste;
  final String? favour; // 'Favourable', 'Against', 'Neutral', 'Swing'
  final bool isFriendRelative;
  final String? tenantId;
  final String? pollingStation;
  final String? relationType; // 'Self', 'Spouse', 'Son', 'Daughter', 'Father', 'Mother'

  VoterModel({
    required this.id,
    required this.nameMarathi,
    required this.nameEnglish,
    required this.epicNo,
    required this.booth,
    this.serialNo,
    required this.address,
    this.houseNo,
    required this.age,
    required this.gender,
    this.mobile,
    this.caste,
    this.favour,
    this.isFriendRelative = false,
    this.tenantId,
    this.pollingStation,
    this.relationType,
  });

  String get displayName => nameMarathi.isNotEmpty ? nameMarathi : nameEnglish;

  String displayNameFor(String lang) {
    if (lang == 'en' && nameEnglish.trim().isNotEmpty) {
      return nameEnglish;
    }
    return nameMarathi.trim().isNotEmpty ? nameMarathi : nameEnglish;
  }

  String get genderLabelMarathi {
    switch (gender.toUpperCase()) {
      case 'F':
        return 'महिला';
      case 'M':
        return 'पुरुष';
      default:
        return 'इतर';
    }
  }

  String genderLabel(String lang) {
    final g = gender.toUpperCase();
    if (g == 'F') {
      return lang == 'mr' ? 'महिला' : (lang == 'hi' ? 'महिला' : 'Female');
    }
    if (g == 'M') {
      return lang == 'mr' ? 'पुरुष' : (lang == 'hi' ? 'पुरुष' : 'Male');
    }
    return lang == 'mr' ? 'इतर' : (lang == 'hi' ? 'अन्य' : 'Other');
  }

  String get favourLabelMarathi {
    switch (favour?.toLowerCase()) {
      case 'favourable':
        return 'अनुकूल';
      case 'against':
        return 'प्रतिकूल';
      case 'neutral':
        return 'तटस्थ';
      case 'swing':
      case 'doubtful':
        return 'अनिश्चित';
      default:
        return 'नोंद नाही';
    }
  }

  String favourLabel(String lang) {
    switch (favour?.toLowerCase()) {
      case 'favourable':
        return lang == 'mr' ? 'अनुकूल' : (lang == 'hi' ? 'अनुकूल' : 'Favourable');
      case 'against':
        return lang == 'mr' ? 'प्रतिकूल' : (lang == 'hi' ? 'प्रतिकूल' : 'Against');
      case 'neutral':
        return lang == 'mr' ? 'तटस्थ' : (lang == 'hi' ? 'तटस्थ' : 'Neutral');
      case 'swing':
      case 'doubtful':
        return lang == 'mr' ? 'अनिश्चित' : (lang == 'hi' ? 'अनिश्चित' : 'Undecided');
      default:
        return lang == 'mr' ? 'नोंद नाही' : (lang == 'hi' ? 'दर्ज नहीं' : 'Not Tagged');
    }
  }

  String get displayPollingStation => displayPollingStationFor('mr');

  String displayPollingStationFor(String lang) {
    if (pollingStation != null && pollingStation!.isNotEmpty) {
      return pollingStation!;
    }
    // Standard booth-to-station mapping in Prabhag 12 (Kasba Peth - 214)
    if (booth.contains('28') || booth.contains('२८')) {
      return lang == 'en'
          ? 'New English School, Shaniwar Peth, Pune - 411030'
          : (lang == 'hi'
              ? 'न्यू इंग्लिश स्कूल, शनिवार पेठ, पुणे - ४११०३०'
              : 'न्यू इंग्लिश स्कूल, शनिवार पेठ, पुणे - ४११०३०');
    } else if (booth.contains('29') || booth.contains('२९')) {
      return lang == 'en'
          ? 'Pune Municipal School No. 15 (Boys), Kasba Peth, Pune'
          : (lang == 'hi'
              ? 'पुणे मनपा स्कूल क्र. १५ (लड़के), कसबा पेठ, पुणे'
              : 'पुणे मनपा शाळा क्र. १५ (मुलांची), कसबा पेठ, पुणे');
    } else if (booth.contains('30') || booth.contains('३०')) {
      return lang == 'en'
          ? 'Ahilyadevi High School, Shaniwar Peth, Pune - 411030'
          : (lang == 'hi'
              ? 'अहिल्यादेवी हाई स्कूल, शनिवार पेठ, पुणे - ४११०३०'
              : 'अहिल्यादेवी हायस्कूल, शनिवार पेठ, पुणे - ४११०३०');
    } else if (booth.contains('31') || booth.contains('३१')) {
      return lang == 'en'
          ? 'K.P.B. Hindu High School, Raviwar Peth, Pune'
          : (lang == 'hi'
              ? 'के.पी.बी. हिंदू हाई स्कूल, रविवार पेठ, पुणे'
              : 'के.पी.बी. हिंदू हायस्कूल, रविवार पेठ, पुणे');
    }
    return lang == 'en'
        ? 'Polling Station No. $booth, Ward 12, Pune'
        : (lang == 'hi'
            ? 'मतदान केंद्र क्र. $booth, वार्ड १२, पुणे'
            : 'मतदान केंद्र क्र. $booth, प्रभाग १२, पुणे');
  }

  VoterModel copyWith({
    String? id,
    String? nameMarathi,
    String? nameEnglish,
    String? epicNo,
    String? booth,
    int? serialNo,
    String? address,
    String? houseNo,
    int? age,
    String? gender,
    String? mobile,
    String? caste,
    String? favour,
    bool? isFriendRelative,
    String? tenantId,
    String? pollingStation,
    String? relationType,
  }) {
    return VoterModel(
      id: id ?? this.id,
      nameMarathi: nameMarathi ?? this.nameMarathi,
      nameEnglish: nameEnglish ?? this.nameEnglish,
      epicNo: epicNo ?? this.epicNo,
      booth: booth ?? this.booth,
      serialNo: serialNo ?? this.serialNo,
      address: address ?? this.address,
      houseNo: houseNo ?? this.houseNo,
      age: age ?? this.age,
      gender: gender ?? this.gender,
      mobile: mobile ?? this.mobile,
      caste: caste ?? this.caste,
      favour: favour ?? this.favour,
      isFriendRelative: isFriendRelative ?? this.isFriendRelative,
      tenantId: tenantId ?? this.tenantId,
      pollingStation: pollingStation ?? this.pollingStation,
      relationType: relationType ?? this.relationType,
    );
  }

  factory VoterModel.fromJson(Map<String, dynamic> json) {
    return VoterModel(
      id: json['id']?.toString() ?? '',
      nameMarathi: json['name_marathi'] ?? json['name'] ?? '',
      nameEnglish: json['name_english'] ?? json['name'] ?? '',
      epicNo: json['epic_no'] ?? json['epicNo'] ?? '',
      booth: json['booth']?.toString() ?? json['part_no']?.toString() ?? '',
      serialNo: json['serial_no'] is int
          ? json['serial_no']
          : int.tryParse(json['serial_no']?.toString() ?? ''),
      address: json['address_marathi'] ?? json['address'] ?? json['address_english'] ?? '',
      houseNo: json['house_no']?.toString() ?? json['houseNo']?.toString(),
      age: json['age'] is int ? json['age'] : int.tryParse(json['age']?.toString() ?? '') ?? 0,
      gender: json['gender']?.toString() ?? 'M',
      mobile: json['mobile']?.toString(),
      caste: json['caste']?.toString(),
      favour: json['favour']?.toString(),
      isFriendRelative: json['is_friend_relative'] == true,
      tenantId: json['tenant_id']?.toString(),
      pollingStation: json['polling_station']?.toString() ?? json['booth_address']?.toString(),
      relationType: json['relation_type']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name_marathi': nameMarathi,
      'name_english': nameEnglish,
      'epic_no': epicNo,
      'booth': booth,
      'serial_no': serialNo,
      'address_marathi': address,
      'house_no': houseNo,
      'age': age,
      'gender': gender,
      'mobile': mobile,
      'caste': caste,
      'favour': favour,
      'is_friend_relative': isFriendRelative,
      'tenant_id': tenantId,
      'polling_station': pollingStation,
      'relation_type': relationType,
    };
  }
}
