import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/models/tenant_model.dart';
import '../../presentation/providers/tenant_provider.dart';
import 'supabase_service.dart';
import '../utils/server_time_service.dart';

final wardSetupProvider = NotifierProvider<WardSetupNotifier, WardSetupConfig>(
  WardSetupNotifier.new,
);

class WardSetupNotifier extends Notifier<WardSetupConfig> {
  String? _loadedTenantId;

  @override
  WardSetupConfig build() {
    // Only rebuild when tenantId OR the ward_setup portion of TenantModel changes
    // (ignoring unrelated profile edits such as images or office details).
    final key = ref.watch(
      tenantProvider.select(
        (s) => (
          s.tenant?.id,
          WardSetupConfig.fromTenantModel(s.tenant),
        ),
      ),
    );
    final tenantId =
        key.$1 ?? SupabaseService.instance.activeTenantId ?? 'default';
    final immediate = key.$2;

    if (_loadedTenantId != tenantId) {
      _loadedTenantId = tenantId;
      final tenant = ref.read(tenantProvider).tenant;
      Future.microtask(() => _loadForTenant(tenantId, tenant: tenant));
    }
    return immediate;
  }

  Future<void> _loadForTenant(String tenantId, {TenantModel? tenant}) async {
    final loaded = await WardSetupService.load(tenantId, tenant: tenant);
    // Guard against stale async completion after a tenant switch.
    final currentTenantId =
        ref.read(tenantProvider).tenant?.id ??
        SupabaseService.instance.activeTenantId ??
        'default';
    if (currentTenantId == tenantId && loaded != state) {
      state = loaded;
    }
  }

  Future<void> updateConfig(WardSetupConfig next, {String? tenantId}) async {
    final marked = next.isComplete ? next : next.copyWith(isComplete: true);
    state = marked;
    final effectiveTenantId =
        tenantId ??
        ref.read(tenantProvider).tenant?.id ??
        SupabaseService.instance.activeTenantId ??
        'default';
    final mergedConfig = await WardSetupService.save(effectiveTenantId, marked);
    if (mergedConfig != null) {
      ref.read(tenantProvider.notifier).applyLocalProfileUpdate(
            config: mergedConfig,
          );
    }
  }
}

