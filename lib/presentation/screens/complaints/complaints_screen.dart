import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/app_config.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/services/ward_setup_service.dart';
import '../../../data/models/complaint_model.dart';
import '../../../data/repositories/complaints_repository.dart';
import '../../../core/localization/app_translations.dart';
import '../../../core/services/translation_service.dart';
import '../../providers/language_provider.dart';
import '../../providers/navigation_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../desktop/common/desktop_responsive.dart';
import 'complaint_form_constants.dart';
import 'new_complaint_bottom_sheet.dart';
import 'complaint_detail_screen.dart';
import '../../navigation/app_drawer.dart';
import '../../widgets/app_modal_sheet.dart';
import '../../widgets/app_pdf_button.dart';
import '../../widgets/app_load_more_footer.dart';
import '../../widgets/app_shimmer_card.dart';
import 'complaint_report_generator.dart';

class ComplaintsScreen extends ConsumerStatefulWidget {
  final VoidCallback? onBackToHome;
  final ValueChanged<int>? onTabChange;

  const ComplaintsScreen({super.key, this.onBackToHome, this.onTabChange});

  @override
  ConsumerState<ComplaintsScreen> createState() => _ComplaintsScreenState();
}

class _ComplaintsScreenState extends ConsumerState<ComplaintsScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  // Primary Tabs matching Nagarsevak-Managment: 'Complaints' | 'Personal Help'
  String _activeTab = 'Complaints';

  // Status Filter: 'All', 'Pending', 'Assigned', 'InProgress', 'Resolved'
  String _selectedStatus = 'All';

  // Hierarchical / Searchable Area Filter matching Web AreaSearchFilter.tsx
  String _areaQuery = '';
  String? _selectedSector;
  String? _selectedSociety;

  // Date Filter matching Web ComplaintList.tsx ('yyyy-MM-dd' or free text)
  String _dateQuery = '';

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _isLoading = false;

  int _displayedLimit = 20;

  // Area Complaints Dataset
  List<ComplaintModel> _areaComplaints = [];

  // Personal Help Requests Dataset
  List<ComplaintModel> _personalRequests = [];

  RealtimeChannel? _realtimeChannel;

  @override
  void initState() {
    super.initState();
    _fetchComplaints();
    _subscribeRealtime();
  }

  void _subscribeRealtime() {
    if (kIsWeb) return;
    try {
      if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    } catch (_) {}
    try {
      final client = SupabaseService.instance.client;
      final tenantId = SupabaseService.instance.activeTenantId ?? AppConfig.defaultTenantId;
      _realtimeChannel = client
          .channel('mobile-complaints-realtime-$tenantId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'complaints',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'tenant_id',
              value: tenantId,
            ),
            callback: (_) => _fetchComplaints(showLoading: false),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'personal_requests',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'tenant_id',
              value: tenantId,
            ),
            callback: (_) => _fetchComplaints(showLoading: false),
          )
          .subscribe();
    } catch (_) {}
  }

  @override
  void dispose() {
    if (_realtimeChannel != null) {
      try {
        SupabaseService.instance.client.removeChannel(_realtimeChannel!);
      } catch (_) {}
    }
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchComplaints({bool showLoading = true}) async {
    if (showLoading) setState(() => _isLoading = true);
    try {
      final repo = ref.read(complaintsRepoProvider);
      final results = await repo.getComplaints(limit: 200);
      final personalResults = await repo.getPersonalRequests(limit: 200);

      if (mounted) {
        setState(() {
          _areaComplaints = results;
          _personalRequests = personalResults;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // Get active dataset matching Web ComplaintList.tsx lines 376-382
  List<ComplaintModel> get _currentList {
    if (_activeTab == 'Complaints') {
      return _areaComplaints.where((c) {
        final t = c.category.trim().toLowerCase();
        return t != 'personal help' && t != 'help' && t != 'selfidentified';
      }).toList();
    }
    final helpFromComplaints = _areaComplaints.where((c) {
      final t = c.category.trim().toLowerCase();
      return t == 'personal help' || t == 'help';
    });
    final merged = <ComplaintModel>[..._personalRequests, ...helpFromComplaints];
    merged.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return merged;
  }

  static String _stripSerialNumber(String value) {
    return value.replaceFirst(RegExp(r'^\d+\s*-\s*'), '').trim();
  }

  bool get _hasActiveFilters =>
      _selectedStatus != 'All' ||
      _areaQuery.isNotEmpty ||
      _selectedSector != null ||
      _selectedSociety != null ||
      _dateQuery.isNotEmpty ||
      _searchQuery.isNotEmpty;

  void _clearAllFilters() {
    _searchController.clear();
    setState(() {
      _selectedStatus = 'All';
      _areaQuery = '';
      _selectedSector = null;
      _selectedSociety = null;
      _dateQuery = '';
      _searchQuery = '';
      _displayedLimit = 20;
    });
  }

  bool _matchesAreaFilter(ComplaintModel c) {
    final areaLower = (c.area ?? '').toLowerCase();
    final locationLower = (c.location ?? '').toLowerCase();

    if (_selectedSociety != null && _selectedSociety!.isNotEmpty) {
      final cleanSoc = _stripSerialNumber(_selectedSociety!).toLowerCase();
      final rawSoc = _selectedSociety!.toLowerCase();
      final socMatch = areaLower.contains(cleanSoc) ||
          areaLower.contains(rawSoc) ||
          locationLower.contains(cleanSoc) ||
          locationLower.contains(rawSoc);
      if (_selectedSector != null && _selectedSector!.isNotEmpty) {
        final secLower = _selectedSector!.toLowerCase();
        final secMatch = locationLower.contains(secLower) || areaLower.contains(secLower);
        return socMatch && secMatch;
      }
      return socMatch;
    }

    if (_selectedSector != null && _selectedSector!.isNotEmpty) {
      final secLower = _selectedSector!.toLowerCase();
      return locationLower.contains(secLower) || areaLower.contains(secLower);
    }

    if (_areaQuery.trim().isNotEmpty) {
      final q = _areaQuery.trim().toLowerCase();
      return areaLower.contains(q) || locationLower.contains(q);
    }

    return true;
  }

  bool _matchesDateFilter(ComplaintModel c, String lang) {
    if (_dateQuery.trim().isEmpty) return true;
    final isoDay = DateFormat('yyyy-MM-dd').format(c.createdAt);
    final q = _dateQuery.trim();
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(q)) {
      return isoDay == q;
    }
    final normQ = AppTranslations.normalizeAsciiDigits(q).toLowerCase();
    final enDisplay = DateFormat('MMM d, yyyy').format(c.createdAt).toLowerCase();
    final locDisplay = AppTranslations.normalizeAsciiDigits(
      AppTranslations.formatDate(c.createdAt, lang, pattern: 'MMM d, yyyy'),
    ).toLowerCase();
    return enDisplay.contains(normQ) || locDisplay.contains(normQ) || isoDay.contains(normQ);
  }

  // Filtered complaints matching Web ComplaintList.tsx lines 328-385
  List<ComplaintModel> get _filteredComplaints {
    final lang = ref.read(appLanguageProvider);
    return _currentList.where((c) {
      // 1. Strict Status Filter (matching Web line 373)
      if (_selectedStatus != 'All') {
        if (c.status.toLowerCase() != _selectedStatus.toLowerCase()) {
          return false;
        }
      }

      // 2. Area / Sector / Society Filter
      if (!_matchesAreaFilter(c)) return false;

      // 3. Date Filter
      if (!_matchesDateFilter(c, lang)) return false;

      // 4. General Search Query
      if (_searchQuery.isNotEmpty) {
        final q = AppTranslations.normalizeAsciiDigits(_searchQuery).toLowerCase();
        final matchesQuery = c.id.toLowerCase().contains(q) ||
            c.title.toLowerCase().contains(q) ||
            c.description.toLowerCase().contains(q) ||
            c.category.toLowerCase().contains(q) ||
            (c.citizenName != null && c.citizenName!.toLowerCase().contains(q)) ||
            (c.citizenMobile != null && AppTranslations.normalizeAsciiDigits(c.citizenMobile!).contains(q)) ||
            (c.area != null && c.area!.toLowerCase().contains(q)) ||
            (c.location != null && c.location!.toLowerCase().contains(q));
        if (!matchesQuery) return false;
      }

      return true;
    }).toList();
  }

  List<ComplaintModel> get _visibleComplaints =>
      _filteredComplaints.take(_displayedLimit).toList();

  // Unique areas for non-Mamit tenants
  List<String> get _uniqueNonEmptyAreas {
    final areas = <String>{};
    for (final c in _currentList) {
      if (c.area != null && c.area!.trim().isNotEmpty) {
        areas.add(c.area!.trim());
      } else if (c.location != null && c.location!.trim().isNotEmpty) {
        areas.add(c.location!.trim());
      }
    }
    final sorted = areas.toList()..sort();
    return sorted;
  }

  // Unique Dates matching Web ComplaintList.tsx line 318
  List<String> get _uniqueDates {
    final dates = <String>{};
    for (final c in _currentList) {
      dates.add(DateFormat('yyyy-MM-dd').format(c.createdAt));
    }
    final sorted = dates.toList()..sort((a, b) => b.compareTo(a));
    return sorted;
  }

  String _activeAreaLabel(String lang) {
    if (_selectedSociety != null && _selectedSociety!.isNotEmpty) {
      return _selectedSociety!;
    }
    if (_selectedSector != null && _selectedSector!.isNotEmpty) {
      return AppTranslations.getAreaName(_selectedSector!, lang);
    }
    if (_areaQuery.trim().isNotEmpty) {
      return _areaQuery.trim();
    }
    return AppTranslations.pick(lang, en: 'All Areas', mr: 'सर्व भाग', hi: 'सभी क्षेत्र');
  }

  String _activeDateLabel(String lang) {
    if (_dateQuery.trim().isEmpty) {
      return AppTranslations.pick(lang, en: 'Filter by Date', mr: 'दिनांक निवडा', hi: 'तिथि चुनें');
    }
    final parsed = DateTime.tryParse(_dateQuery.trim());
    if (parsed != null) {
      return AppTranslations.formatDate(parsed, lang, pattern: 'MMM d, yyyy');
    }
    return AppTranslations.formatDigits(_dateQuery.trim(), lang);
  }

  void _openAreaFilterSheet(String lang) {
    final tenant = ref.read(tenantProvider).tenant;
    final tenantName = tenant?.name ?? '';
    final wardSetup = ref.read(wardSetupProvider);
    final configuredWards = <String>{
      ...wardSetup.wardNumbers,
      ...wardSetup.wardSocieties.keys,
    }.where((w) => w.trim().isNotEmpty).toList();
    final hasCustomSetup = wardSetup.isComplete ||
        configuredWards.isNotEmpty ||
        wardSetup.wardSocieties.isNotEmpty ||
        wardSetup.wardAreas.isNotEmpty;
    final isHierarchical = hasCustomSetup
        ? (wardSetup.wardSocieties.isNotEmpty || configuredWards.isNotEmpty)
        : (tenant == null || tenantName.toLowerCase().contains('mamit'));

    final List<String> sectors = hasCustomSetup
        ? configuredWards
        : kWardsList;
    final Map<String, List<String>> societiesBySector = hasCustomSetup
        ? wardSetup.wardSocieties
        : kSocietiesByWard;
    final nonMamitAreas = <String>{
      ..._uniqueNonEmptyAreas,
      ...wardSetup.wardNumbers,
      ...wardSetup.wardAreas,
    }.toList()..sort();

    final searchCtrl = TextEditingController(
      text: (_selectedSector == null && _selectedSociety == null) ? _areaQuery : '',
    );
    String? tempSector = _selectedSector;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final q = searchCtrl.text.trim().toLowerCase();
          return Material(
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.78),
              child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppModalHeader(
                  icon: Icons.location_on_rounded,
                  title: AppTranslations.pick(
                    lang,
                    en: 'Search Area / Ward',
                    mr: 'भाग / प्रभाग निवडा',
                    hi: 'क्षेत्र / वार्ड चुनें',
                  ),
                  subtitle: AppTranslations.pick(
                    lang,
                    en: isHierarchical ? 'Filter by sector or housing society' : 'Filter requests by area',
                    mr: isHierarchical ? 'प्रभाग किंवा सोसायटीनुसार गाळा' : 'भागानुसार तक्रारी गाळा',
                    hi: isHierarchical ? 'सेक्टर या सोसायटी के अनुसार फ़िल्टर करें' : 'क्षेत्र के अनुसार फ़िल्टर करें',
                  ),
                  onClose: () => Navigator.pop(ctx),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                  child: TextField(
                    controller: searchCtrl,
                    onChanged: (_) => setSheetState(() {}),
                    decoration: appInputDecoration(
                      hint: AppTranslations.pick(
                        lang,
                        en: 'Search Area / Ward...',
                        mr: 'भाग / प्रभाग / सोसायटी शोधा...',
                        hi: 'क्षेत्र / वार्ड / सोसायटी खोजें...',
                      ),
                      prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF64748B)),
                      suffixIcon: searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 16),
                              onPressed: () {
                                searchCtrl.clear();
                                setSheetState(() {});
                              },
                            )
                          : null,
                    ),
                  ),
                ),
                // Clear / All Areas option
                ListTile(
                  dense: true,
                  leading: Icon(
                    Icons.public_rounded,
                    size: 18,
                    color: (_selectedSector == null && _selectedSociety == null && _areaQuery.isEmpty)
                        ? const Color(0xFF0284C7)
                        : const Color(0xFF64748B),
                  ),
                  title: Text(
                    AppTranslations.pick(lang, en: 'All Areas', mr: 'सर्व भाग', hi: 'सभी क्षेत्र'),
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                  trailing: (_selectedSector == null && _selectedSociety == null && _areaQuery.isEmpty)
                      ? const Icon(Icons.check_rounded, size: 18, color: Color(0xFF0284C7))
                      : null,
                  onTap: () {
                    setState(() {
                      _areaQuery = '';
                      _selectedSector = null;
                      _selectedSociety = null;
                      _displayedLimit = 20;
                    });
                    Navigator.pop(ctx);
                  },
                ),
                const Divider(height: 1, color: Color(0xFFE2E8F0)),
                Flexible(
                  child: !isHierarchical
                      ? ListView(
                          shrinkWrap: true,
                          padding: const EdgeInsets.only(bottom: 16),
                          children: [
                            if (q.isNotEmpty)
                              ListTile(
                                dense: true,
                                leading: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF0284C7)),
                                title: Text(
                                  '${AppTranslations.pick(lang, en: 'Search:', mr: 'शोधा:', hi: 'खोजें:')} "${searchCtrl.text.trim()}"',
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0284C7)),
                                ),
                                onTap: () {
                                  setState(() {
                                    _areaQuery = searchCtrl.text.trim();
                                    _selectedSector = null;
                                    _selectedSociety = null;
                                    _displayedLimit = 20;
                                  });
                                  Navigator.pop(ctx);
                                },
                              ),
                            ...nonMamitAreas
                                .where((a) => q.isEmpty || a.toLowerCase().contains(q) || AppTranslations.getAreaName(a, lang).toLowerCase().contains(q))
                                .map((area) => ListTile(
                                      dense: true,
                                      title: Text(
                                        AppTranslations.getAreaName(area, lang),
                                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                                      ),
                                      trailing: _areaQuery == area
                                          ? const Icon(Icons.check_rounded, size: 18, color: Color(0xFF0284C7))
                                          : null,
                                      onTap: () {
                                        setState(() {
                                          _areaQuery = area;
                                          _selectedSector = null;
                                          _selectedSociety = null;
                                          _displayedLimit = 20;
                                        });
                                        Navigator.pop(ctx);
                                      },
                                    )),
                          ],
                        )
                      : tempSector != null
                          // Level 2: Sector Selected -> Show Back to All Sectors + Entire Sector + Societies
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  color: const Color(0xFFF8FAFC),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  child: Row(
                                    children: [
                                      InkWell(
                                        onTap: () => setSheetState(() => tempSector = null),
                                        borderRadius: BorderRadius.circular(8),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(Icons.arrow_back_rounded, size: 16, color: Color(0xFF0284C7)),
                                              const SizedBox(width: 4),
                                              Text(
                                                AppTranslations.pick(lang, en: 'All Sectors', mr: 'सर्व प्रभाग', hi: 'सभी सेक्टर'),
                                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF0284C7)),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          AppTranslations.getAreaName(tempSector!, lang),
                                          textAlign: TextAlign.right,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Divider(height: 1, color: Color(0xFFE2E8F0)),
                                ListTile(
                                  dense: true,
                                  tileColor: _selectedSector == tempSector && _selectedSociety == null
                                      ? const Color(0xFFF0F9FF)
                                      : null,
                                  title: Text(
                                    AppTranslations.pick(
                                      lang,
                                      en: 'All ${tempSector!} (Entire Sector)',
                                      mr: 'संपूर्ण ${AppTranslations.getAreaName(tempSector!, lang)}',
                                      hi: 'संपूर्ण ${AppTranslations.getAreaName(tempSector!, lang)}',
                                    ),
                                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFF0369A1)),
                                  ),
                                  trailing: (_selectedSector == tempSector && _selectedSociety == null)
                                      ? const Icon(Icons.check_rounded, size: 18, color: Color(0xFF0284C7))
                                      : null,
                                  onTap: () {
                                    setState(() {
                                      _selectedSector = tempSector;
                                      _selectedSociety = null;
                                      _areaQuery = tempSector!;
                                      _displayedLimit = 20;
                                    });
                                    Navigator.pop(ctx);
                                  },
                                ),
                                const Divider(height: 1, color: Color(0xFFE2E8F0)),
                                Flexible(
                                  child: ListView(
                                    shrinkWrap: true,
                                    padding: const EdgeInsets.only(bottom: 16),
                                    children: (societiesBySector[tempSector] ?? const <String>[])
                                        .asMap()
                                        .entries
                                        .map((e) => (
                                              indexed: formatIndexedSocietyName(e.key + 1, e.value, lang),
                                              raw: e.value,
                                            ))
                                        .where((s) =>
                                            q.isEmpty ||
                                            s.indexed.toLowerCase().contains(q) ||
                                            s.raw.toLowerCase().contains(q))
                                        .map((s) {
                                      final isSel = _selectedSociety == s.indexed || _selectedSociety == s.raw;
                                      return ListTile(
                                        dense: true,
                                        title: Text(
                                          s.indexed,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                                            color: isSel ? const Color(0xFF0284C7) : const Color(0xFF334155),
                                          ),
                                        ),
                                        trailing: isSel
                                            ? const Icon(Icons.check_rounded, size: 18, color: Color(0xFF0284C7))
                                            : null,
                                        onTap: () {
                                          setState(() {
                                            _selectedSector = tempSector;
                                            _selectedSociety = s.indexed;
                                            _areaQuery = s.indexed;
                                            _displayedLimit = 20;
                                          });
                                          Navigator.pop(ctx);
                                        },
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ],
                            )
                          // Level 1: Show Sectors + Free-Text Apply
                          : ListView(
                              shrinkWrap: true,
                              padding: const EdgeInsets.only(bottom: 16),
                              children: [
                                if (q.isNotEmpty)
                                  ListTile(
                                    dense: true,
                                    leading: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF0284C7)),
                                    title: Text(
                                      '${AppTranslations.pick(lang, en: 'Filter by:', mr: 'नुसार गाळा:', hi: 'फ़िल्टर करें:')} "${searchCtrl.text.trim()}"',
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0284C7)),
                                    ),
                                    onTap: () {
                                      setState(() {
                                        _areaQuery = searchCtrl.text.trim();
                                        _selectedSector = null;
                                        _selectedSociety = null;
                                        _displayedLimit = 20;
                                      });
                                      Navigator.pop(ctx);
                                    },
                                  ),
                                ...sectors
                                    .where((sec) =>
                                        q.isEmpty ||
                                        sec.toLowerCase().contains(q) ||
                                        AppTranslations.getAreaName(sec, lang).toLowerCase().contains(q))
                                    .map((sector) {
                                  final hasSocieties = (societiesBySector[sector]?.isNotEmpty ?? false);
                                  final isSel = _selectedSector == sector && _selectedSociety == null;
                                  return ListTile(
                                    dense: true,
                                    title: Text(
                                      AppTranslations.getAreaName(sector, lang),
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                                        color: isSel ? const Color(0xFF0284C7) : const Color(0xFF0F172A),
                                      ),
                                    ),
                                    trailing: hasSocieties
                                        ? const Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFF94A3B8))
                                        : (isSel ? const Icon(Icons.check_rounded, size: 18, color: Color(0xFF0284C7)) : null),
                                    onTap: () {
                                      if (hasSocieties) {
                                        searchCtrl.clear();
                                        setSheetState(() => tempSector = sector);
                                      } else {
                                        setState(() {
                                          _selectedSector = sector;
                                          _selectedSociety = null;
                                          _areaQuery = sector;
                                          _displayedLimit = 20;
                                        });
                                        Navigator.pop(ctx);
                                      }
                                    },
                                  );
                                }),
                              ],
                            ),
                ),
              ],
            ),
            ),
          );
        },
      ),
    ).whenComplete(searchCtrl.dispose);
  }

  void _openDateFilterSheet(String lang) {
    final dates = _uniqueDates;
    final searchCtrl = TextEditingController(
      text: RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(_dateQuery) ? '' : _dateQuery,
    );

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final q = AppTranslations.normalizeAsciiDigits(searchCtrl.text.trim()).toLowerCase();
          return Material(
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
              child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppModalHeader(
                  icon: Icons.calendar_month_rounded,
                  title: AppTranslations.pick(
                    lang,
                    en: 'Filter by Date',
                    mr: 'दिनांकानुसार गाळा',
                    hi: 'तिथि के अनुसार फ़िल्टर करें',
                  ),
                  subtitle: AppTranslations.pick(
                    lang,
                    en: 'Select a date from recorded requests',
                    mr: 'नोंदवलेल्या तक्रारींची तारीख निवडा',
                    hi: 'दर्ज शिकायतों की तिथि चुनें',
                  ),
                  onClose: () => Navigator.pop(ctx),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                  child: TextField(
                    controller: searchCtrl,
                    onChanged: (_) => setSheetState(() {}),
                    decoration: appInputDecoration(
                      hint: AppTranslations.pick(
                        lang,
                        en: 'Filter by Date (e.g. Dec 10, 2026)...',
                        mr: 'तारीख शोधा...',
                        hi: 'तिथि खोजें...',
                      ),
                      prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF64748B)),
                      suffixIcon: searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 16),
                              onPressed: () {
                                searchCtrl.clear();
                                setSheetState(() {});
                              },
                            )
                          : null,
                    ),
                  ),
                ),
                ListTile(
                  dense: true,
                  leading: Icon(
                    Icons.date_range_rounded,
                    size: 18,
                    color: _dateQuery.isEmpty ? const Color(0xFF0284C7) : const Color(0xFF64748B),
                  ),
                  title: Text(
                    AppTranslations.pick(lang, en: 'All Dates', mr: 'सर्व तारखा', hi: 'सभी तिथियां'),
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                  trailing: _dateQuery.isEmpty
                      ? const Icon(Icons.check_rounded, size: 18, color: Color(0xFF0284C7))
                      : null,
                  onTap: () {
                    setState(() {
                      _dateQuery = '';
                      _displayedLimit = 20;
                    });
                    Navigator.pop(ctx);
                  },
                ),
                const Divider(height: 1, color: Color(0xFFE2E8F0)),
                Flexible(
                  child: dates.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            AppTranslations.pick(
                              lang,
                              en: 'No dates available',
                              mr: 'कोणत्याही तारखा उपलब्ध नाहीत',
                              hi: 'कोई तिथि उपलब्ध नहीं है',
                            ),
                            style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                          ),
                        )
                      : ListView(
                          shrinkWrap: true,
                          padding: const EdgeInsets.only(bottom: 16),
                          children: dates.where((iso) {
                            if (q.isEmpty) return true;
                            final dt = DateTime.tryParse(iso);
                            if (dt == null) return iso.contains(q);
                            final enDisp = DateFormat('MMM d, yyyy').format(dt).toLowerCase();
                            final locDisp = AppTranslations.normalizeAsciiDigits(
                              AppTranslations.formatDate(dt, lang, pattern: 'MMM d, yyyy'),
                            ).toLowerCase();
                            return enDisp.contains(q) || locDisp.contains(q) || iso.contains(q);
                          }).map((iso) {
                            final dt = DateTime.tryParse(iso);
                            final label = dt != null
                                ? AppTranslations.formatDate(dt, lang, pattern: 'MMM d, yyyy')
                                : AppTranslations.formatDigits(iso, lang);
                            final isSel = _dateQuery == iso;
                            return ListTile(
                              dense: true,
                              title: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                                  color: isSel ? const Color(0xFF0284C7) : const Color(0xFF0F172A),
                                ),
                              ),
                              trailing: isSel
                                  ? const Icon(Icons.check_rounded, size: 18, color: Color(0xFF0284C7))
                                  : null,
                              onTap: () {
                                setState(() {
                                  _dateQuery = iso;
                                  _displayedLimit = 20;
                                });
                                Navigator.pop(ctx);
                              },
                            );
                          }).toList(),
                        ),
                ),
              ],
            ),
            ),
          );
        },
      ),
    ).whenComplete(searchCtrl.dispose);
  }

  // Open Full Complaint Details Page matching ComplaintDetail.tsx
  void _openDetailSheet(ComplaintModel complaint) {
    Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ComplaintDetailScreen(complaint: complaint),
      ),
    ).then((res) {
      if (res == true) _fetchComplaints(showLoading: false);
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    ref.listen<int>(complaintsRefreshProvider, (prev, next) {
      if (prev != next && mounted) {
        _fetchComplaints(showLoading: false);
      }
    });
    ref.listen<String>(activeScreenProvider, (prev, next) {
      if (next == 'complaints' && prev != 'complaints' && mounted) {
        _fetchComplaints(showLoading: false);
      }
    });
    final lang = ref.watch(appLanguageProvider);
    final filtered = _filteredComplaints;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0xFF0284C7),
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: const Color(0xFFF8FAFC),
        drawer: NagarsevakAppDrawer(
          currentTabIndex: 1,
          onTabChange: widget.onTabChange,
        ),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0284C7),
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: Builder(
            builder: (ctx) => IconButton(
              icon: const Icon(Icons.menu_rounded, color: Colors.white, size: 24),
              tooltip: AppTranslations.pick(lang, en: 'Open Menu Drawer', mr: 'मेनू उघडा', hi: 'मेनू खोलें'),
              onPressed: () {
                HapticFeedback.lightImpact();
                Scaffold.of(ctx).openDrawer();
              },
            ),
          ),
          titleSpacing: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                AppTranslations.t('complaints.title', lang: lang),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: -0.2,
                ),
              ),
              Text(
                AppTranslations.t('complaints.subtitle', lang: lang),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w400,
                  color: Color(0xFFE0F2FE),
                ),
              ),
            ],
          ),
          actions: const [],
        ),
        body: Column(
          children: [
            // 1. Dual Primary Tabs: 'Area Complaints' & 'Personal Help'
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.all(4),
                child: Row(
                  children: [
                    Expanded(
                      child: _TabButton(
                        label: AppTranslations.pick(
                          lang,
                          en: 'Area Complaints',
                          mr: 'परिसरातील तक्रारी',
                          hi: 'क्षेत्रीय शिकायतें',
                        ),
                        icon: Icons.domain_rounded,
                        isSelected: _activeTab == 'Complaints',
                        onTap: () {
                          setState(() {
                            _activeTab = 'Complaints';
                            _selectedStatus = 'All';
                            _displayedLimit = 20;
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _TabButton(
                        label: AppTranslations.pick(
                          lang,
                          en: 'Personal Help',
                          mr: 'वैयक्तिक मदत',
                          hi: 'व्यक्तिगत सहायता',
                        ),
                        icon: Icons.volunteer_activism_rounded,
                        isSelected: _activeTab == 'Personal Help',
                        onTap: () {
                          setState(() {
                            _activeTab = 'Personal Help';
                            _selectedStatus = 'All';
                            _displayedLimit = 20;
                          });
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 2. Search, Area, Date & PDF Filter Bar (matching Web ComplaintList.tsx)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Column(
                children: [
                  Row(
                    children: [
                      // General Search Box
                      Expanded(
                        child: Container(
                          height: 42,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: TextField(
                            controller: _searchController,
                            onChanged: (val) => setState(() {
                              _searchQuery = val.trim();
                              _displayedLimit = 20;
                            }),
                            style: const TextStyle(fontSize: 13.5, color: Color(0xFF0F172A)),
                            decoration: InputDecoration(
                              hintText: AppTranslations.pick(
                                lang,
                                en: 'Search title, citizen, phone...',
                                mr: 'तक्रार, नागरिक किंवा फोन शोधा...',
                                hi: 'शिकायत, नागरिक या फोन खोजें...',
                              ),
                              hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                              prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF94A3B8), size: 19),
                              suffixIcon: _searchQuery.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.close_rounded, size: 16, color: Color(0xFF64748B)),
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() {
                                          _searchQuery = '';
                                          _displayedLimit = 20;
                                        });
                                      },
                                    )
                                  : null,
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(vertical: 10),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),

                      // Download Complaints PDF Report Button
                      AppPdfButton.icon(
                        tooltip: AppTranslations.getDownloadReport(lang),
                        onPressed: () {
                          ComplaintReportGenerator.generateAndPrintReport(
                            complaints: filtered,
                            statusFilter: _selectedStatus != 'All' ? _selectedStatus : null,
                            areaFilter: _areaQuery.isNotEmpty ? _areaQuery : _selectedSector,
                            title: _activeTab == 'Complaints'
                                ? AppTranslations.pick(
                                    lang,
                                    en: 'Citizen Grievance & Complaints Register',
                                    mr: 'नागरी तक्रारी व अडचणी रजिस्टर',
                                    hi: 'नागरिक शिकायत रजिस्टर',
                                  )
                                : AppTranslations.pick(
                                    lang,
                                    en: 'Personal Assistance Requests Register',
                                    mr: 'वैयक्तिक मदत व विनंत्या रजिस्टर',
                                    hi: 'व्यक्तिगत सहायता अनुरोध रजिस्टर',
                                  ),
                            lang: lang,
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Row 2: Hierarchical Area Search Filter + Date Filter (Web parity)
                  Row(
                    children: [
                      Expanded(
                        child: _CompactFilterButton(
                          icon: Icons.location_on_outlined,
                          label: _activeAreaLabel(lang),
                          isActive: _areaQuery.isNotEmpty || _selectedSector != null || _selectedSociety != null,
                          onTap: () => _openAreaFilterSheet(lang),
                          onClear: (_areaQuery.isNotEmpty || _selectedSector != null || _selectedSociety != null)
                              ? () => setState(() {
                                    _areaQuery = '';
                                    _selectedSector = null;
                                    _selectedSociety = null;
                                    _displayedLimit = 20;
                                  })
                              : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _CompactFilterButton(
                          icon: Icons.calendar_today_outlined,
                          label: _activeDateLabel(lang),
                          isActive: _dateQuery.isNotEmpty,
                          onTap: () => _openDateFilterSheet(lang),
                          onClear: _dateQuery.isNotEmpty
                              ? () => setState(() {
                                    _dateQuery = '';
                                    _displayedLimit = 20;
                                  })
                              : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // 4. Horizontal Status Filter Pills (matching Web ComplaintList.tsx lines 645-647)
            Container(
              width: double.infinity,
              color: Colors.white,
              padding: const EdgeInsets.only(bottom: 12),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    _FilterPill(
                      label: AppTranslations.t('common.all', lang: lang),
                      isSelected: _selectedStatus == 'All',
                      onTap: () => setState(() {
                        _selectedStatus = 'All';
                        _displayedLimit = 20;
                      }),
                    ),
                    const SizedBox(width: 8),
                    _FilterPill(
                      label: AppTranslations.getStatus('pending', lang),
                      color: const Color(0xFFDC2626),
                      isSelected: _selectedStatus == 'Pending',
                      onTap: () => setState(() {
                        _selectedStatus = 'Pending';
                        _displayedLimit = 20;
                      }),
                    ),
                    if (_activeTab == 'Complaints') ...[
                      const SizedBox(width: 8),
                      _FilterPill(
                        label: AppTranslations.getStatus('assigned', lang),
                        color: const Color(0xFF0284C7),
                        isSelected: _selectedStatus == 'Assigned',
                        onTap: () => setState(() {
                          _selectedStatus = 'Assigned';
                          _displayedLimit = 20;
                        }),
                      ),
                      const SizedBox(width: 8),
                      _FilterPill(
                        label: AppTranslations.getStatus('inprogress', lang),
                        color: const Color(0xFFD97706),
                        isSelected: _selectedStatus == 'InProgress',
                        onTap: () => setState(() {
                          _selectedStatus = 'InProgress';
                          _displayedLimit = 20;
                        }),
                      ),
                    ],
                    const SizedBox(width: 8),
                    _FilterPill(
                      label: AppTranslations.getStatus('resolved', lang),
                      color: const Color(0xFF16A34A),
                      isSelected: _selectedStatus == 'Resolved',
                      onTap: () => setState(() {
                        _selectedStatus = 'Resolved';
                        _displayedLimit = 20;
                      }),
                    ),
                  ],
                ),
              ),
            ),

            const Divider(height: 1, thickness: 1, color: Color(0xFFE2E8F0)),

            // 5. Main Complaints List
            Expanded(
              child: _isLoading
                  ? const AppShimmerList(count: 6)
                  : filtered.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 56,
                                height: 56,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: const Icon(Icons.assignment_late_outlined, size: 28, color: Color(0xFF94A3B8)),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'No matching requests found',
                                  mr: 'कोणतीही तक्रार आढळली नाही',
                                  hi: 'कोई शिकायत नहीं मिली',
                                ),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF334155),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'Try clearing filters or register a new request',
                                  mr: 'नवीन तक्रार अथवा विनंती नोंदवा',
                                  hi: 'नई शिकायत या अनुरोध दर्ज करें',
                                ),
                                style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                              ),
                              const SizedBox(height: 14),
                              Wrap(
                                spacing: 10,
                                runSpacing: 8,
                                alignment: WrapAlignment.center,
                                children: [
                                  if (_hasActiveFilters)
                                    OutlinedButton.icon(
                                      onPressed: _clearAllFilters,
                                      icon: const Icon(Icons.filter_alt_off_rounded, size: 17),
                                      label: Text(
                                        AppTranslations.pick(
                                          lang,
                                          en: 'Clear Filters',
                                          mr: 'फिल्टर काढा',
                                          hi: 'फ़िल्टर हटाएं',
                                        ),
                                        style: const TextStyle(fontWeight: FontWeight.w600),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(0xFF0284C7),
                                        side: const BorderSide(color: Color(0xFFBAE6FD)),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                    ),
                                  ElevatedButton.icon(
                                onPressed: () async {
                                  final created = await NewComplaintBottomSheet.show(
                                    context,
                                    initialTab: _activeTab,
                                  );
                                  if (created == true) {
                                    _fetchComplaints(showLoading: false);
                                  }
                                },
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: Text(
                                  _activeTab == 'Complaints'
                                      ? AppTranslations.pick(
                                          lang,
                                          en: 'Add New Complaint',
                                          mr: 'नवीन तक्रार नोंदवा',
                                          hi: 'नई शिकायत दर्ज करें',
                                        )
                                      : AppTranslations.pick(
                                          lang,
                                          en: 'Add Personal Request',
                                          mr: 'नवीन वैयक्तिक विनंती',
                                          hi: 'नया व्यक्तिगत अनुरोध',
                                        ),
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF0284C7),
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                              ],
                            ),
                            ],
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _fetchComplaints,
                          color: const Color(0xFF0284C7),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              if (constraints.maxWidth < 600) {
                                return ListView.builder(
                                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                                  itemCount: _visibleComplaints.length +
                                      (filtered.isNotEmpty ? 1 : 0),
                                  itemBuilder: (context, index) {
                                    if (index == _visibleComplaints.length) {
                                      return AppLoadMoreFooter(
                                        currentCount: _visibleComplaints.length,
                                        totalCount: filtered.length,
                                        pageSize: 20,
                                        onLoadMore: () {
                                          setState(() => _displayedLimit += 20);
                                        },
                                        label: AppTranslations.pick(lang, en: 'complaints', mr: 'तक्रारी', hi: 'शिकायतें'),
                                      );
                                    }
                                    final item = _visibleComplaints[index];
                                    return _ComplaintCard(
                                      complaint: item,
                                      lang: lang,
                                      onTap: () => _openDetailSheet(item),
                                      onQuickStatusTap: () => _openDetailSheet(item),
                                    );
                                  },
                                );
                              }

                              final innerWidth = (constraints.maxWidth - 32).clamp(320.0, double.infinity);
                              final cols = DesktopResponsive.adaptiveGridColumns(
                                innerWidth,
                                targetCardWidth: 290,
                                spacing: 14,
                                minColumns: 2,
                                maxColumns: 6,
                              );
                              final rowCount = (_visibleComplaints.length / cols).ceil();
                              return ListView.builder(
                                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                                itemCount: rowCount + (filtered.isNotEmpty ? 1 : 0),
                                itemBuilder: (context, rowIdx) {
                                  if (rowIdx == rowCount) {
                                    return AppLoadMoreFooter(
                                      currentCount: _visibleComplaints.length,
                                      totalCount: filtered.length,
                                      pageSize: 20,
                                      onLoadMore: () {
                                        setState(() => _displayedLimit += 20);
                                      },
                                      label: AppTranslations.pick(lang, en: 'complaints', mr: 'तक्रारी', hi: 'शिकायतें'),
                                    );
                                  }
                                  return Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      for (int c = 0; c < cols; c++) ...[
                                        if (c > 0) const SizedBox(width: 14),
                                        if (rowIdx * cols + c < _visibleComplaints.length)
                                          Expanded(
                                            child: _ComplaintCard(
                                              complaint: _visibleComplaints[rowIdx * cols + c],
                                              lang: lang,
                                              onTap: () => _openDetailSheet(_visibleComplaints[rowIdx * cols + c]),
                                              onQuickStatusTap: () => _openDetailSheet(_visibleComplaints[rowIdx * cols + c]),
                                            ),
                                          )
                                        else
                                          const Expanded(child: SizedBox()),
                                      ],
                                    ],
                                  );
                                },
                              );
                            },
                          ),
                        ),
            ),
          ],
        ),

        // Floating Action Button
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () async {
            final created = await NewComplaintBottomSheet.show(
              context,
              initialTab: _activeTab,
            );
            if (created == true) {
              _fetchComplaints(showLoading: false);
            }
          },
          backgroundColor: const Color(0xFF0284C7),
          foregroundColor: Colors.white,
          elevation: 4,
          icon: const Icon(Icons.add_rounded, size: 22),
          label: Text(
            _activeTab == 'Complaints'
                ? AppTranslations.pick(lang, en: 'New Complaint', mr: 'नवीन तक्रार', hi: 'नई शिकायत')
                : AppTranslations.pick(lang, en: 'New Personal Request', mr: 'नवीन विनंती', hi: 'नया अनुरोध'),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// SUB-COMPONENTS
// ---------------------------------------------------------------------------

/// Compact Searchable Filter Trigger Button (Area / Date)
class _CompactFilterButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  const _CompactFilterButton({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: isActive ? const Color(0xFFE0F2FE) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isActive ? const Color(0xFF0284C7) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: isActive ? const Color(0xFF0284C7) : const Color(0xFF64748B),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                  color: isActive ? const Color(0xFF0369A1) : const Color(0xFF475569),
                ),
              ),
            ),
            if (onClear != null)
              GestureDetector(
                onTap: onClear,
                child: const Padding(
                  padding: EdgeInsets.only(left: 4),
                  child: Icon(Icons.close_rounded, size: 15, color: Color(0xFF0369A1)),
                ),
              )
            else
              const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: Color(0xFF64748B)),
          ],
        ),
      ),
    );
  }
}

