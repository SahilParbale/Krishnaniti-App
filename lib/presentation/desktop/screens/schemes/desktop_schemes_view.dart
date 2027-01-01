import 'package:flutter/material.dart';
import 'package:nagarsevak_mobile/core/services/form_draft_service.dart';
import 'package:nagarsevak_mobile/presentation/providers/tenant_provider.dart';
import 'package:nagarsevak_mobile/presentation/widgets/draft_status_banner.dart';
import '../../../../core/services/ward_setup_service.dart';
import '../../common/desktop_overview_card.dart';
import '../../common/desktop_responsive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/realtime_sync_service.dart';
import '../../../../core/services/translation_service.dart';
import '../../../providers/language_provider.dart';
import 'package:nagarsevak_mobile/data/models/scheme_model.dart';
import 'package:nagarsevak_mobile/data/models/voter_model.dart';
import 'package:nagarsevak_mobile/data/repositories/schemes_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/voters_repository.dart';
import 'package:nagarsevak_mobile/presentation/desktop/common/desktop_modal_dialog.dart';
import 'package:nagarsevak_mobile/presentation/screens/schemes/scheme_report_generator.dart';
import 'package:nagarsevak_mobile/presentation/widgets/app_dropdown.dart';
import 'package:nagarsevak_mobile/presentation/widgets/app_load_more_footer.dart';
import 'package:nagarsevak_mobile/presentation/widgets/app_required_fields_dialog.dart';

/// Desktop Government Schemes View matching SchemeList.tsx verbatim:
/// - Sticky Header: Title + Subtitle + Help + Find Schemes (AI) + Add Scheme
/// - Schemes vs Applications Tab Navigation
/// - Category Filter Pills: All, Women, Student, Senior Citizen, Farmer, Health, Youth, Housing
/// - Search Bar
/// - View Mode Toggle: Grid vs Report
/// - Scheme Cards with expandable accordion details (Eligibility, Benefits, Documents, Apply, Delete)
class DesktopSchemesView extends ConsumerStatefulWidget {
  const DesktopSchemesView({super.key});

  @override
  ConsumerState<DesktopSchemesView> createState() => _DesktopSchemesViewState();
}