/// Stores per-tenant Complete Profile & module setup under `tenants.config['ward_setup']`.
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
    this.wardNumbers = const [],
    this.wardSocieties = const {},
    this.letterTypes = const ['Residence Certificate', 'Income Certificate', 'School Admission'],
    this.visitPurposes = const ['Meeting', 'Grievance Follow-up', 'Document Verification', 'Scheme Inquiry'],
    this.schemeCategories = const ['Housing', 'Health', 'Education', 'Senior Citizen', 'Women & Child'],
    this.meetingTypes = const ['General Body', 'Standing Committee', 'Ward Committee'],
    this.officeDepartments = const ['Municipal', 'Water', 'Electricity', 'Revenue', 'Police'],
    this.eventTypes = const ['Public Meeting', 'Inauguration', 'Rally', 'Health Camp', 'Door-to-Door', 'Cultural'],
    this.galleryCategories = const ['Event', 'Work', 'Award', 'Campaign'],
    this.ngoTypes = const ['NGO', 'Mandals', 'Trust', 'Youth Club'],
    this.voterFormTypes = const ['Form 6', 'Form 7', 'Form 8'],
    this.wardAreas = const [],
  });

  /// Builds initial config directly from [TenantModel.config] (`ward_setup` +
  /// profile `ward_number` / `ward_name` when `ward_setup` hasn't been customized yet).
  factory WardSetupConfig.fromTenantModel(TenantModel? tenant) {
    if (tenant == null) return const WardSetupConfig();
    final rawSetup = tenant.config['ward_setup'];
    final setupMap = rawSetup is Map ? Map<String, dynamic>.from(rawSetup) : null;
    final base = setupMap != null
        ? WardSetupConfig.fromJson(setupMap)
        : const WardSetupConfig();

    final hasExplicitWards = setupMap != null && setupMap.containsKey('wardNumbers');
    final seededWards = List<String>.from(base.wardNumbers);
    if (!hasExplicitWards && seededWards.isEmpty) {
      if (tenant.wardNumber.isNotEmpty) {
        final formatted = 'Ward ${tenant.wardNumber}';
        if (!seededWards.contains(formatted)) seededWards.add(formatted);
      } else if (tenant.wardName.isNotEmpty) {
        seededWards.add(tenant.wardName);
      }
    }

    final hasExplicitAreas = setupMap != null && setupMap.containsKey('wardAreas');
    final seededAreas = List<String>.from(base.wardAreas);
    if (!hasExplicitAreas && seededAreas.isEmpty && tenant.wardName.isNotEmpty) {
      seededAreas.add(tenant.wardName);
    }

    return base.copyWith(
      wardNumbers: seededWards,
      wardAreas: seededAreas,
    );
  }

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

  static bool _mapOfListsEquals(
    Map<String, List<String>> a,
    Map<String, List<String>> b,
  ) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      final other = b[entry.key];
      if (other == null || !listEquals(entry.value, other)) return false;
    }
    return true;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is WardSetupConfig &&
        other.isComplete == isComplete &&
        listEquals(other.complaintTypes, complaintTypes) &&
        listEquals(other.wardNumbers, wardNumbers) &&
        _mapOfListsEquals(other.wardSocieties, wardSocieties) &&
        listEquals(other.letterTypes, letterTypes) &&
        listEquals(other.visitPurposes, visitPurposes) &&
        listEquals(other.schemeCategories, schemeCategories) &&
        listEquals(other.meetingTypes, meetingTypes) &&
        listEquals(other.officeDepartments, officeDepartments) &&
        listEquals(other.eventTypes, eventTypes) &&
        listEquals(other.galleryCategories, galleryCategories) &&
        listEquals(other.ngoTypes, ngoTypes) &&
        listEquals(other.voterFormTypes, voterFormTypes) &&
        listEquals(other.wardAreas, wardAreas);
  }

  @override
  int get hashCode => Object.hash(
        isComplete,
        Object.hashAll(complaintTypes),
        Object.hashAll(wardNumbers),
        wardSocieties.length,
        Object.hashAll(letterTypes),
        Object.hashAll(visitPurposes),
        Object.hashAll(schemeCategories),
        Object.hashAll(meetingTypes),
        Object.hashAll(officeDepartments),
        Object.hashAll(eventTypes),
        Object.hashAll(galleryCategories),
        Object.hashAll(ngoTypes),
        Object.hashAll(voterFormTypes),
        Object.hashAll(wardAreas),
      );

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
        (json[key] as List?)?.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList() ??
        fallback;

    bool isExactPreset(List<String> list, List<String> preset) {
      if (list.length != preset.length) return false;
      for (int i = 0; i < preset.length; i++) {
        if (list[i] != preset[i]) return false;
      }
      return true;
    }

    final rawWards = strList('wardNumbers', const []);
    final rawAreas = strList('wardAreas', const []);
    const legacyWards = ['Ward 1', 'Ward 2', 'Ward 3'];
    const legacyAreas = ['Dhankawadi', 'Katraj', 'Bibwewadi', 'Sahakar Nagar'];

    return WardSetupConfig(
      isComplete: json['isComplete'] == true,
      complaintTypes: strList('complaintTypes', const ['Water Supply', 'Electrical', 'Sanitation', 'Roads & Works', 'Drainage']),
      wardNumbers: isExactPreset(rawWards, legacyWards) ? const [] : rawWards,
      wardSocieties: socMap,
      letterTypes: strList('letterTypes', const ['Residence Certificate', 'Income Certificate', 'School Admission']),
      visitPurposes: strList('visitPurposes', const ['Meeting', 'Grievance Follow-up', 'Document Verification', 'Scheme Inquiry']),
      schemeCategories: strList('schemeCategories', const ['Housing', 'Health', 'Education', 'Senior Citizen', 'Women & Child']),
      meetingTypes: strList('meetingTypes', const ['General Body', 'Standing Committee', 'Ward Committee']),
      officeDepartments: strList('officeDepartments', const ['Municipal', 'Water', 'Electricity', 'Revenue', 'Police']),
      eventTypes: strList('eventTypes', const ['Public Meeting', 'Inauguration', 'Rally', 'Health Camp', 'Door-to-Door', 'Cultural']),
      galleryCategories: strList('galleryCategories', const ['Event', 'Work', 'Award', 'Campaign']),
      ngoTypes: strList('ngoTypes', const ['NGO', 'Mandals', 'Trust', 'Youth Club']),
      voterFormTypes: strList('voterFormTypes', const ['Form 6', 'Form 7', 'Form 8']),
      wardAreas: isExactPreset(rawAreas, legacyAreas) ? const [] : rawAreas,
    );
  }
}