/// Top Navigation Tab Button (Area Complaints vs Personal Help)
class _TabButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _TabButton({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  )
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? const Color(0xFF0284C7) : const Color(0xFF64748B),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  color: isSelected ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Status Filter Pill Chip
class _FilterPill extends StatelessWidget {
  final String label;
  final Color? color;
  final bool isSelected;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    this.color,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final activeColor = color ?? const Color(0xFF0284C7);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6.5),
        decoration: BoxDecoration(
          color: isSelected ? activeColor : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? activeColor : const Color(0xFFCBD5E1),
            width: 1.1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
            color: isSelected ? Colors.white : const Color(0xFF334155),
          ),
        ),
      ),
    );
  }
}

/// Rich Complaint Card matching Nagarsevak-Managment
class _ComplaintCard extends StatelessWidget {
  final ComplaintModel complaint;
  final String lang;
  final VoidCallback onTap;
  final VoidCallback onQuickStatusTap;

  const _ComplaintCard({
    required this.complaint,
    this.lang = 'en',
    required this.onTap,
    required this.onQuickStatusTap,
  });

  @override
  Widget build(BuildContext context) {
    Color cardBorder;
    Color cardBg;
    Color statusColor;

    switch (complaint.status.toLowerCase()) {
      case 'resolved':
      case 'closed':
        cardBorder = const Color(0xFFBBF7D0);
        cardBg = const Color(0xFFF0FDF4);
        statusColor = const Color(0xFF16A34A);
        break;
      case 'inprogress':
        cardBorder = const Color(0xFFFDE68A);
        cardBg = const Color(0xFFFFFBEB);
        statusColor = const Color(0xFFD97706);
        break;
      case 'assigned':
        cardBorder = const Color(0xFFBAE6FD);
        cardBg = const Color(0xFFF0F9FF);
        statusColor = const Color(0xFF0284C7);
        break;
      default:
        cardBorder = const Color(0xFFFECACA);
        cardBg = const Color(0xFFFEF2F2);
        statusColor = const Color(0xFFDC2626);
    }

    final statusLabel = AppTranslations.getStatus(complaint.status, lang);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cardBorder, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Status & Category Badges Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Status Badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: cardBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: statusColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          statusLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: statusColor,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Category Badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      AppTranslations.getComplaintType(complaint.category, lang).toUpperCase(),
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF475569),
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // Title with dynamic on-the-fly translation
              AppTranslatedText(
                complaint.title,
                targetLanguage: lang,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                  height: 1.25,
                ),
              ),

              if (complaint.description.isNotEmpty) ...[
                const SizedBox(height: 5),
                AppTranslatedText(
                  complaint.description,
                  targetLanguage: lang,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF64748B),
                    height: 1.3,
                  ),
                ),
              ],

              const SizedBox(height: 10),

              // Citizen Contact Badge (Name & Phone) with Direct Call & WhatsApp Buttons
              if (complaint.citizenName != null && complaint.citizenName!.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.person_outline_rounded, size: 15, color: Color(0xFF0284C7)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: AppTranslatedText(
                                complaint.citizenName!,
                                isName: true,
                                targetLanguage: lang,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF334155),
                                ),
                              ),
                            ),
                            if (complaint.citizenMobile != null && complaint.citizenMobile!.isNotEmpty) ...[
                              Text(
                                ' • ${AppTranslations.formatDigits(complaint.citizenMobile!, lang)}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF334155),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (complaint.citizenMobile != null && complaint.citizenMobile!.isNotEmpty) ...[
                        InkWell(
                          onTap: () async {
                            final dial = AppTranslations.normalizeAsciiDigits(complaint.citizenMobile!);
                            final uri = Uri.parse('tel:$dial');
                            if (await canLaunchUrl(uri)) await launchUrl(uri);
                          },
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 5),
                            child: Icon(Icons.phone_rounded, size: 16, color: Color(0xFF16A34A)),
                          ),
                        ),
                        InkWell(
                          onTap: () async {
                            final clean = AppTranslations.normalizeAsciiDigits(complaint.citizenMobile!).replaceAll(RegExp(r'\D'), '');
                            final ticketNo = AppTranslations.formatDigits(complaint.id, lang);
                            final translatedTitle = await DynamicTranslationService.translateOrRaw(complaint.title, lang);
                            final msg = AppTranslations.pick(
                              lang,
                              en: 'Namaskar, regarding your request "$translatedTitle" (#$ticketNo), our office has registered the update.',
                              mr: 'नमस्कार, आपल्या "$translatedTitle" (नोंदणी क्र. #$ticketNo) तक्रारीबाबत नगरसेवक कार्यालयातून पुढील कार्यवाही सुरू करण्यात आली आहे.',
                              hi: 'नमस्कार, आपके "$translatedTitle" (पंजीकरण सं. #$ticketNo) अनुरोध के संबंध में नगरसेवक कार्यालय से अद्यतन दर्ज किया गया है।',
                            );
                            final text = Uri.encodeComponent(msg);
                            final uri = Uri.parse('https://wa.me/91$clean?text=$text');
                            if (await canLaunchUrl(uri)) {
                              await launchUrl(uri, mode: LaunchMode.externalApplication);
                            }
                          },
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 5),
                            child: Icon(Icons.chat_rounded, size: 16, color: Color(0xFF059669)),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],

              // Added By Staff Badge (matching Nagarsevak-Managment ComplaintList.tsx line 730)
              if (complaint.addedByStaffName != null && complaint.addedByStaffName!.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.person_pin_rounded, size: 13, color: Color(0xFF475569)),
                      const SizedBox(width: 5),
                      Text(
                        '${AppTranslations.pick(lang, en: 'Added By:', mr: 'नोंदणीकर्ता:', hi: 'दर्जकर्ता:')} ',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF334155),
                        ),
                      ),
                      Flexible(
                        child: AppTranslatedText(
                          complaint.addedByStaffName!,
                          isName: true,
                          targetLanguage: lang,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],

              // Staff Assigned Badge
              if (complaint.assignedStaffName != null && complaint.assignedStaffName!.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0F9FF),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFBAE6FD)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.badge_outlined, size: 13, color: Color(0xFF0284C7)),
                      const SizedBox(width: 5),
                      Text(
                        '${AppTranslations.pick(lang, en: 'Assigned:', mr: 'नियुक्त:', hi: 'नियुक्त:')} ',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0284C7),
                        ),
                      ),
                      Flexible(
                        child: AppTranslatedText(
                          complaint.assignedStaffName!,
                          isName: true,
                          targetLanguage: lang,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF0284C7),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],

              const Divider(height: 1, thickness: 1, color: Color(0xFFF1F5F9)),
              const SizedBox(height: 8),

              // Bottom Info Bar: Date, Location & Update Button
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const Icon(Icons.calendar_today_rounded, size: 12, color: Color(0xFF94A3B8)),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            AppTranslations.formatDateTime(complaint.createdAt, lang, datePattern: 'MMM d'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                          ),
                        ),
                        if (complaint.area != null && complaint.area!.trim().isNotEmpty) ...[
                          const SizedBox(width: 8),
                          const Icon(Icons.location_on_outlined, size: 13, color: Color(0xFF94A3B8)),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Builder(
                              builder: (_) {
                                final rawArea = complaint.area!.trim();
                                final mappedArea = AppTranslations.getAreaName(rawArea, lang);
                                final formattedRaw = AppTranslations.formatDigits(rawArea, lang);
                                if (mappedArea != formattedRaw) {
                                  return Text(
                                    mappedArea,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                  );
                                }
                                return AppTranslatedText(
                                  rawArea,
                                  targetLanguage: lang,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                );
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Quick Action arrow
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          AppTranslations.pick(lang, en: 'Details', mr: 'तपशील', hi: 'विवरण'),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF0284C7),
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(Icons.chevron_right_rounded, size: 14, color: Color(0xFF0284C7)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}


