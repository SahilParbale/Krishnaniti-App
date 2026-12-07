import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'supabase_service.dart';

final wardSetupProvider = NotifierProvider<WardSetupNotifier, WardSetupConfig>(
  WardSetupNotifier.new,
);

class WardSetupNotifier extends Notifier<WardSetupConfig> {
  @override
  WardSetupConfig build() {
    _loadInitial();
    return const WardSetupConfig();
  }

  Future<void> _loadInitial() async {
    final tenantId = SupabaseService.instance.activeTenantId ?? 'default';
    final cfg = await WardSetupService.load(tenantId);
    state = cfg;
  }

  Future<void> updateConfig(WardSetupConfig next) async {
    state = next;
    final tenantId = SupabaseService.instance.activeTenantId ?? 'default';
    await WardSetupService.save(tenantId, next);
  }
}

/// Stores per-tenant Desktop onboarding & module setup (starting with
/// Requests & Complaints: Complaint Types, Ward Numbers, and Ward -> Societies).
class WardSetupConfig {
  final bool isComplete;
  final List<String> complaintTypes;
  final List<String> wardNumbers;
  final Map<String, List<String>> wardSocieties;
  final List<String> letterTypes;
  final List<String> visitPurposes;
  final List<String> schemeCategories;
  final List<String> meetingTypes;
  final List<String> officeDepartments;
  final List<String> eventTypes;
  final List<String> galleryCategories;
  final List<String> ngoTypes;
  final List<String> voterFormTypes;
  final List<String> wardAreas;

  const WardSetupConfig({
    this.isComplete = false,
    this.complaintTypes = const [
      'Water Supply',
      'Electrical',
      'Sanitation',
      'Roads & Works',
      'Drainage',
    ],
    this.wardNumbers = const ['Ward 1', 'Ward 2', 'Ward 3'],
    this.wardSocieties = const {},
    this.letterTypes = const ['Residence Certificate', 'Income Certificate', 'School Admission'],
    this.visitPurposes = const ['Meeting', 'Grievance Follow-up', 'Document Verification', 'Scheme Inquiry'],
    this.schemeCategories = const ['Housing', 'Health', 'Education', 'Senior Citizen', 'Women & Child'],
    this.meetingTypes = const ['General Body', 'Standing Committee', 'Ward Committee'],
    this.officeDepartments = const ['Municipal', 'Water', 'Electricity', 'Revenue', 'Police'],
    this.eventTypes = const ['Social', 'Health', 'Civic', 'Cultural'],
    this.galleryCategories = const ['Events', 'Development', 'Meetings', 'Social'],
    this.ngoTypes = const ['NGO', 'Mandals', 'Trust', 'Youth Club'],
    this.voterFormTypes = const ['Form 6 (New Voter)', 'Form 7 (Deletion)', 'Form 8 (Correction)'],
    this.wardAreas = const ['Dhankawadi', 'Katraj', 'Bibwewadi', 'Sahakar Nagar'],
  });

  WardSetupConfig copyWith({
    bool? isComplete,
    List<String>? complaintTypes,
    List<String>? wardNumbers,
    Map<String, List<String>>? wardSocieties,
    List<String>? letterTypes,
    List<String>? visitPurposes,
    List<String>? schemeCategories,
    List<String>? meetingTypes,
    List<String>? officeDepartments,
    List<String>? eventTypes,
    List<String>? galleryCategories,
    List<String>? ngoTypes,
    List<String>? voterFormTypes,
    List<String>? wardAreas,
  }) {
    return WardSetupConfig(
      isComplete: isComplete ?? this.isComplete,
      complaintTypes: complaintTypes ?? this.complaintTypes,
      wardNumbers: wardNumbers ?? this.wardNumbers,
      wardSocieties: wardSocieties ?? this.wardSocieties,
      letterTypes: letterTypes ?? this.letterTypes,
      visitPurposes: visitPurposes ?? this.visitPurposes,
      schemeCategories: schemeCategories ?? this.schemeCategories,
      meetingTypes: meetingTypes ?? this.meetingTypes,
      officeDepartments: officeDepartments ?? this.officeDepartments,
      eventTypes: eventTypes ?? this.eventTypes,
      galleryCategories: galleryCategories ?? this.galleryCategories,
      ngoTypes: ngoTypes ?? this.ngoTypes,
      voterFormTypes: voterFormTypes ?? this.voterFormTypes,
      wardAreas: wardAreas ?? this.wardAreas,
    );
  }

  Map<String, dynamic> toJson() => {
        'isComplete': isComplete,
        'complaintTypes': complaintTypes,
        'wardNumbers': wardNumbers,
        'wardSocieties': wardSocieties,
        'letterTypes': letterTypes,
        'visitPurposes': visitPurposes,
        'schemeCategories': schemeCategories,
        'meetingTypes': meetingTypes,
        'officeDepartments': officeDepartments,
        'eventTypes': eventTypes,
        'galleryCategories': galleryCategories,
        'ngoTypes': ngoTypes,
        'voterFormTypes': voterFormTypes,
        'wardAreas': wardAreas,
      };

