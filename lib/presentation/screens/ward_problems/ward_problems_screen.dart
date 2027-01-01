import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/models/complaint_model.dart';
import '../../../data/repositories/complaints_repository.dart';
import '../../navigation/app_drawer.dart';
import '../../../core/localization/app_translations.dart';
import '../../../core/services/realtime_sync_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/services/translation_service.dart';
import '../../providers/language_provider.dart';
import '../../providers/navigation_provider.dart';
import '../../providers/tenant_provider.dart';
import '../complaints/complaint_detail_screen.dart';
import '../complaints/new_complaint_bottom_sheet.dart';
import 'ward_problems_report_generator.dart';
import '../../widgets/app_date_picker.dart';
import '../../widgets/app_dropdown.dart';
import '../../widgets/app_filter_pickers.dart';
import '../../widgets/app_pdf_button.dart';
import '../../widgets/app_load_more_footer.dart';
import '../../widgets/app_shimmer_card.dart';

/// WardWiseProblem Screen matching EXACTLY the web page:
/// Nagarsevak-Managment/src/pages/ward/WardWiseProblem.tsx
class WardProblemsScreen extends ConsumerStatefulWidget {
  const WardProblemsScreen({super.key});

  @override
  ConsumerState<WardProblemsScreen> createState() => _WardProblemsScreenState();
}