class _DesktopSchemesViewState extends ConsumerState<DesktopSchemesView>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['schemes', 'scheme_applications'];

  @override
  void onRealtimeSync() => _loadSchemes(showLoading: false);
  String _activeTab = 'schemes'; // 'schemes' | 'applications'
  String _activeCategory = 'All';
  String _appStatusFilter = 'All'; // 'All' | 'Pending' | 'Approved' | 'Rejected'
  String _viewMode = 'grid'; // 'grid' | 'table'
  String _searchQuery = '';
  String _appSearchQuery = '';
  int? _expandedSchemeId;
  int _displayedLimit = 20;

  bool _loading = true;
  List<SchemeModel> _schemes = [];
  List<SchemeApplicationModel> _applications = [];

  List<SchemeModel> get _visibleSchemes =>
      _filteredSchemes.take(_displayedLimit).toList();

  List<SchemeApplicationModel> get _visibleApplications =>
      _filteredApplications.take(_displayedLimit).toList();

  static const List<Map<String, String>> _categories = [
    {'id': 'All', 'en': 'All', 'mr': 'सर्व', 'hi': 'सभी'},
    {'id': 'Women', 'en': 'Women', 'mr': 'महिला', 'hi': 'महिला'},
    {'id': 'Student', 'en': 'Student', 'mr': 'विद्यार्थी', 'hi': 'छात्र'},
    {'id': 'Senior Citizen', 'en': 'Senior Citizen', 'mr': 'ज्येष्ठ नागरिक', 'hi': 'वरिष्ठ नागरिक'},
    {'id': 'Farmer', 'en': 'Farmer', 'mr': 'शेतकरी', 'hi': 'किसान'},
    {'id': 'Health', 'en': 'Health', 'mr': 'आरोग्य', 'hi': 'स्वास्थ्य'},
    {'id': 'Youth', 'en': 'Youth', 'mr': 'युवा', 'hi': 'युवा'},
    {'id': 'Housing', 'en': 'Housing', 'mr': 'गृहनिर्माण', 'hi': 'आवास'},
  ];

  @override
  void initState() {
    super.initState();
    _loadSchemes();
  }

  Future<void> _loadSchemes({bool showLoading = true}) async {
    if (showLoading) setState(() => _loading = true);
    try {
      final repo = ref.read(schemesRepoProvider);
      final schemesFuture = repo.getSchemes();
      final appsFuture = repo.getApplications();
      final list = await schemesFuture;
      final apps = await appsFuture;
      if (mounted) {
        setState(() {
          _schemes = list;
          _applications = apps;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<SchemeModel> get _filteredSchemes {
    return _schemes.where((s) {
      if (_activeCategory != 'All') {
        if (!s.category.toLowerCase().contains(_activeCategory.toLowerCase())) {
          return false;
        }
      }
      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.toLowerCase().trim();
        final matchName = s.name.toLowerCase().contains(q);
        final matchDesc = s.description.toLowerCase().contains(q);
        final matchBenefits = s.benefits.toLowerCase().contains(q);
        if (!matchName && !matchDesc && !matchBenefits) return false;
      }
      return true;
    }).toList();
  }

  List<SchemeApplicationModel> get _filteredApplications {
    return _applications.where((app) {
      if (_appStatusFilter != 'All' &&
          app.status.toLowerCase() != _appStatusFilter.toLowerCase()) {
        return false;
      }
      if (_appSearchQuery.trim().isNotEmpty) {
        final q = _appSearchQuery.toLowerCase().trim();
        final matchName = app.applicantName.toLowerCase().contains(q);
        final matchMobile = app.mobile.toLowerCase().contains(q);
        final matchAddress = app.address.toLowerCase().contains(q);
        final matchScheme = (app.schemeName ?? '').toLowerCase().contains(q);
        final matchNotes = (app.notes ?? '').toLowerCase().contains(q);
        final matchBenefit = (app.benefit ?? '').toLowerCase().contains(q);
        if (!matchName &&
            !matchMobile &&
            !matchAddress &&
            !matchScheme &&
            !matchNotes &&
            !matchBenefit) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  String _localizedCategory(String category, String lang) {
    final lower = category.trim().toLowerCase();
    for (final c in _categories) {
      if (c['id']!.toLowerCase() == lower) {
        return c[lang] ?? c['en']!;
      }
    }
    return AppTranslations.translateDirect(category, lang: lang);
  }

  void _openAddSchemeDialog() {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final eligCtrl = TextEditingController();
    final benCtrl = TextEditingController();
    final docCtrl = TextEditingController();
    String category = 'All';

    final draft = FormDraftBinding(
      draftKey: 'scheme_form',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'name': nameCtrl,
        'desc': descCtrl,
        'elig': eligCtrl,
        'ben': benCtrl,
        'doc': docCtrl,
      },
      extraValues: () => {'category': category},
      restoreExtra: (extra) {
        if (extra['category'] is String && extra['category'].toString().isNotEmpty) {
          category = extra['category'].toString();
        }
      },
      hasExtraChanges: () => category != 'All',
      resetExtra: () => category = 'All',
    );
    draft.attachAndRestore();
    var modalAlive = true;

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => ValueListenableBuilder<String>(
        valueListenable: appLanguageValueNotifier,
        builder: (ctx, dlgLang, _) => StatefulBuilder(
          builder: (ctx, setDlgState) {
            draft.onChanged = () {
              if (modalAlive && ctx.mounted) setDlgState(() {});
            };
            return DesktopModalDialog(
              title: AppTranslations.pick(
              dlgLang,
              en: 'Add Government Scheme',
              mr: 'शासकीय योजना जोडा',
              hi: 'सरकारी योजना जोड़ें',
            ),
            subtitle: AppTranslations.pick(
              dlgLang,
              en: 'Create a welfare scheme with eligibility criteria and benefits',
              mr: 'पात्रता निकष आणि लाभांसह कल्याणकारी योजना तयार करा',
              hi: 'पात्रता मानदंड और लाभों के साथ कल्याणकारी योजना बनाएं',
            ),
            icon: Icons.account_balance_rounded,
            width: 580,
            onClose: () => Navigator.pop(ctx),
            actions: [
              DesktopModalDialog.cancelButton(ctx),
              const SizedBox(width: 12),
              DesktopModalDialog.primaryButton(
                text: AppTranslations.pick(dlgLang, en: 'Save Scheme', mr: 'योजना जतन करा', hi: 'योजना सहेजें'),
                onPressed: () async {
                  final ok = await validateAndShowRequiredPopup(
                    ctx,
                    lang: dlgLang,
                    fields: [
                      RequiredFieldCheck(
                        AppTranslations.pick(dlgLang, en: 'Scheme Name', mr: 'योजनेचे नाव', hi: 'योजना का नाम'),
                        nameCtrl.text.trim().isEmpty,
                      ),
                    ],
                  );
                  if (!ok) return;
                  final newScheme = SchemeModel(
                    id: 0,
                    name: nameCtrl.text.trim(),
                    description: descCtrl.text.trim(),
                    eligibility: eligCtrl.text.trim(),
                    benefits: benCtrl.text.trim(),
                    documents: docCtrl.text.trim(),
                    category: category,
                  );
                  try {
                    await ref.read(schemesRepoProvider).createScheme(newScheme);
                    await draft.markSubmitted();
                    if (ctx.mounted) Navigator.pop(ctx);
                    RealtimeSyncService.instance.notifyLocalMutation(const ['schemes']);
                    _loadSchemes(showLoading: false);
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(AppTranslations.pick(dlgLang, en: 'Failed to save scheme: $e', mr: 'योजना जतन करण्यात अयशस्वी: $e', hi: 'योजना सहेजने में विफल: $e')),
                          backgroundColor: const Color(0xFFDC2626),
                        ),
                      );
                    }
                  }
                },
              ),
            ],
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DraftStatusBanner(
                  visible: draft.hasDraft,
                  lang: dlgLang,
                  onClear: () => draft.clearDraft(),
                ),
                Text(
                  AppTranslations.pick(dlgLang, en: 'Scheme Name *', mr: 'योजनेचे नाव *', hi: 'योजना का नाम *'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: nameCtrl,
                  decoration: desktopInputDecoration(
                    hintText: AppTranslations.pick(
                      dlgLang,
                      en: 'e.g. Pradhan Mantri Awas Yojana...',
                      mr: 'उदा. प्रधानमंत्री आवास योजना...',
                      hi: 'जैसे प्रधानमंत्री आवास योजना...',
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  AppTranslations.pick(dlgLang, en: 'Category *', mr: 'वर्गवारी *', hi: 'श्रेणी *'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                AppDropdown<String>(
                  value: category,
                  height: 44,
                  backgroundColor: const Color(0xFFF8FAFC),
                  borderColor: const Color(0xFFE2E8F0),
                  items: {
                    ...ref.watch(wardSetupProvider).schemeCategories,
                    category,
                  }.map((c) => DropdownMenuItem(value: c, child: Text(_localizedCategory(c, dlgLang)))).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setDlgState(() => category = val);
                      draft.notifyChanged();
                    }
                  },
                ),
                const SizedBox(height: 14),
                Text(
                  AppTranslations.pick(dlgLang, en: 'Description', mr: 'वर्णन', hi: 'विवरण'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: desktopInputDecoration(
                    hintText: AppTranslations.pick(
                      dlgLang,
                      en: 'Summary of the scheme...',
                      mr: 'योजनेचा सारांश...',
                      hi: 'योजना का सारांश...',
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  AppTranslations.pick(dlgLang, en: 'Eligibility Criteria', mr: 'पात्रता निकष', hi: 'पात्रता मानदंड'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: eligCtrl,
                  maxLines: 2,
                  decoration: desktopInputDecoration(
                    hintText: AppTranslations.pick(
                      dlgLang,
                      en: 'Who qualifies for this benefit...',
                      mr: 'या लाभासाठी कोण पात्र आहे...',
                      hi: 'इस लाभ के लिए कौन पात्र है...',
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  AppTranslations.pick(dlgLang, en: 'Benefits', mr: 'लाभ', hi: 'लाभ'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: benCtrl,
                  maxLines: 2,
                  decoration: desktopInputDecoration(
                    hintText: AppTranslations.pick(
                      dlgLang,
                      en: 'Financial subsidy, training, or kit...',
                      mr: 'आर्थिक अनुदान, प्रशिक्षण किंवा संच...',
                      hi: 'वित्तीय सहायता, प्रशिक्षण या किट...',
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  AppTranslations.pick(dlgLang, en: 'Required Documents', mr: 'आवश्यक कागदपत्रे', hi: 'आवश्यक दस्तावेज़'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: docCtrl,
                  maxLines: 2,
                  decoration: desktopInputDecoration(
                    hintText: AppTranslations.pick(
                      dlgLang,
                      en: 'Aadhaar, income certificate, ration card...',
                      mr: 'आधार कार्ड, उत्पन्न दाखला, शिधापत्रिका...',
                      hi: 'आधार, आय प्रमाण पत्र, राशन कार्ड...',
                    ),
                  ),
                ),
              ],
            ),
          );
          },
        ),
      ),
    ).whenComplete(() {
      modalAlive = false;
      draft.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final isApps = _activeTab == 'applications';
    final items = _filteredSchemes;
    final visibleItems = _visibleSchemes;
    final appItems = _filteredApplications;
    final visibleApps = _visibleApplications;
    final currentTotal = isApps ? appItems.length : items.length;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(DesktopResponsive.of(context).contentPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Header (matching SchemeList.tsx lines 180-200)
            _buildHeader(lang),

            const SizedBox(height: 16),

            DesktopOverviewCard(
              title: isApps
                  ? AppTranslations.pick(
                      lang,
                      en: 'Applications Overview',
                      mr: 'अर्ज आढावा',
                      hi: 'आवेदन अवलोकन',
                    )
                  : AppTranslations.pick(
                      lang,
                      en: 'Schemes Overview',
                      mr: 'योजना आढावा',
                      hi: 'योजना अवलोकन',
                    ),
              count: currentTotal,
              lang: lang,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 2. Tabs: Schemes vs Applications (matching lines 200-210)
                  _buildTabRow(lang),

                  const SizedBox(height: 16),

                  if (!isApps) ...[
                    // 3. Category Filter Pills & Search (matching lines 212-276)
                    _buildCategoryPills(lang),
                    const SizedBox(height: 16),
                    _buildSearchBar(lang),
                    const SizedBox(height: 16),

                    // 4. Content Area (Schemes)
                    if (_loading)
                      _buildLoadingGrid()
                    else if (items.isEmpty)
                      _buildEmptyState(lang)
                    else if (_viewMode == 'grid')
                      _buildSchemesGrid(visibleItems, lang)
                    else
                      _buildReportTable(visibleItems, lang),

                    // 5. Pagination Load More Footer
                    if (!_loading && items.isNotEmpty)
                      AppLoadMoreFooter(
                        currentCount: visibleItems.length,
                        totalCount: items.length,
                        pageSize: 20,
                        onLoadMore: () {
                          setState(() => _displayedLimit += 20);
                        },
                        label: lang == 'mr' ? 'योजना' : (lang == 'hi' ? 'योजनाएं' : 'schemes'),
                        isMarathi: lang == 'mr',
                      ),
                  ] else ...[
                    // 3. Status Filter Pills & Search (Applications)
                    _buildApplicationStatusPills(lang),
                    const SizedBox(height: 16),
                    _buildAppSearchBar(lang),
                    const SizedBox(height: 16),

                    // 4. Content Area (Applications)
                    if (_loading)
                      _buildLoadingGrid()
                    else if (appItems.isEmpty)
                      _buildEmptyApplicationsState(lang)
                    else if (_viewMode == 'grid')
                      _buildApplicationsGrid(visibleApps, lang)
                    else
                      _buildApplicationsTable(visibleApps, lang),

                    // 5. Pagination Load More Footer
                    if (!_loading && appItems.isNotEmpty)
                      AppLoadMoreFooter(
                        currentCount: visibleApps.length,
                        totalCount: appItems.length,
                        pageSize: 20,
                        onLoadMore: () {
                          setState(() => _displayedLimit += 20);
                        },
                        label: AppTranslations.pick(
                          lang,
                          en: 'applications',
                          mr: 'अर्ज',
                          hi: 'आवेदन',
                        ),
                        isMarathi: lang == 'mr',
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- Header ---
  Widget _buildHeader(String lang) {
    final title = AppTranslations.t('schemes.title', lang: lang);
    final subtitle = AppTranslations.t('schemes.subtitle', lang: lang);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.assignment_turned_in_rounded, size: 26, color: Color(0xFF0369A1)),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Color(0xFF0F172A), letterSpacing: -0.5),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
            ),
          ],
        ),

        // Actions: Download Report + Find Schemes (AI) + Add Scheme
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: () {
                SchemeReportGenerator.generateAndPrintListReport(
                  context: context,
                  schemes: _filteredSchemes,
                  lang: lang,
                );
              },
              icon: const Icon(Icons.download_rounded, size: 16, color: Color(0xFF0284C7)),
              label: Text(
                AppTranslations.getDownloadReport(lang),
                style: const TextStyle(color: Color(0xFF0284C7), fontWeight: FontWeight.w600, fontSize: 14),
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: const Color(0xFFF0F9FF),
                side: const BorderSide(color: Color(0xFFBAE6FD)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(width: 8),

            OutlinedButton.icon(
              onPressed: () {},
              icon: const Icon(Icons.auto_awesome_rounded, size: 16, color: Color(0xFF0284C7)),
              label: Text(
                lang == 'mr' ? 'योजना शोधा (AI)' : (lang == 'hi' ? 'योजनाएं खोजें (AI)' : 'Find Schemes (AI)'),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF0369A1)),
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: const Color(0xFFF0F9FF),
                side: const BorderSide(color: Color(0xFFBAE6FD)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: _activeTab == 'applications'
                  ? () => _openAddApplicationDialog()
                  : _openAddSchemeDialog,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.add, size: 16, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(
                    _activeTab == 'applications'
                        ? AppTranslations.pick(
                            lang,
                            en: 'New Application',
                            mr: 'नवीन अर्ज',
                            hi: 'नया आवेदन',
                          )
                        : AppTranslations.t('schemes.add_scheme', lang: lang),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      letterSpacing: -0.1,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  // --- Tab Row (Schemes vs Applications) ---
  Widget _buildTabRow(String lang) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              _buildTabButton(
                title: lang == 'mr' ? 'योजना' : (lang == 'hi' ? 'योजनाएं' : 'Schemes'),
                isActive: _activeTab == 'schemes',
                onTap: () => setState(() {
                  _activeTab = 'schemes';
                  _displayedLimit = 20;
                }),
              ),
              const SizedBox(width: 24),
              _buildTabButton(
                title: lang == 'mr' ? 'अर्ज' : (lang == 'hi' ? 'आवेदन' : 'Applications'),
                isActive: _activeTab == 'applications',
                onTap: () => setState(() {
                  _activeTab = 'applications';
                  _displayedLimit = 20;
                }),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                _buildViewToggleButton(
                  icon: Icons.grid_view_rounded,
                  label: AppTranslations.t('common.grid', lang: lang),
                  isActive: _viewMode == 'grid',
                  onTap: () => setState(() => _viewMode = 'grid'),
                ),
                const SizedBox(width: 4),
                _buildViewToggleButton(
                  icon: Icons.table_rows_rounded,
                  label: lang == 'mr' ? 'तक्ता' : (lang == 'hi' ? 'तालिका' : 'Table'),
                  isActive: _viewMode == 'table',
                  onTap: () => setState(() => _viewMode = 'table'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildViewToggleButton({
    required IconData icon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isActive ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          boxShadow: isActive ? [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 2, offset: const Offset(0, 1))] : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: isActive ? const Color(0xFF0369A1) : const Color(0xFF64748B)),
            const SizedBox(width: 5),
            Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isActive ? const Color(0xFF0369A1) : const Color(0xFF64748B))),
          ],
        ),
      ),
    );
  }

  Widget _buildTabButton({
    required String title,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isActive ? const Color(0xFF0284C7) : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Text(
          title,
          style: TextStyle(
            fontSize: 14,
            fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
            color: isActive ? const Color(0xFF0284C7) : const Color(0xFF64748B),
          ),
        ),
      ),
    );
  }

  // --- Category Pills ---
  Widget _buildCategoryPills(String lang) {
    final setupCats = ref.watch(wardSetupProvider).schemeCategories;
    final knownLower = {for (final c in _categories) c['id']!.toLowerCase()};
    final dynamicCats = <Map<String, String>>[
      ..._categories,
      for (final raw in setupCats)
        if (raw.trim().isNotEmpty && !knownLower.contains(raw.trim().toLowerCase()))
          {'id': raw.trim(), 'en': raw.trim(), 'mr': raw.trim(), 'hi': raw.trim()},
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: dynamicCats.map((c) {
          final isSelected = _activeCategory == c['id'];
          final label = c[lang] ?? c['en']!;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: InkWell(
              onTap: () => setState(() {
                _activeCategory = c['id']!;
                _displayedLimit = 20;
              }),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFF0284C7) : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: isSelected ? const Color(0xFF0284C7) : const Color(0xFFE2E8F0)),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    color: isSelected ? Colors.white : const Color(0xFF475569),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // --- Search Bar ---
  Widget _buildSearchBar(String lang) {
    return TextField(
      onChanged: (v) => setState(() {
        _searchQuery = v;
        _displayedLimit = 20;
      }),
      decoration: InputDecoration(
        hintText: lang == 'mr'
            ? 'शीर्षक, पात्रता, लाभांनुसार शोधा...'
            : (lang == 'hi' ? 'शीर्षक, पात्रता, लाभों द्वारा खोजें...' : 'Search schemes by title, eligibility, benefits...'),
        prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF94A3B8)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
      ),
    );
  }

  // --- Schemes Grid (Expandable Accordion Cards) ---
  Widget _buildSchemesGrid(List<SchemeModel> items, String lang) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final scheme = items[index];
        final isExpanded = _expandedSchemeId == scheme.id;
        final name = scheme.localizedNameFor(lang);
        final desc = scheme.localizedDescriptionFor(lang);
        final elig = scheme.localizedEligibilityFor(lang);
        final ben = scheme.localizedBenefitsFor(lang);
        final docs = scheme.localizedDocumentsFor(lang);

        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 3,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: () {
                  setState(() {
                    _expandedSchemeId = isExpanded ? null : scheme.id;
                  });
                },
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0F9FF),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFBAE6FD)),
                        ),
                        child: const Icon(Icons.description_outlined, color: Color(0xFF0284C7), size: 22),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: AppTranslatedText(
                                    name,
                                    targetLanguage: lang,
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                                  ),
                                ),
                                if (scheme.category.isNotEmpty) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      _localizedCategory(scheme.category, lang),
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            AppTranslatedText(
                              desc,
                              targetLanguage: lang,
                              maxLines: isExpanded ? 10 : 2,
                              overflow: isExpanded ? null : TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), height: 1.4),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Icon(
                        isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                        color: const Color(0xFF94A3B8),
                      ),
                    ],
                  ),
                ),
              ),

              // Expanded Details Accordion
              if (isExpanded) ...[
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (elig.isNotEmpty) ...[
                        _buildDetailSection(
                          AppTranslations.pick(lang, en: 'Eligibility:', mr: 'पात्रता:', hi: 'पात्रता:'),
                          elig,
                          Icons.check_circle_outline_rounded,
                          const Color(0xFF0284C7),
                          lang,
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (ben.isNotEmpty) ...[
                        _buildDetailSection(
                          AppTranslations.pick(lang, en: 'Benefits:', mr: 'लाभ:', hi: 'लाभ:'),
                          ben,
                          Icons.card_giftcard_rounded,
                          const Color(0xFF0284C7),
                          lang,
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (docs.isNotEmpty) ...[
                        _buildDetailSection(
                          AppTranslations.pick(lang, en: 'Documents:', mr: 'कागदपत्रे:', hi: 'दस्तावेज़:'),
                          docs,
                          Icons.attachment_rounded,
                          const Color(0xFF475569),
                          lang,
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Actions
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () {},
                            icon: const Icon(Icons.download_rounded, size: 16),
                            label: Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Download Brochure',
                                mr: 'माहिती पुस्तिका डाउनलोड करा',
                                hi: 'विवरणिका डाउनलोड करें',
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            onPressed: () => _openAddApplicationDialog(initialScheme: scheme),
                            icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                            label: Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Apply for Citizen',
                                mr: 'नागरिकासाठी अर्ज करा',
                                hi: 'नागरिक के लिए आवेदन करें',
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0284C7),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildDetailSection(String title, String content, IconData icon, Color iconColor, String lang) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: iconColor),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
              const SizedBox(height: 2),
              AppTranslatedText(
                content,
                targetLanguage: lang,
                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), height: 1.4),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // --- Report Table View (matching SchemeList.tsx lines 318-368) ---
  Widget _buildReportTable(List<SchemeModel> items, String lang) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: DesktopFullWidthTable(
        child: DataTable(
          dataRowMinHeight: 56,
          dataRowMaxHeight: double.infinity,
          columns: [
            DataColumn(label: Text(AppTranslations.getReportColumn('sr_no', lang), style: const TextStyle(fontWeight: FontWeight.w700))),
            DataColumn(label: Text(AppTranslations.getReportColumn('scheme_name', lang), style: const TextStyle(fontWeight: FontWeight.w700))),
            DataColumn(label: Text(AppTranslations.getReportColumn('category', lang), style: const TextStyle(fontWeight: FontWeight.w700))),
            DataColumn(label: Text(AppTranslations.getReportColumn('eligibility', lang), style: const TextStyle(fontWeight: FontWeight.w700))),
            DataColumn(label: Text(AppTranslations.getReportColumn('benefits', lang), style: const TextStyle(fontWeight: FontWeight.w700))),
          ],
          rows: items.asMap().entries.map((entry) {
            final idx = entry.key + 1;
            final s = entry.value;
            return DataRow(
              cells: [
                DataCell(Text(AppTranslations.formatDigits(idx, lang))),
                DataCell(
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: AppTranslatedText(
                        s.localizedNameFor(lang),
                        targetLanguage: lang,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
                DataCell(Text(_localizedCategory(s.category, lang))),
                DataCell(
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 280),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: AppTranslatedText(
                        s.localizedEligibilityFor(lang),
                        targetLanguage: lang,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, height: 1.35),
                      ),
                    ),
                  ),
                ),
                DataCell(
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 280),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: AppTranslatedText(
                        s.localizedBenefitsFor(lang),
                        targetLanguage: lang,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, height: 1.35),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  // --- Applications Tab UI & Actions ---
  String _localizedAppStatus(String status, String lang) {
    switch (status.toLowerCase()) {
      case 'approved':
        return AppTranslations.pick(lang, en: 'Approved', mr: 'मंजूर', hi: 'स्वीकृत');
      case 'rejected':
        return AppTranslations.pick(lang, en: 'Rejected', mr: 'नाकारले', hi: 'अस्वीकृत');
      case 'pending':
      default:
        return AppTranslations.pick(lang, en: 'Pending', mr: 'प्रलंबित', hi: 'लंबित');
    }
  }

  Widget _buildApplicationStatusPills(String lang) {
    final statuses = [
      {'id': 'All', 'en': 'All', 'mr': 'सर्व', 'hi': 'सभी'},
      {'id': 'Pending', 'en': 'Pending', 'mr': 'प्रलंबित', 'hi': 'लंबित'},
      {'id': 'Approved', 'en': 'Approved', 'mr': 'मंजूर', 'hi': 'स्वीकृत'},
      {'id': 'Rejected', 'en': 'Rejected', 'mr': 'नाकारले', 'hi': 'अस्वीकृत'},
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: statuses.map((s) {
          final isSelected = _appStatusFilter == s['id'];
          final label = s[lang] ?? s['en']!;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: InkWell(
              onTap: () => setState(() {
                _appStatusFilter = s['id']!;
                _displayedLimit = 20;
              }),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFF0284C7) : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected ? const Color(0xFF0284C7) : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    color: isSelected ? Colors.white : const Color(0xFF475569),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildAppSearchBar(String lang) {
    return TextField(
      onChanged: (v) => setState(() {
        _appSearchQuery = v;
        _displayedLimit = 20;
      }),
      decoration: InputDecoration(
        hintText: AppTranslations.pick(
          lang,
          en: 'Search applications by applicant, mobile, scheme, address...',
          mr: 'अर्जदाराचे नाव, मोबाईल, योजना, पत्त्यानुसार शोधा...',
          hi: 'आवेदक, मोबाइल, योजना, पते से खोजें...',
        ),
        prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF94A3B8)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
      ),
    );
  }

  Widget _buildApplicationsGrid(List<SchemeApplicationModel> apps, String lang) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = DesktopResponsive.adaptiveGridColumns(
          constraints.maxWidth,
          targetCardWidth: 295,
          spacing: 16,
          minColumns: 1,
          maxColumns: 6,
        );
        final cardWidth = (constraints.maxWidth - (cols - 1) * 16) / cols;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: apps.map((app) {
            final rawSchemeTitle = app.schemeName != null && app.schemeName!.isNotEmpty
                ? SchemeModel.extractLocalized(app.schemeName!, lang != 'en')
                : (_schemes
                        .where((s) => s.id == app.schemeId)
                        .map((s) => s.localizedNameFor(lang))
                        .firstOrNull ??
                    AppTranslations.pick(lang, en: 'Scheme', mr: 'योजना', hi: 'योजना'));
            return SizedBox(
              width: cardWidth,
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: AppTranslatedText(
                            app.applicantName,
                            targetLanguage: lang,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: app.statusBgColor,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _localizedAppStatus(app.status, lang),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: app.statusColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    AppTranslatedText(
                      rawSchemeTitle,
                      targetLanguage: lang,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF0369A1),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(Icons.phone_outlined, size: 14, color: Color(0xFF64748B)),
                        const SizedBox(width: 6),
                        Text(
                          app.mobile.isNotEmpty ? AppTranslations.formatDigits(app.mobile, lang) : '-',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                        ),
                      ],
                    ),
                    if (app.address.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.location_on_outlined, size: 14, color: Color(0xFF64748B)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: AppTranslatedText(
                              app.address,
                              targetLanguage: lang,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if ((app.benefit ?? '').isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0F9FF),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFBAE6FD)),
                        ),
                        child: AppTranslatedText(
                          '${AppTranslations.pick(lang, en: 'Benefit', mr: 'लाभ', hi: 'लाभ')}: ${app.benefit}',
                          targetLanguage: lang,
                          style: const TextStyle(fontSize: 12, color: Color(0xFF0369A1)),
                        ),
                      ),
                    ],
                    if ((app.rejectionReason ?? '').isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: AppTranslatedText(
                          '${AppTranslations.pick(lang, en: 'Reason', mr: 'कारण', hi: 'कारण')}: ${app.rejectionReason}',
                          targetLanguage: lang,
                          style: const TextStyle(fontSize: 12, color: Color(0xFFB91C1C)),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    const Divider(height: 1, color: Color(0xFFF1F5F9)),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton.icon(
                          onPressed: () => _openUpdateApplicationStatusDialog(app),
                          icon: const Icon(Icons.edit_outlined, size: 15),
                          label: Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Update Status',
                              mr: 'स्थिती बदला',
                              hi: 'स्थिति बदलें',
                            ),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF0284C7),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          ),
                        ),
                        IconButton(
                          onPressed: () => _confirmDeleteApplication(app),
                          icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Color(0xFFDC2626)),
                          tooltip: AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'हटाएं'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildApplicationsTable(List<SchemeApplicationModel> apps, String lang) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: DesktopFullWidthTable(
        child: DataTable(
          dataRowMinHeight: 56,
          dataRowMaxHeight: double.infinity,
          columns: [
            DataColumn(label: Text(AppTranslations.getReportColumn('sr_no', lang), style: const TextStyle(fontWeight: FontWeight.w700))),
            DataColumn(label: Text(AppTranslations.pick(lang, en: 'Applicant', mr: 'अर्जदार', hi: 'आवेदक'), style: const TextStyle(fontWeight: FontWeight.w700))),
            DataColumn(label: Text(AppTranslations.pick(lang, en: 'Mobile', mr: 'मोबाईल', hi: 'मोबाइल'), style: const TextStyle(fontWeight: FontWeight.w700))),
            DataColumn(label: Text(AppTranslations.getReportColumn('scheme_name', lang), style: const TextStyle(fontWeight: FontWeight.w700))),
            DataColumn(label: Text(AppTranslations.pick(lang, en: 'Address', mr: 'पत्ता', hi: 'पता'), style: const TextStyle(fontWeight: FontWeight.w700))),
            DataColumn(label: Text(AppTranslations.pick(lang, en: 'Status', mr: 'स्थिती', hi: 'स्थिति'), style: const TextStyle(fontWeight: FontWeight.w700))),
            DataColumn(label: Text(AppTranslations.pick(lang, en: 'Actions', mr: 'कृती', hi: 'कार्रवाई'), style: const TextStyle(fontWeight: FontWeight.w700))),
          ],
          rows: apps.asMap().entries.map((entry) {
            final idx = entry.key + 1;
            final app = entry.value;
            final schemeTitle = app.schemeName != null && app.schemeName!.isNotEmpty
                ? SchemeModel.extractLocalized(app.schemeName!, lang != 'en')
                : (_schemes
                        .where((s) => s.id == app.schemeId)
                        .map((s) => s.localizedNameFor(lang))
                        .firstOrNull ??
                    '-');
            return DataRow(
              cells: [
                DataCell(Text(AppTranslations.formatDigits(idx, lang))),
                DataCell(
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 180),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: AppTranslatedText(
                        app.applicantName,
                        targetLanguage: lang,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
                DataCell(Text(app.mobile.isNotEmpty ? AppTranslations.formatDigits(app.mobile, lang) : '-')),
                DataCell(
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: AppTranslatedText(
                        schemeTitle,
                        targetLanguage: lang,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
                DataCell(
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: app.address.isNotEmpty
                          ? AppTranslatedText(
                              app.address,
                              targetLanguage: lang,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, height: 1.35),
                            )
                          : const Text('-'),
                    ),
                  ),
                ),
                DataCell(
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: app.statusBgColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _localizedAppStatus(app.status, lang),
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: app.statusColor),
                    ),
                  ),
                ),
                DataCell(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: () => _openUpdateApplicationStatusDialog(app),
                        icon: const Icon(Icons.edit_outlined, size: 18, color: Color(0xFF0284C7)),
                        tooltip: AppTranslations.pick(lang, en: 'Update Status', mr: 'स्थिती बदला', hi: 'स्थिति बदलें'),
                      ),
                      IconButton(
                        onPressed: () => _confirmDeleteApplication(app),
                        icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Color(0xFFDC2626)),
                        tooltip: AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'हटाएं'),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildEmptyApplicationsState(String lang) {
    final emptyMsg = AppTranslations.pick(
      lang,
      en: 'No scheme applications found',
      mr: 'कोणतेही योजना अर्ज आढळले नाहीत',
      hi: 'कोई योजना आवेदन नहीं मिला',
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40),
      alignment: Alignment.center,
      child: Column(
        children: [
          const Icon(Icons.assignment_outlined, size: 40, color: Color(0xFF94A3B8)),
          const SizedBox(height: 10),
          Text(emptyMsg, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF475569))),
        ],
      ),
    );
  }

  void _openAddApplicationDialog({SchemeModel? initialScheme}) {
    final lang = ref.read(appLanguageProvider);
    if (_schemes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppTranslations.pick(
              lang,
              en: 'Please add a government scheme first.',
              mr: 'कृपया प्रथम शासकीय योजना जोडा.',
              hi: 'कृपया पहले एक सरकारी योजना जोड़ें।',
            ),
          ),
        ),
      );
      return;
    }

    int selectedSchemeId = initialScheme?.id ?? _schemes.first.id;
    final nameCtrl = TextEditingController();
    final mobileCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final benefitCtrl = TextEditingController();
    final rejectionReasonCtrl = TextEditingController();
    final voterSearchCtrl = TextEditingController();

    int? selectedVoterId;
    bool isSearchMode = false;
    bool isSearching = false;
    List<VoterModel> searchResults = [];
    int searchSeq = 0;
    bool saving = false;

    final initialSchemeId = selectedSchemeId;
    final applyDraft = FormDraftBinding(
      draftKey: 'scheme_apply_${initialScheme?.id ?? 'any'}',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'name': nameCtrl,
        'mobile': mobileCtrl,
        'address': addressCtrl,
        'notes': notesCtrl,
        'benefit': benefitCtrl,
        'rejectionReason': rejectionReasonCtrl,
      },
      extraValues: () => {
        'schemeId': selectedSchemeId,
        'voterId': selectedVoterId,
      },
      restoreExtra: (extra) {
        final sid = extra['schemeId'];
        if (sid is int && _schemes.any((s) => s.id == sid)) {
          selectedSchemeId = sid;
        }
        final vid = extra['voterId'];
        if (vid is int) selectedVoterId = vid;
      },
      hasExtraChanges: () =>
          selectedSchemeId != initialSchemeId || selectedVoterId != null,
      resetExtra: () {
        selectedSchemeId = initialSchemeId;
        selectedVoterId = null;
      },
    );
    applyDraft.attachAndRestore();
    var applyAlive = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          applyDraft.onChanged = () {
            if (applyAlive && ctx.mounted) setDlgState(() {});
          };
          final dlgLang = ref.read(appLanguageProvider);
          final selectedSchemeObj = initialScheme ??
              _schemes.where((s) => s.id == selectedSchemeId).firstOrNull;

          Future<void> runVoterSearch(String rawQuery) async {
            final q = rawQuery.trim();
            final mySeq = ++searchSeq;
            if (q.isEmpty) {
              setDlgState(() {
                isSearching = false;
                searchResults = [];
              });
              return;
            }
            setDlgState(() => isSearching = true);
            try {
              final results = await ref.read(votersRepoProvider).searchVoters(
                    query: q,
                    pageSize: 10,
                  );
              if (ctx.mounted && mySeq == searchSeq) {
                setDlgState(() {
                  searchResults = results;
                  isSearching = false;
                });
              }
            } catch (_) {
              if (ctx.mounted && mySeq == searchSeq) {
                setDlgState(() => isSearching = false);
              }
            }
          }

          return DesktopModalDialog(
            title: AppTranslations.pick(
              dlgLang,
              en: 'Apply for Scheme',
              mr: 'योजनेसाठी अर्ज करा',
              hi: 'योजना के लिए आवेदन करें',
            ),
            subtitle: selectedSchemeObj != null
                ? selectedSchemeObj.localizedNameFor(dlgLang)
                : AppTranslations.pick(
                    dlgLang,
                    en: 'Register a citizen application for a government scheme',
                    mr: 'शासकीय योजनेसाठी नागरिकाचा अर्ज नोंदवा',
                    hi: 'सरकारी योजना के लिए नागरिक का आवेदन दर्ज करें',
                  ),
            icon: Icons.assignment_ind_rounded,
            width: 560,
            onClose: () => Navigator.pop(ctx),
            actions: [
              DesktopModalDialog.cancelButton(ctx),
              const SizedBox(width: 12),
              DesktopModalDialog.primaryButton(
                text: AppTranslations.pick(
                  dlgLang,
                  en: saving ? 'Submitting...' : 'Submit Application',
                  mr: saving ? 'जतन करत आहे...' : 'अर्ज सादर करा',
                  hi: saving ? 'जमा हो रहा है...' : 'आवेदन जमा करें',
                ),
                isLoading: saving,
                onPressed: saving
                    ? () {}
                    : () async {
                        final ok = await validateAndShowRequiredPopup(
                          ctx,
                          lang: dlgLang,
                          fields: [
                            RequiredFieldCheck(
                              AppTranslations.pick(dlgLang, en: 'Select Scheme', mr: 'योजना निवडा', hi: 'योजना चुनें'),
                              selectedSchemeId <= 0,
                            ),
                            RequiredFieldCheck(
                              AppTranslations.pick(dlgLang, en: 'Applicant Name', mr: 'अर्जदाराचे नाव', hi: 'आवेदक का नाम'),
                              nameCtrl.text.trim().isEmpty,
                            ),
                          ],
                        );
                        if (!ok) return;
                        setDlgState(() => saving = true);
                        try {
                          final app = SchemeApplicationModel(
                            id: 0,
                            schemeId: selectedSchemeId,
                            schemeName: selectedSchemeObj?.name,
                            voterId: selectedVoterId,
                            applicantName: nameCtrl.text.trim(),
                            mobile: mobileCtrl.text.trim(),
                            address: addressCtrl.text.trim(),
                            status: 'Pending',
                            notes: notesCtrl.text.trim(),
                            benefit: benefitCtrl.text.trim(),
                            rejectionReason: rejectionReasonCtrl.text.trim(),
                            createdAt: DateTime.now(),
                          );
                          await ref.read(schemesRepoProvider).createApplication(app);
                          await applyDraft.markSubmitted();
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  AppTranslations.pick(
                                    dlgLang,
                                    en: 'Application submitted successfully',
                                    mr: 'अर्ज यशस्वीरित्या सादर झाला',
                                    hi: 'आवेदन सफलतापूर्वक जमा हो गया',
                                  ),
                                ),
                                backgroundColor: const Color(0xFF0284C7),
                              ),
                            );
                            setState(() => _activeTab = 'applications');
                            _loadSchemes();
                          }
                        } catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  AppTranslations.pick(
                                    dlgLang,
                                    en: 'Failed to submit application: $e',
                                    mr: 'अर्ज सादर करण्यात अयशस्वी: $e',
                                    hi: 'आवेदन जमा करने में विफल: $e',
                                  ),
                                ),
                                backgroundColor: const Color(0xFFDC2626),
                              ),
                            );
                          }
                        } finally {
                          if (ctx.mounted) setDlgState(() => saving = false);
                        }
                      },
              ),
            ],
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DraftStatusBanner(
                  visible: applyDraft.hasDraft,
                  lang: dlgLang,
                  onClear: () => applyDraft.clearDraft(),
                ),
                // Link a Voter? Card / Search Mode (matching SchemeApplicationModal.tsx lines 137-206)
                if (!isSearchMode)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFBAE6FD)),
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: const BoxDecoration(
                            color: Color(0xFFE0F2FE),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF0284C7)),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          AppTranslations.pick(dlgLang, en: 'Link a Voter?', mr: 'मतदार जोडायचा का?', hi: 'मतदाता जोड़ें?'),
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          AppTranslations.pick(
                            dlgLang,
                            en: 'Search and select a voter to auto-fill details',
                            mr: 'तपशील आपोआप भरण्यासाठी मतदार शोधा आणि निवडा',
                            hi: 'विवरण स्वतः भरने के लिए मतदाता खोजें और चुनें',
                          ),
                          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () => setDlgState(() => isSearchMode = true),
                          icon: const Icon(Icons.person_search_rounded, size: 16),
                          label: Text(
                            AppTranslations.pick(dlgLang, en: 'Search Voter List', mr: 'मतदार यादी शोधा', hi: 'मतदाता सूची खोजें'),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF0284C7),
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: Color(0xFFBAE6FD)),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            TextButton.icon(
                              onPressed: () => setDlgState(() => isSearchMode = false),
                              icon: const Icon(Icons.arrow_back_rounded, size: 14),
                              label: Text(
                                AppTranslations.pick(dlgLang, en: 'Back to form', mr: 'फॉर्मवर परत जा', hi: 'फ़ॉर्म पर वापस जाएं'),
                                style: const TextStyle(fontSize: 12),
                              ),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              AppTranslations.pick(dlgLang, en: 'Search Voter', mr: 'मतदार शोधा', hi: 'मतदाता खोजें'),
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: voterSearchCtrl,
                          autofocus: true,
                          onChanged: runVoterSearch,
                          decoration: desktopInputDecoration(
                            hintText: AppTranslations.pick(
                              dlgLang,
                              en: 'Search by Name, Mobile or EPIC...',
                              mr: 'नाव, मोबाईल किंवा EPIC ने शोधा...',
                              hi: 'नाम, मोबाइल या EPIC से खोजें...',
                            ),
                            prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF94A3B8)),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          constraints: const BoxConstraints(maxHeight: 180),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: isSearching
                              ? const Padding(
                                  padding: EdgeInsets.all(16),
                                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                                )
                              : searchResults.isNotEmpty
                                  ? ListView.separated(
                                      shrinkWrap: true,
                                      itemCount: searchResults.length,
                                      separatorBuilder: (_, __) => const Divider(height: 1),
                                      itemBuilder: (_, idx) {
                                        final v = searchResults[idx];
                                        final vName = v.displayNameFor(dlgLang);
                                        return ListTile(
                                          dense: true,
                                          title: Text(
                                            vName,
                                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                          ),
                                          subtitle: Text(
                                            '${v.age}Y • ${v.gender}${v.epicNo.isNotEmpty ? ' • ${v.epicNo}' : ''}',
                                            style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                                          ),
                                          trailing: const Icon(Icons.add_circle_outline_rounded, size: 18, color: Color(0xFF0284C7)),
                                          onTap: () {
                                            setDlgState(() {
                                              selectedVoterId = int.tryParse(v.id);
                                              nameCtrl.text = vName;
                                              mobileCtrl.text = v.mobile ?? '';
                                              addressCtrl.text = v.address;
                                              isSearchMode = false;
                                            });
                                          },
                                        );
                                      },
                                    )
                                  : Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Center(
                                        child: Text(
                                          voterSearchCtrl.text.trim().isNotEmpty
                                              ? AppTranslations.pick(dlgLang, en: 'No voters found', mr: 'कोणतेही मतदार सापडले नाहीत', hi: 'कोई मतदाता नहीं मिला')
                                              : AppTranslations.pick(dlgLang, en: 'Type to search...', mr: 'शोधण्यासाठी टाइप करा...', hi: 'खोजने के लिए टाइप करें...'),
                                          style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                                        ),
                                      ),
                                    ),
                        ),
                      ],
                    ),
                  ),

                if (initialScheme == null) ...[
                  Text(
                    AppTranslations.pick(dlgLang, en: 'Select Scheme *', mr: 'योजना निवडा *', hi: 'योजना चुनें *'),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 6),
                  AppDropdown<int>(
                    value: selectedSchemeId,
                    height: 44,
                    backgroundColor: const Color(0xFFF8FAFC),
                    borderColor: const Color(0xFFE2E8F0),
                    items: _schemes
                        .map((s) => DropdownMenuItem(
                              value: s.id,
                              child: AppTranslatedText(
                                s.localizedNameFor(dlgLang),
                                targetLanguage: dlgLang,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setDlgState(() => selectedSchemeId = val);
                    },
                  ),
                  const SizedBox(height: 14),
                ],

                // 1. Applicant Name *
                Text(
                  AppTranslations.pick(dlgLang, en: 'Applicant Name *', mr: 'अर्जदाराचे नाव *', hi: 'आवेदक का नाम *'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: nameCtrl,
                  decoration: desktopInputDecoration(
                    hintText: AppTranslations.pick(dlgLang, en: 'Full Name', mr: 'पूर्ण नाव', hi: 'पूरा नाम'),
                    prefixIcon: const Icon(Icons.person_outline_rounded, size: 17, color: Color(0xFF94A3B8)),
                  ),
                ),
                const SizedBox(height: 14),

                // 2. Mobile Number
                Text(
                  AppTranslations.pick(dlgLang, en: 'Mobile Number', mr: 'मोबाईल क्रमांक', hi: 'मोबाइल नंबर'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: mobileCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: desktopInputDecoration(
                    hintText: '+91...',
                    prefixIcon: const Icon(Icons.phone_outlined, size: 17, color: Color(0xFF94A3B8)),
                  ),
                ),
                const SizedBox(height: 14),

                // 3. Address
                Text(
                  AppTranslations.pick(dlgLang, en: 'Address', mr: 'पत्ता', hi: 'पता'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: addressCtrl,
                  maxLines: 2,
                  decoration: desktopInputDecoration(
                    hintText: AppTranslations.pick(dlgLang, en: 'Current Address', mr: 'सध्याचा पत्ता', hi: 'वर्तमान पता'),
                    prefixIcon: const Icon(Icons.location_on_outlined, size: 17, color: Color(0xFF94A3B8)),
                  ),
                ),
                const SizedBox(height: 14),

                // 4. Notes / Documents Submitted
                Text(
                  AppTranslations.pick(
                    dlgLang,
                    en: 'Notes / Documents Submitted',
                    mr: 'टिपा / सादर केलेली कागदपत्रे',
                    hi: 'टिप्पणी / जमा किए गए दस्तावेज़',
                  ),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration: desktopInputDecoration(
                    hintText: AppTranslations.pick(dlgLang, en: 'Any additional details...', mr: 'इतर कोणताही तपशील...', hi: 'कोई अतिरिक्त विवरण...'),
                  ),
                ),
                const SizedBox(height: 14),

                // 5. Benefit
                Text(
                  AppTranslations.pick(dlgLang, en: 'Benefit', mr: 'लाभ', hi: 'लाभ'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: benefitCtrl,
                  maxLines: 2,
                  decoration: desktopInputDecoration(
                    hintText: AppTranslations.pick(
                      dlgLang,
                      en: 'Details about benefit provided...',
                      mr: 'दिलेल्या लाभाचा तपशील...',
                      hi: 'प्रदान किए गए लाभ का विवरण...',
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 6. Rejection Reason
                Text(
                  AppTranslations.pick(dlgLang, en: 'Rejection Reason', mr: 'नाकारण्याचे कारण', hi: 'अस्वीकृति का कारण'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: rejectionReasonCtrl,
                  maxLines: 2,
                  decoration: desktopInputDecoration(
                    hintText: AppTranslations.pick(
                      dlgLang,
                      en: 'If rejected, provide reason...',
                      mr: 'नाकारल्यास कारण लिहा...',
                      hi: 'यदि अस्वीकृत हो, तो कारण लिखें...',
                    ),
                  ),
                ),

                if (selectedVoterId != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F9FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBAE6FD)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline_rounded, size: 17, color: Color(0xFF0284C7)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            AppTranslations.pick(
                              dlgLang,
                              en: 'Linked to Voter ID: $selectedVoterId',
                              mr: 'मतदार क्रमांक जोडला: $selectedVoterId',
                              hi: 'मतदाता आईडी से लिंक: $selectedVoterId',
                            ),
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF0369A1)),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setDlgState(() {
                              selectedVoterId = null;
                              nameCtrl.clear();
                              mobileCtrl.clear();
                              addressCtrl.clear();
                            });
                            applyDraft.notifyChanged();
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF0369A1),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            AppTranslations.pick(dlgLang, en: 'Remove', mr: 'काढा', hi: 'हटाएं'),
                            style: const TextStyle(fontSize: 12, decoration: TextDecoration.underline),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    ).whenComplete(() {
      applyAlive = false;
      applyDraft.dispose();
    });
  }

  void _openUpdateApplicationStatusDialog(SchemeApplicationModel app) {
    String selectedStatus = app.status;
    final benefitCtrl = TextEditingController(text: app.benefit ?? '');
    final reasonCtrl = TextEditingController(text: app.rejectionReason ?? '');
    final notesCtrl = TextEditingController(text: app.notes ?? '');

    final initialStatus = selectedStatus;
    final statusDraft = FormDraftBinding(
      draftKey: 'scheme_app_status_${app.id}',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'benefit': benefitCtrl,
        'reason': reasonCtrl,
        'notes': notesCtrl,
      },
      extraValues: () => {'status': selectedStatus},
      restoreExtra: (extra) {
        if (extra['status'] is String && extra['status'].toString().isNotEmpty) {
          selectedStatus = extra['status'].toString();
        }
      },
      hasExtraChanges: () => selectedStatus != initialStatus,
      resetExtra: () => selectedStatus = initialStatus,
    );
    statusDraft.attachAndRestore();
    var statusAlive = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          statusDraft.onChanged = () {
            if (statusAlive && ctx.mounted) setDlgState(() {});
          };
          final dlgLang = ref.read(appLanguageProvider);
          return DesktopModalDialog(
            title: AppTranslations.pick(
              dlgLang,
              en: 'Update Application Status',
              mr: 'अर्जाची स्थिती अद्यतनित करा',
              hi: 'आवेदन की स्थिति अपडेट करें',
            ),
            subtitle: app.applicantName,
            icon: Icons.edit_note_rounded,
            width: 480,
            onClose: () => Navigator.pop(ctx),
            actions: [
              DesktopModalDialog.cancelButton(ctx),
              const SizedBox(width: 12),
              DesktopModalDialog.primaryButton(
                text: AppTranslations.t('common.save', lang: dlgLang),
                onPressed: () async {
                  await ref.read(schemesRepoProvider).updateApplicationStatus(
                        app.id,
                        selectedStatus,
                        benefit: selectedStatus == 'Approved' && benefitCtrl.text.trim().isNotEmpty
                            ? benefitCtrl.text.trim()
                            : null,
                        rejectionReason: selectedStatus == 'Rejected' && reasonCtrl.text.trim().isNotEmpty
                            ? reasonCtrl.text.trim()
                            : null,
                        notes: notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
                      );
                  await statusDraft.markSubmitted();
                  if (ctx.mounted) Navigator.pop(ctx);
                  _loadSchemes();
                },
              ),
            ],
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DraftStatusBanner(
                  visible: statusDraft.hasDraft,
                  lang: dlgLang,
                  onClear: () => statusDraft.clearDraft(),
                ),
                Text(
                  AppTranslations.pick(dlgLang, en: 'Status', mr: 'स्थिती', hi: 'स्थिति'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                AppDropdown<String>(
                  value: selectedStatus,
                  height: 44,
                  backgroundColor: const Color(0xFFF8FAFC),
                  borderColor: const Color(0xFFE2E8F0),
                  items: ['Pending', 'Approved', 'Rejected']
                      .map((s) => DropdownMenuItem(value: s, child: Text(_localizedAppStatus(s, dlgLang))))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setDlgState(() => selectedStatus = val);
                      statusDraft.notifyChanged();
                    }
                  },
                ),
                if (selectedStatus == 'Approved') ...[
                  const SizedBox(height: 14),
                  Text(
                    AppTranslations.pick(dlgLang, en: 'Benefit Granted', mr: 'दिलेला लाभ', hi: 'प्रदान किया गया लाभ'),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: benefitCtrl,
                    decoration: desktopInputDecoration(
                      hintText: AppTranslations.pick(dlgLang, en: 'e.g. Rs. 15,000 subsidy', mr: 'उदा. रु. १५,००० अनुदान', hi: 'जैसे ₹15,000 सहायता'),
                    ),
                  ),
                ],
                if (selectedStatus == 'Rejected') ...[
                  const SizedBox(height: 14),
                  Text(
                    AppTranslations.pick(dlgLang, en: 'Rejection Reason', mr: 'नाकारण्याचे कारण', hi: 'अस्वीकृति का कारण'),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: reasonCtrl,
                    decoration: desktopInputDecoration(
                      hintText: AppTranslations.pick(dlgLang, en: 'Missing documents / ineligible...', mr: 'कागदपत्रे अपूर्ण / अपात्र...', hi: 'दस्तावेज़ अधूरे / अपात्र...'),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Text(
                  AppTranslations.pick(dlgLang, en: 'Notes', mr: 'टिपा', hi: 'टिप्पणी'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration: desktopInputDecoration(
                    hintText: AppTranslations.pick(dlgLang, en: 'Additional remarks...', mr: 'अतिरिक्त शेरा...', hi: 'अतिरिक्त टिप्पणी...'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ).whenComplete(() {
      statusAlive = false;
      statusDraft.dispose();
    });
  }

  void _confirmDeleteApplication(SchemeApplicationModel app) {
    final lang = ref.read(appLanguageProvider);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          AppTranslations.pick(lang, en: 'Delete Application', mr: 'अर्ज हटवा', hi: 'आवेदन हटाएं'),
        ),
        content: Text(
          AppTranslations.pick(
            lang,
            en: 'Are you sure you want to delete the application for ${app.applicantName}?',
            mr: '${app.applicantName} यांचा अर्ज हटवायचा आहे का?',
            hi: 'क्या आप ${app.applicantName} का आवेदन हटाना चाहते हैं?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppTranslations.t('common.cancel', lang: lang)),
          ),
          ElevatedButton(
            onPressed: () async {
              await ref.read(schemesRepoProvider).deleteApplication(app.id);
              if (ctx.mounted) Navigator.pop(ctx);
              _loadSchemes();
            },
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
            child: Text(AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'हटाएं')),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingGrid() {
    return const Center(
      child: Padding(padding: EdgeInsets.symmetric(vertical: 40), child: CircularProgressIndicator(strokeWidth: 2)),
    );
  }

  Widget _buildEmptyState(String lang) {
    final emptyMsg = lang == 'mr'
        ? 'कोणतीही शासकीय योजना आढळली नाही'
        : (lang == 'hi' ? 'कोई सरकारी योजना नहीं मिली' : 'No government schemes found');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40),
      alignment: Alignment.center,
      child: Column(
        children: [
          const Icon(Icons.inbox_outlined, size: 40, color: Color(0xFF94A3B8)),
          const SizedBox(height: 10),
          Text(emptyMsg, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF475569))),
        ],
      ),
    );
  }
}