class WardSetupService {
  WardSetupService._();
  static const String _prefix = 'ns_ward_setup_v2_';

  static Future<WardSetupConfig> load(
    String tenantId, {
    TenantModel? tenant,
    SupabaseClient? client,
  }) async {
    final profileBaseline = WardSetupConfig.fromTenantModel(tenant);

    // 1. Prefer live remote tenants.config['ward_setup'] when tenantId is real
    if (tenantId.isNotEmpty && tenantId != 'default') {
      try {
        final effectiveClient = client ?? SupabaseService.instance.client;
        final res = await effectiveClient
            .from('tenants')
            .select('config')
            .eq('id', tenantId)
            .maybeSingle();
        final cfg = res?['config'];
        if (cfg is Map && cfg['ward_setup'] is Map) {
          final mergedTenant = (tenant ?? TenantModel(id: tenantId, name: '', subdomain: 'default'))
              .copyWith(config: Map<String, dynamic>.from(cfg));
          final remote = WardSetupConfig.fromTenantModel(mergedTenant);
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('$_prefix$tenantId', jsonEncode(remote.toJson()));
          return remote;
        }
      } catch (_) {}
    }

    // 2. Fall back to tenant-scoped local SharedPreferences cache
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_prefix$tenantId');
      if (raw != null && raw.isNotEmpty) {
        final cached = WardSetupConfig.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
        // Still inherit profile ward/area if cached lists are empty and tenant profile has them
        return cached.copyWith(
          wardNumbers: cached.wardNumbers.isNotEmpty ? cached.wardNumbers : profileBaseline.wardNumbers,
          wardAreas: cached.wardAreas.isNotEmpty ? cached.wardAreas : profileBaseline.wardAreas,
        );
      }
    } catch (_) {}

    return profileBaseline;
  }

  /// Persists [config] locally and in Supabase `tenants.config['ward_setup']`.
  /// Returns the updated `tenants.config` map when persisted remotely, or null offline.
  static Future<Map<String, dynamic>?> save(
    String tenantId,
    WardSetupConfig config, {
    SupabaseClient? client,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_prefix$tenantId', jsonEncode(config.toJson()));
    } catch (_) {}

    if (tenantId.isNotEmpty && tenantId != 'default') {
      try {
        final effectiveClient = client ?? SupabaseService.instance.client;
        final existing = await effectiveClient
            .from('tenants')
            .select('config')
            .eq('id', tenantId)
            .maybeSingle();
        final currentConfig = existing?['config'] is Map
            ? Map<String, dynamic>.from(existing!['config'] as Map)
            : Map<String, dynamic>.from(TenantModel.activeTenantSnapshot?.config ?? const {});
        final serverNow = await ServerTimeService.instance.getServerNowUtcIso();
        currentConfig['ward_setup'] = config.toJson();
        currentConfig['updated_at'] = serverNow;
        await effectiveClient.from('tenants').update({'config': currentConfig}).eq('id', tenantId);
        return currentConfig;
      } catch (_) {
        // Still update active tenant snapshot in memory so UI updates cleanly offline too.
        final currentConfig =
            Map<String, dynamic>.from(TenantModel.activeTenantSnapshot?.config ?? const {});
        currentConfig['ward_setup'] = config.toJson();
        return currentConfig;
      }
    }
    return null;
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