class _WardProblemsScreenState extends ConsumerState<WardProblemsScreen>
    with RealtimeSyncMixin, WidgetsBindingObserver {
  @override
  List<String> get realtimeTables => const ['complaints', 'area_problems'];

  @override
  void onRealtimeSync() => _fetchComplaints(showLoading: false);
  // View mode: 'grid' or 'report' matching WardWiseProblem.tsx
  String _viewMode = 'grid';

  // Status Filter: 'All', 'Pending', 'Assigned', 'InProgress', 'Resolved'
  String _filterStatus = 'All';

  // Search & Filter State
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _areaSearchCtrl = TextEditingController();
  final TextEditingController _dateSearchCtrl = TextEditingController();

  bool _loading = true;
  bool _isFetching = false;
  Timer? _activePollTimer;
  ProviderSubscription<TenantState>? _tenantSub;
  ProviderSubscription<String>? _screenSub;
  List<ComplaintModel> _complaints = [];
  int _displayedLimit = 20;

  List<ComplaintModel> get _visibleComplaints =>
      _filteredComplaints.take(_displayedLimit).toList();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _fetchComplaints();

    _tenantSub = ref.listenManual<TenantState>(tenantProvider, (prev, next) {
      final prevId = prev?.tenant?.id;
      final nextId = next.tenant?.id;
      final becameReady = (prev?.featureAccessReady != true) && next.featureAccessReady;
      if (nextId != null && nextId.isNotEmpty && (prevId != nextId || becameReady)) {
        _fetchComplaints(showLoading: _complaints.isEmpty);
      }
    });

    _screenSub = ref.listenManual<String>(activeScreenProvider, (prev, next) {
      if (next == 'ward_problems') {
        _fetchComplaints(showLoading: false);
        _startActivePollTimer();
      } else {
        _activePollTimer?.cancel();
        _activePollTimer = null;
      }
    });

    if (ref.read(activeScreenProvider) == 'ward_problems') {
      _startActivePollTimer();
    }
  }

  void _startActivePollTimer() {
    _activePollTimer?.cancel();
    _activePollTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (mounted && ref.read(activeScreenProvider) == 'ward_problems') {
        _fetchComplaints(showLoading: false);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _fetchComplaints(showLoading: false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _activePollTimer?.cancel();
    _tenantSub?.close();
    _screenSub?.close();
    _searchCtrl.dispose();
    _areaSearchCtrl.dispose();
    _dateSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchComplaints({bool showLoading = true}) async {
    if (_isFetching) return;
    _isFetching = true;
    if (showLoading && mounted) setState(() => _loading = true);
    try {
      final activeTenantId = ref.read(tenantProvider).tenant?.id;
      if (activeTenantId != null && activeTenantId.isNotEmpty) {
        SupabaseService.instance.setActiveTenant(activeTenantId);
      }
      final repo = ref.read(complaintsRepoProvider);
      final list = await repo.getWardProblems();

      if (mounted) {
        setState(() {
          _complaints = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    } finally {
      _isFetching = false;
    }
  }

  // Unique Areas with counts matching WardWiseProblem.tsx lines 222-227
  List<Map<String, dynamic>> get _uniqueAreas {
    final Map<String, int> counts = {};
    for (final c in _complaints) {
      final a = c.area?.trim();
      if (a != null && a.isNotEmpty) {
        counts[a] = (counts[a] ?? 0) + 1;
      }
    }
    final list = counts.entries.map((e) => {'name': e.key, 'count': e.value}).toList();
    list.sort((a, b) => (b['count'] as int).compareTo(a['count'] as int));
    return list;
  }

  // Unique Dates with counts matching WardWiseProblem.tsx lines 230-237
  List<Map<String, dynamic>> get _uniqueDates {
    final Map<String, int> counts = {};
    final Map<String, DateTime> dateMap = {};
    for (final c in _complaints) {
      final dt = c.createdAt;
      final dateStr =
          '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
      counts[dateStr] = (counts[dateStr] ?? 0) + 1;
      dateMap[dateStr] = dt;
    }
    final list = counts.entries.map((e) {
      final dt = dateMap[e.key]!;
      return {
        'value': e.key,
        'date': dt,
        'display': AppTranslations.formatDate(dt, 'en', pattern: 'MMM d, yyyy'),
        'count': e.value,
      };
    }).toList();
    list.sort((a, b) => b['value'].toString().compareTo(a['value'].toString()));
    return list;
  }

  // Filtered complaints matching WardWiseProblem.tsx lines 240-251
  List<ComplaintModel> get _filteredComplaints {
    final search = _searchCtrl.text.trim().toLowerCase();
    final normSearch = AppTranslations.normalizeAsciiDigits(search);
    final areaSearch = _areaSearchCtrl.text.trim().toLowerCase();
    final normAreaSearch = AppTranslations.normalizeAsciiDigits(areaSearch);
    final dateSearch = _dateSearchCtrl.text.trim().toLowerCase();
    final normDateSearch = AppTranslations.normalizeAsciiDigits(dateSearch);

    return _complaints.where((c) {
      final matchesSearch = search.isEmpty ||
          c.title.toLowerCase().contains(search) ||
          c.description.toLowerCase().contains(search) ||
          (c.citizenName?.toLowerCase().contains(search) ?? false) ||
          (c.citizenMobile != null &&
              AppTranslations.normalizeAsciiDigits(c.citizenMobile!)
                  .toLowerCase()
                  .contains(normSearch));

      final areaLower = c.area?.toLowerCase() ?? '';
      final matchesArea = areaSearch.isEmpty ||
          areaLower.contains(areaSearch) ||
          AppTranslations.normalizeAsciiDigits(areaLower).contains(normAreaSearch);

      final dateEn =
          AppTranslations.formatDate(c.createdAt, 'en', pattern: 'MMM d, yyyy')
              .toLowerCase();
      final dateMr = AppTranslations.normalizeAsciiDigits(
        AppTranslations.formatDate(c.createdAt, 'mr', pattern: 'MMM d, yyyy'),
      ).toLowerCase();
      final dateHi = AppTranslations.normalizeAsciiDigits(
        AppTranslations.formatDate(c.createdAt, 'hi', pattern: 'MMM d, yyyy'),
      ).toLowerCase();
      final matchesDate = dateSearch.isEmpty ||
          dateEn.contains(normDateSearch) ||
          dateMr.contains(normDateSearch) ||
          dateHi.contains(normDateSearch);

      final statusMatch = _filterStatus == 'All' ||
          c.status.toLowerCase() == _filterStatus.toLowerCase();

      return statusMatch && matchesSearch && matchesArea && matchesDate;
    }).toList();
  }

  Color _getStatusBg(String status) {
    switch (status.toLowerCase()) {
      case 'resolved':
        return const Color(0xFFE0F2FE);
      case 'closed':
        return const Color(0xFFF1F5F9);
      case 'pending':
        return const Color(0xFFF1F5F9);
      case 'assigned':
        return const Color(0xFFEFF6FF);
      case 'inprogress':
        return const Color(0xFFF1F5F9);
      default:
        return const Color(0xFFF1F5F9);
    }
  }

  Color _getStatusTextColor(String status) {
    switch (status.toLowerCase()) {
      case 'resolved':
        return const Color(0xFF0369A1);
      case 'closed':
        return const Color(0xFF1E293B);
      case 'pending':
        return const Color(0xFF334155);
      case 'assigned':
        return const Color(0xFF1D4ED8);
      case 'inprogress':
        return const Color(0xFF334155);
      default:
        return const Color(0xFF1E293B);
    }
  }

  Color _getStatusBorderColor(String status) {
    switch (status.toLowerCase()) {
      case 'resolved':
        return const Color(0xFFBAE6FD);
      case 'closed':
        return const Color(0xFFE2E8F0);
      case 'pending':
        return const Color(0xFFCBD5E1);
      case 'assigned':
        return const Color(0xFFDBEAFE);
      case 'inprogress':
        return const Color(0xFFCBD5E1);
      default:
        return const Color(0xFFE2E8F0);
    }
  }

  String _getStatusText(String status, String lang) =>
      AppTranslations.getStatus(status, lang);

  Color _getTypeBg(String type) {
    if (type == 'SelfIdentified') return const Color(0xFFF8FAFC);
    return const Color(0xFFF0F9FF);
  }

  Color _getTypeTextColor(String type) {
    if (type == 'SelfIdentified') return const Color(0xFF0369A1);
    return const Color(0xFF0369A1);
  }

  Color _getTypeBorderColor(String type) {
    if (type == 'SelfIdentified') return const Color(0xFFF1F5F9);
    return const Color(0xFFE0F2FE);
  }

  void _openNewWardProblemModal() {
    NewComplaintBottomSheet.show(
      context,
      initialTab: 'Complaints',
      hidePersonalHelp: true,
    ).then((val) {
      if (val == true) {
        _fetchComplaints(showLoading: false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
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
        drawer: const NagarsevakAppDrawer(currentTabIndex: 0),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0284C7),
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: Builder(
            builder: (ctx) => IconButton(
              icon: const Icon(Icons.menu_rounded, color: Colors.white, size: 24),
              tooltip: AppTranslations.pick(
          lang,
          en: 'Open Menu Drawer',
          mr: 'मेनू उघडा',
          hi: 'मेनू खोलें',
        ),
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
                AppTranslations.getNavTitle('ward_problems', lang),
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
                lang == 'mr'
                    ? 'तक्रारी व नागरिकांच्या अडचणी'
                    : (lang == 'hi'
                        ? 'शिकायतें और नागरिक समस्याएं'
                        : 'Grievances & civic issues'),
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
            // Top Segmented Tab Toggle (Cards View / Report Table)
            AppSegmentedTabToggle(
              leftLabel: AppTranslations.pick(
                lang,
                en: 'Cards View',
                mr: 'कार्ड्स दृश्य',
                hi: 'कार्ड्स दृश्य',
              ),
              leftIcon: Icons.grid_view_rounded,
              rightLabel: AppTranslations.pick(
                lang,
                en: 'Report Table',
                mr: 'अहवाल तक्ता',
                hi: 'रिपोर्ट तालिका',
              ),
              rightIcon: Icons.table_chart_outlined,
              isLeftSelected: _viewMode == 'grid',
              onChanged: (isLeft) =>
                  setState(() => _viewMode = isLeft ? 'grid' : 'report'),
            ),

            // Pinned Search & Filter Section matching Letters screen
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Column(
                children: [
                  // Row 1: Search Input + Status Dropdown + PDF Icon Button
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 40,
                          child: TextField(
                            controller: _searchCtrl,
                            onChanged: (_) =>
                                setState(() => _displayedLimit = 20),
                            style: const TextStyle(fontSize: 13),
                            decoration: InputDecoration(
                              hintText: AppTranslations.pick(
                                lang,
                                en: 'Search by title, description or citizen...',
                                mr: 'समस्या किंवा नागरिक शोधा...',
                                hi: 'समस्या या नागरिक खोजें...',
                              ),
                              hintStyle: const TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 12.5,
                              ),
                              prefixIcon: const Icon(
                                Icons.search,
                                size: 18,
                                color: Color(0xFF94A3B8),
                              ),
                              suffixIcon: _searchCtrl.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(
                                        Icons.close,
                                        size: 16,
                                        color: Color(0xFF64748B),
                                      ),
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        setState(() => _displayedLimit = 20);
                                      },
                                    )
                                  : null,
                              filled: true,
                              fillColor: const Color(0xFFF8FAFC),
                              contentPadding: EdgeInsets.zero,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(
                                  color: Color(0xFFCBD5E1),
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(
                                  color: Color(0xFFCBD5E1),
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(
                                  color: Color(0xFF0284C7),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      AppDropdown<String>(
                        value: _filterStatus,
                        height: 40,
                        isExpanded: false,
                        backgroundColor: const Color(0xFFF8FAFC),
                        borderColor: const Color(0xFFCBD5E1),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        title: AppTranslations.pick(
                          lang,
                          en: 'Filter by Status',
                          mr: 'स्थितीनुसार निवडा',
                          hi: 'स्थिति के अनुसार चुनें',
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'All',
                            child: Text(
                              AppTranslations.pick(
                                lang,
                                en: 'All Status',
                                mr: 'सर्व स्थिती',
                                hi: 'सभी स्थिति',
                              ),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'Pending',
                            child: Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Pending',
                                mr: 'प्रलंबित',
                                hi: 'लंबित',
                              ),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'Assigned',
                            child: Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Assigned',
                                mr: 'नेमलेले',
                                hi: 'सौंपा गया',
                              ),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'InProgress',
                            child: Text(
                              AppTranslations.pick(
                                lang,
                                en: 'In Progress',
                                mr: 'सुरू',
                                hi: 'प्रगति पर',
                              ),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'Resolved',
                            child: Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Resolved',
                                mr: 'निकाली',
                                hi: 'समाधान हुआ',
                              ),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _filterStatus = val;
                              _displayedLimit = 20;
                            });
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      AppPdfButton.icon(
                        tooltip: AppTranslations.getDownloadReport(lang),
                        onPressed: () {
                          WardProblemsReportGenerator.generateAndPrintReport(
                            problems: filtered,
                            areaFilter: _areaSearchCtrl.text.isNotEmpty
                                ? _areaSearchCtrl.text
                                : 'All Areas',
                            statusFilter: _filterStatus,
                            lang: lang,
                          );
                        },
                      ),
                    ],
                  ),

                  const SizedBox(height: 8),

                  // Row 2: Area Picker Pill & Date Picker Pill
                  Row(
                    children: [
                      Expanded(
                        child: AppFilterPickerButton(
                          icon: Icons.location_on_outlined,
                          placeholder: AppTranslations.pick(
                            lang,
                            en: 'Search area...',
                            mr: 'परिसर शोधा...',
                            hi: 'क्षेत्र खोजें...',
                          ),
                          value: _areaSearchCtrl.text.isEmpty
                              ? null
                              : _areaSearchCtrl.text,
                          lang: lang,
                          translateDynamic: true,
                          onTap: () => _openAreaPicker(lang),
                          onClear: () => setState(() {
                            _areaSearchCtrl.clear();
                            _displayedLimit = 20;
                          }),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AppFilterPickerButton(
                          icon: Icons.calendar_today_outlined,
                          placeholder: AppTranslations.pick(
                            lang,
                            en: 'Filter by date...',
                            mr: 'तारीख फिल्टर...',
                            hi: 'तारीख फ़िल्टर...',
                          ),
                          value: _dateSearchCtrl.text.isEmpty
                              ? null
                              : _dateSearchCtrl.text,
                          lang: lang,
                          onTap: () => _openDatePicker(lang),
                          onClear: () => setState(() {
                            _dateSearchCtrl.clear();
                            _displayedLimit = 20;
                          }),
                        ),
                      ),
                    ],
                  ),

                  // Active filter chips bar
                  if (_areaSearchCtrl.text.isNotEmpty ||
                      _dateSearchCtrl.text.isNotEmpty ||
                      _filterStatus != 'All' ||
                      _searchCtrl.text.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (_filterStatus != 'All')
                            AppActiveFilterChip(
                              label: _statusLabel(_filterStatus, lang),
                              lang: lang,
                              onDelete: () => setState(() {
                                _filterStatus = 'All';
                                _displayedLimit = 20;
                              }),
                            ),
                          if (_areaSearchCtrl.text.isNotEmpty)
                            AppActiveFilterChip(
                              label: _areaSearchCtrl.text,
                              prefix: '${AppTranslations.pick(lang, en: "Area", mr: "परिसर", hi: "क्षेत्र")}: ',
                              translateDynamic: true,
                              lang: lang,
                              onDelete: () => setState(() {
                                _areaSearchCtrl.clear();
                                _displayedLimit = 20;
                              }),
                            ),
                          if (_dateSearchCtrl.text.isNotEmpty)
                            AppActiveFilterChip(
                              label: _dateSearchCtrl.text,
                              prefix: '${AppTranslations.pick(lang, en: "Date", mr: "तारीख", hi: "तिथि")}: ',
                              lang: lang,
                              onDelete: () => setState(() {
                                _dateSearchCtrl.clear();
                                _displayedLimit = 20;
                              }),
                            ),
                          InkWell(
                            onTap: _clearAllFilters,
                            borderRadius: BorderRadius.circular(12),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 3,
                              ),
                              child: Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'Clear all',
                                  mr: 'सर्व साफ करा',
                                  hi: 'सभी साफ़ करें',
                                ),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF0284C7),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const Divider(height: 1, thickness: 1, color: Color(0xFFE2E8F0)),

            // Main Scrollable Body
            Expanded(
              child: _loading
                  ? const AppShimmerList(count: 6)
                  : filtered.isEmpty
                      ? _buildEmptyState(lang)
                      : RefreshIndicator(
                          onRefresh: _fetchComplaints,
                          color: const Color(0xFF0284C7),
                          child: ListView(
                            padding: const EdgeInsets.only(top: 12),
                            children: [
                              if (_viewMode == 'report')
                                _buildReportTableView(lang, _visibleComplaints)
                              else
                                _buildCardsGridView(_visibleComplaints, lang),
                              AppLoadMoreFooter(
                                currentCount: _visibleComplaints.length,
                                totalCount: filtered.length,
                                pageSize: 20,
                                onLoadMore: () =>
                                    setState(() => _displayedLimit += 20),
                                label: AppTranslations.pick(
                                  lang,
                                  en: 'problems',
                                  mr: 'तक्रारी',
                                  hi: 'शिकायतें',
                                ),
                                isMarathi: lang == 'mr',
                              ),
                              const SizedBox(height: 80),
                            ],
                          ),
                        ),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: const Color(0xFF0284C7),
          foregroundColor: Colors.white,
          elevation: 4,
          onPressed: _openNewWardProblemModal,
          icon: const Icon(Icons.add_rounded, size: 22),
          label: Text(
            AppTranslations.pick(
              lang,
              en: 'New Problem',
              mr: 'नवीन तक्रार नोंदवा',
              hi: 'नई समस्या दर्ज करें',
            ),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }

  String _statusLabel(String status, String lang) {
    switch (status) {
      case 'Pending':
        return AppTranslations.pick(lang, en: 'Pending', mr: 'प्रलंबित', hi: 'लंबित');
      case 'Assigned':
        return AppTranslations.pick(lang, en: 'Assigned', mr: 'नेमलेले', hi: 'सौंपा गया');
      case 'InProgress':
        return AppTranslations.pick(lang, en: 'In Progress', mr: 'सुरू', hi: 'प्रगति पर');
      case 'Resolved':
        return AppTranslations.pick(lang, en: 'Resolved', mr: 'निकाली', hi: 'समाधान हुआ');
      default:
        return AppTranslations.pick(lang, en: 'All', mr: 'सर्व', hi: 'सभी');
    }
  }

  void _clearAllFilters() {
    setState(() {
      _searchCtrl.clear();
      _areaSearchCtrl.clear();
      _dateSearchCtrl.clear();
      _filterStatus = 'All';
      _displayedLimit = 20;
    });
  }

  void _openAreaPicker(String lang) {
    final areas = _uniqueAreas
        .map((a) => MapEntry(a['name'] as String, a['count'] as int))
        .toList();
    AppAreaPickerSheet.show(
      context: context,
      initialArea: _areaSearchCtrl.text,
      areas: areas,
      lang: lang,
      onSelect: (val) {
        setState(() {
          if (val == null || val.isEmpty) {
            _areaSearchCtrl.clear();
          } else {
            _areaSearchCtrl.text = val;
          }
          _displayedLimit = 20;
        });
      },
    );
  }

  void _openDatePicker(String lang) {
    final dates = _uniqueDates
        .map(
          (d) => MapEntry(
            AppTranslations.formatDate(
              d['date'] as DateTime,
              lang,
              pattern: 'MMM d, yyyy',
            ),
            d['count'] as int,
          ),
        )
        .toList();
    AppDateFilterSheet.show(
      context: context,
      initialDate: _dateSearchCtrl.text,
      dates: dates,
      lang: lang,
      onPickCalendar: () => _openCalendarPicker(lang),
      onSelect: (val) {
        setState(() {
          if (val == null || val.isEmpty) {
            _dateSearchCtrl.clear();
          } else {
            _dateSearchCtrl.text = val;
          }
          _displayedLimit = 20;
        });
      },
    );
  }

  Future<void> _openCalendarPicker(String lang) async {
    final picked = await showThemedDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (picked != null && mounted) {
      setState(() {
        _dateSearchCtrl.text = AppTranslations.formatDate(
          picked,
          lang,
          pattern: 'MMM d, yyyy',
        );
        _displayedLimit = 20;
      });
    }
  }

  Widget _buildEmptyState(String lang) {
    final hasFilters = _searchCtrl.text.isNotEmpty ||
        _areaSearchCtrl.text.isNotEmpty ||
        _dateSearchCtrl.text.isNotEmpty ||
        _filterStatus != 'All';

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(
                Icons.inbox_outlined,
                size: 48,
                color: Color(0xFF94A3B8),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              AppTranslations.pick(
                lang,
                en: 'No Ward Problems Found',
                mr: 'कोणतीही समस्या आढळली नाही',
                hi: 'कोई समस्या नहीं मिली',
              ),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              AppTranslations.pick(
                lang,
                en: 'Try adjusting your search or filter criteria, or add a new problem.',
                mr: 'कृपया शोध किंवा फिल्टर बदला, किंवा नवीन तक्रार नोंदवा.',
                hi: 'कृपया खोज या फ़िल्टर बदलें, या नई समस्या दर्ज करें।',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 16),
            if (hasFilters)
              OutlinedButton.icon(
                onPressed: _clearAllFilters,
                icon: const Icon(Icons.filter_alt_off_rounded, size: 16),
                label: Text(
                  AppTranslations.pick(
                    lang,
                    en: 'Clear Filters',
                    mr: 'फिल्टर साफ करा',
                    hi: 'फ़िल्टर साफ़ करें',
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0284C7),
                  side: const BorderSide(color: Color(0xFF0284C7)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // Cards Grid View matching WardWiseProblem.tsx lines 559-634
  Widget _buildCardsGridView(List<ComplaintModel> items, String lang) {
    if (items.isEmpty) {
      return Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0), style: BorderStyle.solid),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.inbox_outlined, size: 48, color: Color(0xFF94A3B8)),
            const SizedBox(height: 12),
            Text(
              AppTranslations.pick(
                lang,
                en: 'No requests found for this filter',
                mr: 'कोणतीही समस्या आढळली नाही',
                hi: 'इस फ़िल्टर के लिए कोई समस्या नहीं मिली',
              ),
              style: const TextStyle(fontSize: 14, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (ctx, idx) {
          final c = items[idx];
          return InkWell(
            onTap: () {
              Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (_) => ComplaintDetailScreen(complaint: c),
                ),
              ).then((res) {
                if (res == true) _fetchComplaints(showLoading: false);
              });
            },
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.02),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top Row: Status badge and Type Badge matching lines 567-580
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: _getStatusBg(c.status),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: _getStatusBorderColor(c.status)),
                        ),
                        child: Text(
                          _getStatusText(c.status, lang),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: _getStatusTextColor(c.status),
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: _getTypeBg(c.category),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: _getTypeBorderColor(c.category)),
                        ),
                        child: c.category == 'SelfIdentified'
                            ? Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'Self Identified',
                                  mr: 'स्व-ओळखलेली',
                                  hi: 'स्व-चिह्नित',
                                ),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: _getTypeTextColor(c.category),
                                ),
                              )
                            : AppTranslatedText(
                                c.category,
                                targetLanguage: lang,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: _getTypeTextColor(c.category),
                                ),
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Staff Assigned Tag matching lines 582-587
                  if (c.assignedStaffName != null && c.status.toLowerCase() == 'assigned') ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFDBEAFE)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.person_outline, size: 14, color: Color(0xFF1D4ED8)),
                          const SizedBox(width: 4),
                          Text(
                            '${AppTranslations.pick(lang, en: 'Assigned', mr: 'नियुक्त', hi: 'सौंपा गया')}: ',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF1D4ED8)),
                          ),
                          Flexible(
                            child: AppTranslatedText(
                              c.assignedStaffName!,
                              targetLanguage: lang,
                              isName: true,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF1D4ED8)),
                            ),
                          ),
                          if (c.assignedStaffMobile != null && c.assignedStaffMobile!.isNotEmpty)
                            Text(
                              AppTranslations.formatDigits(' | ${c.assignedStaffMobile}', lang),
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF1D4ED8)),
                            ),
                        ],
                      ),
                    ),
                  ],

                  // Citizen / Submitter Info matching lines 589-596
                  if (c.citizenName != null && c.citizenName!.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.person_outline, size: 13, color: Color(0xFF475569)),
                          const SizedBox(width: 4),
                          Flexible(
                            child: AppTranslatedText(
                              c.citizenName!,
                              targetLanguage: lang,
                              isName: true,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                          ),
                          if (c.citizenMobile != null && c.citizenMobile!.isNotEmpty) ...[
                            Text(
                              AppTranslations.formatDigits(' | ${c.citizenMobile}', lang),
                              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],

                  // Title matching line 599
                  AppTranslatedText(
                    c.title,
                    targetLanguage: lang,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  if (c.description.isNotEmpty && c.description != c.title) ...[
                    const SizedBox(height: 4),
                    AppTranslatedText(
                      c.description,
                      targetLanguage: lang,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),

                  const Divider(height: 1, thickness: 1, color: Color(0xFFF1F5F9)),
                  const SizedBox(height: 10),

                  // Bottom Row: Date & Location matching lines 606-619
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.calendar_today_outlined, size: 13, color: Color(0xFF64748B)),
                          const SizedBox(width: 4),
                          Text(
                            '${AppTranslations.formatDate(c.createdAt, lang, pattern: 'MMM d')}, ${AppTranslations.formatTime(c.createdAt, lang)}',
                            style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                          ),
                        ],
                      ),
                      if ((c.area != null && c.area!.isNotEmpty) || (c.location != null && c.location!.isNotEmpty)) ...[
                        Flexible(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.location_on_outlined, size: 14, color: Color(0xFF64748B)),
                              const SizedBox(width: 3),
                              Flexible(
                                child: AppTranslatedText(
                                  c.area != null && c.location != null && c.area!.isNotEmpty && c.location!.isNotEmpty
                                      ? '${c.area!}, ${c.location!}'
                                      : ((c.area != null && c.area!.isNotEmpty) ? c.area! : (c.location ?? '')),
                                  targetLanguage: lang,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // Report Table View matching WardWiseProblem.tsx lines 475-557
  Widget _buildReportTableView(String lang, List<ComplaintModel> items) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        children: [
          // Table Header Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${AppTranslations.pick(lang, en: "Report View", mr: "अहवाल तक्ता", hi: "रिपोर्ट तालिका")} (${AppTranslations.formatDigits('${items.length}', lang)})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A)),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFE2E8F0)),

          // Horizontally Scrollable Data Table matching exactly columns from line 493
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
              columnSpacing: 20,
              columns: [
                DataColumn(label: Text(AppTranslations.pick(lang, en: 'Sr No', mr: 'क्र.', hi: 'क्र.'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                DataColumn(label: Text(AppTranslations.pick(lang, en: 'Area', mr: 'परिसर', hi: 'क्षेत्र'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                DataColumn(label: Text(AppTranslations.pick(lang, en: 'Title & Type', mr: 'शीर्षक व प्रकार', hi: 'शीर्षक व प्रकार'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                DataColumn(label: Text(AppTranslations.pick(lang, en: 'Status', mr: 'स्थिती', hi: 'स्थिति'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                DataColumn(label: Text(AppTranslations.pick(lang, en: 'Citizen Info', mr: 'नागरिक माहिती', hi: 'नागरिक जानकारी'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                DataColumn(label: Text(AppTranslations.pick(lang, en: 'Date', mr: 'तारीख', hi: 'तारीख'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
              ],
              rows: items.asMap().entries.map((entry) {
                final idx = entry.key;
                final c = entry.value;
                return DataRow(
                  onSelectChanged: (_) {
                    Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ComplaintDetailScreen(complaint: c),
                      ),
                    ).then((res) {
                      if (res == true) _fetchComplaints(showLoading: false);
                    });
                  },
                  cells: [
                    DataCell(Text(AppTranslations.formatDigits('${idx + 1}', lang), style: const TextStyle(fontSize: 12))),
                    DataCell(
                      SizedBox(
                        width: 130,
                        child: AppTranslatedText(
                          c.area ?? c.location ?? ref.watch(tenantProvider).tenant?.resolvedWardBadge(lang, activeTier: ref.watch(activeTierProvider)) ?? '-',
                          targetLanguage: lang,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    DataCell(
                      SizedBox(
                        width: 170,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppTranslatedText(
                              c.title,
                              targetLanguage: lang,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                            AppTranslatedText(
                              c.description,
                              targetLanguage: lang,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ),
                    ),
                    DataCell(
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: _getStatusBg(c.status),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: _getStatusBorderColor(c.status)),
                        ),
                        child: Text(
                          _getStatusText(c.status, lang),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: _getStatusTextColor(c.status),
                          ),
                        ),
                      ),
                    ),
                    DataCell(
                      SizedBox(
                        width: 140,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppTranslatedText(
                              c.citizenName ?? '--',
                              targetLanguage: lang,
                              isName: true,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                            if (c.citizenMobile != null && c.citizenMobile!.isNotEmpty)
                              Text(AppTranslations.formatDigits(c.citizenMobile!, lang), style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                          ],
                        ),
                      ),
                    ),
                    DataCell(
                      Text(
                        AppTranslations.formatDate(c.createdAt, lang, pattern: 'MMM d, yyyy'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