  factory WardSetupConfig.fromJson(Map<String, dynamic> json) {
    final rawSoc = json['wardSocieties'];
    final Map<String, List<String>> socMap = {};
    if (rawSoc is Map) {
      rawSoc.forEach((k, v) {
        if (v is List) {
          socMap[k.toString()] = v.map((e) => e.toString()).toList();
        }
      });
    }
    List<String> strList(String key, List<String> fallback) =>
        (json[key] as List?)?.map((e) => e.toString()).toList() ?? fallback;

    return WardSetupConfig(
      isComplete: json['isComplete'] == true,
      complaintTypes: strList('complaintTypes', const ['Water Supply', 'Electrical', 'Sanitation', 'Roads & Works', 'Drainage']),
      wardNumbers: strList('wardNumbers', const ['Ward 1', 'Ward 2', 'Ward 3']),
      wardSocieties: socMap,
      letterTypes: strList('letterTypes', const ['Residence Certificate', 'Income Certificate', 'School Admission']),
      visitPurposes: strList('visitPurposes', const ['Meeting', 'Grievance Follow-up', 'Document Verification', 'Scheme Inquiry']),
      schemeCategories: strList('schemeCategories', const ['Housing', 'Health', 'Education', 'Senior Citizen', 'Women & Child']),
      meetingTypes: strList('meetingTypes', const ['General Body', 'Standing Committee', 'Ward Committee']),
      officeDepartments: strList('officeDepartments', const ['Municipal', 'Water', 'Electricity', 'Revenue', 'Police']),
      eventTypes: strList('eventTypes', const ['Social', 'Health', 'Civic', 'Cultural']),
      galleryCategories: strList('galleryCategories', const ['Events', 'Development', 'Meetings', 'Social']),
      ngoTypes: strList('ngoTypes', const ['NGO', 'Mandals', 'Trust', 'Youth Club']),
      voterFormTypes: strList('voterFormTypes', const ['Form 6 (New Voter)', 'Form 7 (Deletion)', 'Form 8 (Correction)']),
      wardAreas: strList('wardAreas', const ['Dhankawadi', 'Katraj', 'Bibwewadi', 'Sahakar Nagar']),
    );
  }
}

class WardSetupService {
  WardSetupService._();
  static const String _prefix = 'ns_ward_setup_v2_';

  static Future<WardSetupConfig> load(String tenantId) async {
    WardSetupConfig? localConfig;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_prefix$tenantId');
      if (raw != null && raw.isNotEmpty) {
        localConfig = WardSetupConfig.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
      }
    } catch (_) {}

    if (tenantId.isNotEmpty && tenantId != 'default') {
      try {
        final res = await SupabaseService.instance.client
            .from('tenants')
            .select('settings')
            .eq('id', tenantId)
            .maybeSingle();
        final settings = res?['settings'];
        if (settings is Map && settings['ward_setup'] is Map) {
          final remote = WardSetupConfig.fromJson(
            Map<String, dynamic>.from(settings['ward_setup'] as Map),
          );
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('$_prefix$tenantId', jsonEncode(remote.toJson()));
          return remote;
        }
      } catch (_) {}
    }

    return localConfig ?? const WardSetupConfig();
  }

  static Future<void> save(String tenantId, WardSetupConfig config) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_prefix$tenantId', jsonEncode(config.toJson()));
    } catch (_) {}

    if (tenantId.isNotEmpty && tenantId != 'default') {
      try {
        final client = SupabaseService.instance.client;
        final existing = await client
            .from('tenants')
            .select('settings')
            .eq('id', tenantId)
            .maybeSingle();
        final currentSettings = existing?['settings'] is Map
            ? Map<String, dynamic>.from(existing!['settings'] as Map)
            : <String, dynamic>{};
        currentSettings['ward_setup'] = config.toJson();
        await client.from('tenants').update({'settings': currentSettings}).eq('id', tenantId);
      } catch (_) {}
    }
  }

  /// Parses society names from CSV / plain-text Excel export bytes.
  static List<String> parseSocietyNamesFromBytes(List<int> bytes) {
    final text = utf8.decode(bytes, allowMalformed: true);
    final lines = text.split(RegExp(r'\r?\n'));
    final names = <String>{};
    for (int i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      // Take first column if CSV
      final firstCol = line.split(',').first.replaceAll('"', '').trim();
      if (firstCol.isEmpty) continue;
      // Skip common header row
      if (i == 0 &&
          (firstCol.toLowerCase() == 'society' ||
              firstCol.toLowerCase() == 'society name' ||
              firstCol.toLowerCase() == 'name')) {
        continue;
      }
      names.add(firstCol);
    }
    return names.toList();
  }
}

