import '../../../../core/theme/app_colors.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/form_draft_service.dart';
import '../../../../core/services/realtime_sync_service.dart';
import '../../../../core/services/translation_service.dart';
import '../../../../core/services/ward_setup_service.dart';
import '../../../providers/language_provider.dart';
import '../../../providers/tenant_provider.dart';
import '../../../widgets/app_dropdown.dart';
import '../../common/desktop_modal_dialog.dart';
import '../../common/desktop_overview_card.dart';
import '../../common/desktop_responsive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../data/models/government_office_model.dart';
import '../../../../data/models/team_model.dart';
import '../../../../data/repositories/government_office_repository.dart';
import '../../../../data/repositories/team_repository.dart';
import '../../../screens/government_office/gov_office_report_generator.dart';
import '../../../widgets/app_load_more_footer.dart';
import '../../../widgets/app_required_fields_dialog.dart';
import '../../../widgets/draft_status_banner.dart';

class DesktopGovernmentOfficeView extends ConsumerStatefulWidget {
  const DesktopGovernmentOfficeView({super.key});

  @override
  ConsumerState<DesktopGovernmentOfficeView> createState() => _DesktopGovernmentOfficeViewState();
}

class _DesktopGovernmentOfficeViewState extends ConsumerState<DesktopGovernmentOfficeView>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['government_offices', 'staff'];

  @override
  void onRealtimeSync() => _fetchOffices(showLoading: false);
  bool _loading = true;
  String _activeTab = 'Offices'; // 'Offices' | 'Cooperative'
  List<GovernmentOfficeModel> _offices = [];
  List<TeamMemberModel> _employees = [];
  String _searchTerm = '';
  int _displayedLimit = 20;

  List<GovernmentOfficeModel> get _visibleOffices =>
      _filteredOffices.take(_displayedLimit).toList();

  List<TeamMemberModel> get _visibleEmployees =>
      _filteredEmployees.take(_displayedLimit).toList();

  @override
  void initState() {
    super.initState();
    _fetchOffices();
  }

  Future<void> _fetchOffices({bool showLoading = true}) async {
    if (showLoading) setState(() => _loading = true);
    try {
      final officeRepo = ref.read(governmentOfficeRepoProvider);
      final teamRepo = ref.read(teamRepoProvider);
      final offices = await officeRepo.getOffices();
      final employees = await teamRepo.getTeamMembers(category: 'Cooperative');
      if (mounted) {
        setState(() {
          _offices = offices;
          _employees = employees;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _offices = [];
          _employees = [];
          _loading = false;
        });
      }
    }
  }

  List<TeamMemberModel> get _filteredEmployees {
    final q = AppTranslations.normalizeAsciiDigits(_searchTerm.trim()).toLowerCase();
    return _employees.where((e) {
      return q.isEmpty ||
          e.name.toLowerCase().contains(q) ||
          (e.nameMarathi?.toLowerCase().contains(q) ?? false) ||
          e.role.toLowerCase().contains(q) ||
          (e.area?.toLowerCase().contains(q) ?? false) ||
          (e.societyName?.toLowerCase().contains(q) ?? false) ||
          AppTranslations.normalizeAsciiDigits(e.mobile).toLowerCase().contains(q);
    }).toList();
  }

  List<GovernmentOfficeModel> get _filteredOffices {
    final q = AppTranslations.normalizeAsciiDigits(_searchTerm.trim()).toLowerCase();
    return _offices.where((o) {
      final matchesSearch = q.isEmpty ||
          o.name.toLowerCase().contains(q) ||
          o.officerName.toLowerCase().contains(q) ||
          o.area.toLowerCase().contains(q) ||
          o.category.toLowerCase().contains(q) ||
          AppTranslations.normalizeAsciiDigits(o.contactNumber).toLowerCase().contains(q);

      return matchesSearch;
    }).toList();
  }

  String? _knownCategoryLabel(String category, String lang) {
    switch (category.trim().toLowerCase()) {
      case 'municipal pmc':
        return AppTranslations.pick(
          lang,
          en: 'Municipal Corporation (PMC)',
          mr: 'महानगरपालिका (PMC)',
          hi: 'नगर निगम (PMC)',
        );
      case 'police':
        return AppTranslations.pick(lang, en: 'Police Station', mr: 'पोलीस स्टेशन', hi: 'पुलिस स्टेशन');
      case 'msedcl electricity':
        return AppTranslations.pick(
          lang,
          en: 'MSEDCL Electricity',
          mr: 'महावितरण (वीज विभाग)',
          hi: 'महावितरण (बिजली विभाग)',
        );
      case 'water supply':
        return AppTranslations.pick(
          lang,
          en: 'Water Supply Department',
          mr: 'पाणी पुरवठा विभाग',
          hi: 'जल आपूर्ति विभाग',
        );
      case 'health & hospital':
        return AppTranslations.pick(
          lang,
          en: 'Health & Hospital',
          mr: 'आरोग्य व रुग्णालय',
          hi: 'स्वास्थ्य एवं अस्पताल',
        );
      case 'fire & disaster':
        return AppTranslations.pick(
          lang,
          en: 'Fire & Disaster Response',
          mr: 'अग्निशमन व आपत्ती व्यवस्थापन',
          hi: 'अग्निशमन एवं आपदा प्रबंधन',
        );
      case 'revenue & post':
        return AppTranslations.pick(
          lang,
          en: 'Revenue & Post',
          mr: 'महसूल व टपाल',
          hi: 'राजस्व एवं डाक',
        );
      default:
        return null;
    }
  }

  void _showAddOfficeModal() {
    final nameController = TextEditingController();
    final addressController = TextEditingController();
    final officerController = TextEditingController();
    final contactController = TextEditingController();
    final areaController = TextEditingController();
    final depts = ref.read(wardSetupProvider).officeDepartments;
    String selectedDepartment = depts.isNotEmpty ? depts.first : 'Municipal PMC';
    final initialDepartment = selectedDepartment;
    bool isSaving = false;

    final draft = FormDraftBinding(
      draftKey: 'gov_office_form',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'name': nameController,
        'address': addressController,
        'officer': officerController,
        'contact': contactController,
        'area': areaController,
      },
      extraValues: () => {'department': selectedDepartment},
      restoreExtra: (data) {
        if (data['department'] is String && (data['department'] as String).isNotEmpty) {
          selectedDepartment = data['department'] as String;
        }
      },
      hasExtraChanges: () => selectedDepartment != initialDepartment,
      resetExtra: () {
        selectedDepartment = initialDepartment;
      },
    );
    draft.attachAndRestore();
    var modalAlive = true;

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => ValueListenableBuilder<String>(
        valueListenable: appLanguageValueNotifier,
        builder: (ctx, lang, _) => StatefulBuilder(
          builder: (ctx, setModalState) {
            draft.onChanged = () {
              if (modalAlive && ctx.mounted) setModalState(() {});
            };
            return DesktopModalDialog(
              title: AppTranslations.pick(
                lang,
                en: 'Add Government Office',
                mr: 'शासकीय कार्यालय जोडा',
                hi: 'सरकारी कार्यालय जोड़ें',
              ),
              subtitle: AppTranslations.pick(
                lang,
                en: 'Directory of public and civic administrative offices',
                mr: 'सार्वजनिक आणि नागरी प्रशासकीय कार्यालयांची निर्देशिका',
                hi: 'सार्वजनिक और नागरिक प्रशासनिक कार्यालयों की निर्देशिका',
              ),
              icon: Icons.account_balance_rounded,
              width: 600,
              onClose: () => Navigator.pop(ctx),
              actions: [
                DesktopModalDialog.cancelButton(ctx),
                const SizedBox(width: 12),
                DesktopModalDialog.primaryButton(
                  text: isSaving
                      ? AppTranslations.pick(lang, en: 'Saving...', mr: 'जतन होत आहे...', hi: 'सहेजा जा रहा है...')
                      : AppTranslations.pick(lang, en: 'Save Office', mr: 'कार्यालय जतन करा', hi: 'कार्यालय सहेजें'),
                  onPressed: isSaving
                      ? () {}
                      : () async {
                          final name = nameController.text.trim();
                          final address = addressController.text.trim();
                          final officer = officerController.text.trim();
                          final normalizedContact = AppTranslations.normalizeAsciiDigits(
                            contactController.text.trim(),
                          );
                          final area = areaController.text.trim();

                          final ok = await validateAndShowRequiredPopup(
                            ctx,
                            lang: lang,
                            fields: [
                              RequiredFieldCheck(
                                AppTranslations.pick(lang, en: 'Office Name', mr: 'कार्यालयाचे नाव', hi: 'कार्यालय का नाम'),
                                name.isEmpty,
                              ),
                              RequiredFieldCheck(
                                AppTranslations.pick(lang, en: 'Address', mr: 'पत्ता', hi: 'पता'),
                                address.isEmpty,
                              ),
                              RequiredFieldCheck(
                                AppTranslations.pick(lang, en: 'Officer In-Charge', mr: 'प्रमुख अधिकारी', hi: 'प्रभारी अधिकारी'),
                                officer.isEmpty,
                              ),
                              RequiredFieldCheck(
                                AppTranslations.pick(lang, en: 'Contact Number', mr: 'संपर्क क्रमांक', hi: 'संपर्क नंबर'),
                                normalizedContact.isEmpty,
                              ),
                              RequiredFieldCheck(
                                AppTranslations.pick(lang, en: 'Location / Area', mr: 'परिसर / भाग', hi: 'स्थान / क्षेत्र'),
                                area.isEmpty,
                              ),
                            ],
                          );
                          if (!ok) return;

                          setModalState(() => isSaving = true);
                          try {
                            final newOffice = GovernmentOfficeModel(
                              id: '',
                              name: name,
                              officerName: officer,
                              contactNumber: normalizedContact,
                              address: address,
                              area: area,
                              category: selectedDepartment,
                              createdAt: DateTime.now().toIso8601String(),
                            );

                            final repo = ref.read(governmentOfficeRepoProvider);
                            await repo.addOffice(newOffice);
                            await draft.markSubmitted();
                            if (ctx.mounted) Navigator.pop(ctx);
                            await _fetchOffices();
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    AppTranslations.pick(
                                      lang,
                                      en: 'Office added successfully!',
                                      mr: 'सरकारी कार्यालय यशस्वीरित्या जोडले गेले!',
                                      hi: 'सरकारी कार्यालय सफलतापूर्वक जोड़ा गया!',
                                    ),
                                  ),
                                  backgroundColor: const Color(0xFF0284C7),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          } catch (e) {
                            if (ctx.mounted) setModalState(() => isSaving = false);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Failed to save office: $e'),
                                  backgroundColor: const Color(0xFFDC2626),
                                  behavior: SnackBarBehavior.floating,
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
                    lang: lang,
                    onClear: () => draft.clearDraft(),
                  ),
                  if (draft.hasDraft) const SizedBox(height: 12),
                  // Office Name
                  Text(
                    AppTranslations.pick(lang, en: 'Office Name *', mr: 'कार्यालयाचे नाव *', hi: 'कार्यालय का नाम *'),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: nameController,
                    decoration: InputDecoration(
                      hintText: AppTranslations.pick(
                        lang,
                        en: 'e.g. Municipal Ward Office A',
                        mr: 'उदा. महानगरपालिका प्रभाग कार्यालय अ',
                        hi: 'जैसे नगर निगम वार्ड कार्यालय ए',
                      ),
                      hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                      focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10)), borderSide: BorderSide(color: AppColors.brand600, width: 1.5)),
                      fillColor: const Color(0xFFF8FAFC),
                      filled: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Address
                  Text(
                    AppTranslations.pick(lang, en: 'Address *', mr: 'पत्ता *', hi: 'पता *'),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: addressController,
                    maxLines: 2,
                    decoration: InputDecoration(
                      hintText: AppTranslations.pick(
                        lang,
                        en: 'Full office address...',
                        mr: 'कार्यालयाचा पूर्ण पत्ता...',
                        hi: 'कार्यालय का पूरा पता...',
                      ),
                      hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                      focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10)), borderSide: BorderSide(color: AppColors.brand600, width: 1.5)),
                      fillColor: const Color(0xFFF8FAFC),
                      filled: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Officer Name & Contact
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Officer In-Charge *',
                                mr: 'प्रमुख अधिकारी *',
                                hi: 'प्रभारी अधिकारी *',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: officerController,
                              decoration: InputDecoration(
                                hintText: AppTranslations.pick(
                                  lang,
                                  en: 'e.g. Mr. Deshmukh',
                                  mr: 'उदा. श्री. देशमुख',
                                  hi: 'जैसे श्री देशमुख',
                                ),
                                hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                                focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10)), borderSide: BorderSide(color: AppColors.brand600, width: 1.5)),
                                fillColor: const Color(0xFFF8FAFC),
                                filled: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Contact Number *',
                                mr: 'संपर्क क्रमांक *',
                                hi: 'संपर्क नंबर *',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: contactController,
                              keyboardType: TextInputType.phone,
                              decoration: InputDecoration(
                                hintText: AppTranslations.pick(
                                  lang,
                                  en: 'e.g. 020-25501000',
                                  mr: 'उदा. ०२०-२५५०१०००',
                                  hi: 'जैसे ०२०-२५५०१०००',
                                ),
                                hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                                focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10)), borderSide: BorderSide(color: AppColors.brand600, width: 1.5)),
                                fillColor: const Color(0xFFF8FAFC),
                                filled: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Location / Area
                  Text(
                    AppTranslations.pick(lang, en: 'Department / Category', mr: 'विभाग / श्रेणी', hi: 'विभाग / श्रेणी'),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 6),
                  AppDropdown<String>(
                    value: selectedDepartment,
                    height: 44,
                    backgroundColor: const Color(0xFFF8FAFC),
                    borderColor: const Color(0xFFE2E8F0),
                    items: {
                      ...ref.watch(wardSetupProvider).officeDepartments,
                      'Municipal PMC',
                      'Police',
                      'MSEDCL Electricity',
                      'Water Supply',
                      'Health & Hospital',
                      'Fire & Disaster',
                      'Revenue & Post',
                      selectedDepartment,
                    }.where((e) => e.trim().isNotEmpty).map((dept) {
                      final known = _knownCategoryLabel(dept, lang);
                      return DropdownMenuItem(value: dept, child: Text(known ?? dept));
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setModalState(() => selectedDepartment = val);
                        draft.notifyChanged();
                      }
                    },
                  ),
                  const SizedBox(height: 16),

                  Text(
                    AppTranslations.pick(lang, en: 'Location / Area *', mr: 'परिसर / भाग *', hi: 'स्थान / क्षेत्र *'),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: areaController,
                    decoration: InputDecoration(
                      hintText: AppTranslations.pick(
                        lang,
                        en: 'e.g. Ward 12, Kothrud',
                        mr: 'उदा. प्रभाग १२, कोथरूड',
                        hi: 'जैसे वार्ड १२, कोथरूड',
                      ),
                      hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                      focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10)), borderSide: BorderSide(color: AppColors.brand600, width: 1.5)),
                      fillColor: const Color(0xFFF8FAFC),
                      filled: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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

  void _showDeleteConfirm(GovernmentOfficeModel item) {
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => ValueListenableBuilder<String>(
        valueListenable: appLanguageValueNotifier,
        builder: (ctx, lang, _) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(AppTranslations.pick(lang, en: 'Delete Office', mr: 'कार्यालय हटवा', hi: 'कार्यालय हटाएं')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppTranslations.pick(
                  lang,
                  en: 'Are you sure you want to delete this office?',
                  mr: 'तुम्हाला खात्री आहे की तुम्ही हे कार्यालय हटवू इच्छिता?',
                  hi: 'क्या आप वाकई इस कार्यालय को हटाना चाहते हैं?',
                ),
              ),
              const SizedBox(height: 6),
              AppTranslatedText(
                item.name,
                targetLanguage: lang,
                style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(AppTranslations.pick(lang, en: 'Cancel', mr: 'रद्द करा', hi: 'रद्द करें')),
            ),
            ElevatedButton(
              onPressed: () async {
                final repo = ref.read(governmentOfficeRepoProvider);
                await repo.deleteOffice(item.id);
                if (ctx.mounted) Navigator.pop(ctx);
                _fetchOffices();
              },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
              child: Text(
                AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'हटाएं'),
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(desktopLanguageProvider);
    final isOffices = _activeTab == 'Offices';
    final filteredCount = isOffices ? _filteredOffices.length : _filteredEmployees.length;
    final visibleOffices = _visibleOffices;
    final visibleEmployees = _visibleEmployees;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          _buildHeader(lang),
          const SizedBox(height: 18),

          DesktopOverviewCard(
            title: isOffices
                ? AppTranslations.pick(
                    lang,
                    en: 'Government Offices Overview',
                    mr: 'शासकीय कार्यालये आढावा',
                    hi: 'सरकारी कार्यालय अवलोकन',
                  )
                : AppTranslations.pick(
                    lang,
                    en: 'Government Employees Overview',
                    mr: 'शासकीय कर्मचारी आढावा',
                    hi: 'सरकारी कर्मचारी अवलोकन',
                  ),
            count: filteredCount,
            lang: lang,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Two Options: Government Offices & Government Employees
                _buildTabBar(lang),
                const SizedBox(height: 18),

                // Search Bar
                _buildSearchBar(lang),
                const SizedBox(height: 24),

                // Content Grid
                if (_loading)
                  _buildLoadingGrid()
                else if (isOffices)
                  _buildOfficeGrid(visibleOffices, lang)
                else
                  _buildEmployeeGrid(visibleEmployees, lang),

                if (!_loading && filteredCount > 0)
                  AppLoadMoreFooter(
                    currentCount: isOffices ? visibleOffices.length : visibleEmployees.length,
                    totalCount: filteredCount,
                    pageSize: 20,
                    onLoadMore: () {
                      setState(() => _displayedLimit += 20);
                    },
                    label: isOffices ? 'offices' : 'employees',
                    isMarathi: lang == 'mr',
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar(String lang) {
    final tabs = [
      {
        'key': 'Offices',
        'label': AppTranslations.pick(
          lang,
          en: 'Government Offices',
          mr: 'शासकीय कार्यालये',
          hi: 'सरकारी कार्यालय',
        ),
        'icon': Icons.account_balance_outlined,
      },
      {
        'key': 'Cooperative',
        'label': AppTranslations.pick(
          lang,
          en: 'Government Employees',
          mr: 'शासकीय कर्मचारी',
          hi: 'सरकारी कर्मचारी',
        ),
        'icon': Icons.badge_outlined,
      },
    ];

    return Row(
      children: tabs.map((t) {
        final key = t['key'] as String;
        final label = t['label'] as String;
        final icon = t['icon'] as IconData;
        final isSelected = _activeTab == key;

        return Padding(
          padding: const EdgeInsets.only(right: 10),
          child: InkWell(
            onTap: () {
              setState(() {
                _activeTab = key;
                _displayedLimit = 20;
              });
            },
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: isSelected ? const Color(0xFF0284C7) : Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isSelected ? const Color(0xFF0284C7) : const Color(0xFFE2E8F0),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 16,
                    color: isSelected ? Colors.white : const Color(0xFF64748B),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isSelected ? Colors.white : const Color(0xFF334155),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  void _showAddEmployeeModal({TeamMemberModel? editingMember}) {
    final nameController = TextEditingController(text: editingMember?.name ?? '');
    final mobileController = TextEditingController(
      text: editingMember != null ? editingMember.localMobileDigits : '',
    );
    final roleController = TextEditingController(text: editingMember?.role ?? '');
    final areaController = TextEditingController(text: editingMember?.area ?? '');
    final keywordsController = TextEditingController(
      text: editingMember?.keywords.join(', ') ?? '',
    );
    bool isSaving = false;

    final draft = FormDraftBinding(
      draftKey: editingMember != null ? 'gov_staff_edit_${editingMember.id}' : 'gov_staff_form',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'name': nameController,
        'mobile': mobileController,
        'role': roleController,
        'area': areaController,
        'keywords': keywordsController,
      },
    );
    draft.attachAndRestore();
    var modalAlive = true;

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => ValueListenableBuilder<String>(
        valueListenable: appLanguageValueNotifier,
        builder: (ctx, lang, _) => StatefulBuilder(
          builder: (ctx, setModalState) {
            draft.onChanged = () {
              if (modalAlive && ctx.mounted) setModalState(() {});
            };
            return DesktopModalDialog(
              title: editingMember != null
                  ? AppTranslations.pick(
                      lang,
                      en: 'Edit Cooperative Worker',
                      mr: 'सहकार कर्मचारी संपादित करा',
                      hi: 'सहकार कर्मचारी संपादित करें',
                    )
                  : AppTranslations.pick(
                      lang,
                      en: 'Add Cooperative Worker',
                      mr: 'सहकार कर्मचारी जोडा',
                      hi: 'सहकार कर्मचारी जोड़ें',
                    ),
              subtitle: AppTranslations.pick(
                lang,
                en: 'Cooperative / municipal staff contact and work keywords',
                mr: 'शासकीय / सहकार कर्मचाऱ्यांची संपर्क माहिती आणि कामाचे कीवर्ड',
                hi: 'सरकारी / सहकार कर्मचारी की संपर्क जानकारी और कार्य कीवर्ड',
              ),
              icon: Icons.badge_outlined,
              width: 560,
              onClose: () => Navigator.pop(ctx),
              actions: [
                DesktopModalDialog.cancelButton(ctx),
                const SizedBox(width: 12),
                DesktopModalDialog.primaryButton(
                  text: isSaving
                      ? AppTranslations.pick(lang, en: 'Saving...', mr: 'जतन होत आहे...', hi: 'सहेजा जा रहा है...')
                      : editingMember != null
                          ? AppTranslations.pick(lang, en: 'Update', mr: 'अपडेट करा', hi: 'अपडेट करें')
                          : AppTranslations.pick(lang, en: 'Save', mr: 'जतन करा', hi: 'सहेजें'),
                  onPressed: isSaving
                      ? () {}
                      : () async {
                          final name = nameController.text.trim();
                          final role = roleController.text.trim();
                          final cleanMobile = AppTranslations.normalizeAsciiDigits(
                            mobileController.text.trim(),
                          ).replaceAll(RegExp(r'[^0-9]'), '');
                          final normalizedMobile = cleanMobile.length > 10 && cleanMobile.startsWith('91')
                              ? cleanMobile.substring(cleanMobile.length - 10)
                              : cleanMobile;

                          final ok = await validateAndShowRequiredPopup(
                            ctx,
                            lang: lang,
                            fields: [
                              RequiredFieldCheck(
                                AppTranslations.pick(lang, en: 'Name', mr: 'नाव', hi: 'नाम'),
                                name.isEmpty,
                              ),
                              RequiredFieldCheck(
                                AppTranslations.pick(lang, en: 'Mobile Number', mr: 'मोबाईल क्रमांक', hi: 'मोबाइल नंबर'),
                                normalizedMobile.length != 10,
                                detail: normalizedMobile.isEmpty
                                    ? null
                                    : AppTranslations.pick(lang, en: '10 digits required', mr: '१० अंकी आवश्यक', hi: '१० अंक आवश्यक'),
                              ),
                              RequiredFieldCheck(
                                AppTranslations.pick(lang, en: 'Role / Designation', mr: 'पद / भूमिका', hi: 'पद / भूमिका'),
                                role.isEmpty,
                              ),
                            ],
                          );
                          if (!ok) return;

                          final keywordsList = keywordsController.text
                              .split(',')
                              .map((k) => k.trim())
                              .where((k) => k.isNotEmpty)
                              .toList();

                          setModalState(() => isSaving = true);
                          try {
                            final teamRepo = ref.read(teamRepoProvider);
                            final fullMobile = '+91$normalizedMobile';
                            if (editingMember != null) {
                              await teamRepo.updateCooperativeStaff(
                                id: editingMember.id,
                                name: name,
                                mobile: fullMobile,
                                role: role,
                                area: areaController.text.trim(),
                                keywords: keywordsList,
                              );
                            } else {
                              await teamRepo.addCooperativeStaff(
                                name: name,
                                mobile: fullMobile,
                                role: role,
                                area: areaController.text.trim(),
                                keywords: keywordsList,
                              );
                            }
                            await draft.markSubmitted();
                            if (ctx.mounted) Navigator.pop(ctx);
                            await _fetchOffices();
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    editingMember != null
                                        ? AppTranslations.pick(
                                            lang,
                                            en: 'Worker updated successfully!',
                                            mr: 'कर्मचारी माहिती अद्यतनित केली!',
                                            hi: 'कर्मचारी जानकारी अपडेट की गई!',
                                          )
                                        : AppTranslations.pick(
                                            lang,
                                            en: 'Worker added successfully!',
                                            mr: 'कर्मचारी यशस्वीरित्या जोडला गेला!',
                                            hi: 'कर्मचारी सफलतापूर्वक जोड़ा गया!',
                                          ),
                                  ),
                                  backgroundColor: const Color(0xFF0284C7),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          } catch (e) {
                            if (ctx.mounted) setModalState(() => isSaving = false);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Failed to save worker: $e'),
                                  backgroundColor: const Color(0xFFDC2626),
                                  behavior: SnackBarBehavior.floating,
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
                    lang: lang,
                    onClear: () => draft.clearDraft(),
                  ),
                  if (draft.hasDraft) const SizedBox(height: 12),
                  Text(
                    AppTranslations.pick(lang, en: 'Name *', mr: 'नाव *', hi: 'नाम *'),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: nameController,
                    decoration: InputDecoration(
                      hintText: AppTranslations.pick(lang, en: 'e.g. Ramesh Patil', mr: 'उदा. रमेश पाटील', hi: 'जैसे रमेश पाटिल'),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(lang, en: 'Mobile Number *', mr: 'मोबाईल क्रमांक *', hi: 'मोबाइल नंबर *'),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Container(
                                  height: 48,
                                  padding: const EdgeInsets.symmetric(horizontal: 10),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    border: Border.all(color: AppColors.slate200),
                                    borderRadius: const BorderRadius.horizontal(left: Radius.circular(10)),
                                  ),
                                  child: Text(
                                    '+${AppTranslations.formatDigits("91", lang)}',
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                  ),
                                ),
                                Expanded(
                                  child: TextField(
                                    controller: mobileController,
                                    keyboardType: TextInputType.phone,
                                    maxLength: 10,
                                    decoration: InputDecoration(
                                      counterText: '',
                                      hintText: AppTranslations.formatDigits('9876543210', lang),
                                      filled: true,
                                      fillColor: const Color(0xFFF8FAFC),
                                      border: const OutlineInputBorder(
                                        borderRadius: BorderRadius.horizontal(right: Radius.circular(10)),
                                        borderSide: BorderSide(color: AppColors.slate200),
                                      ),
                                      enabledBorder: const OutlineInputBorder(
                                        borderRadius: BorderRadius.horizontal(right: Radius.circular(10)),
                                        borderSide: BorderSide(color: AppColors.slate200),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(lang, en: 'Role / Designation *', mr: 'पद / भूमिका *', hi: 'पद / भूमिका *'),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: roleController,
                              decoration: InputDecoration(
                                hintText: AppTranslations.pick(lang, en: 'e.g. Junior Engineer', mr: 'उदा. कनिष्ठ अभियंता', hi: 'जैसे कनिष्ठ अभियंता'),
                                filled: true,
                                fillColor: const Color(0xFFF8FAFC),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(lang, en: 'Area', mr: 'परिसर / क्षेत्र', hi: 'क्षेत्र'),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: areaController,
                              decoration: InputDecoration(
                                hintText: AppTranslations.pick(lang, en: 'e.g. Shaniwar Peth', mr: 'उदा. शनिवार पेठ', hi: 'जैसे शनिवार पेठ'),
                                filled: true,
                                fillColor: const Color(0xFFF8FAFC),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(lang, en: 'Keywords (Optional)', mr: 'कीवर्ड (पर्यायी)', hi: 'कीवर्ड (वैकल्पिक)'),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: keywordsController,
                              decoration: InputDecoration(
                                hintText: AppTranslations.pick(lang, en: 'e.g. plumber, water', mr: 'उदा. पाणी, वीज', hi: 'जैसे पानी, बिजली'),
                                filled: true,
                                fillColor: const Color(0xFFF8FAFC),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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

  Widget _buildEmployeeGrid(List<TeamMemberModel> items, String lang) {
    if (items.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(48),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          children: [
            const Icon(Icons.badge_outlined, size: 48, color: Color(0xFFCBD5E1)),
            const SizedBox(height: 12),
            Text(
              AppTranslations.pick(
                lang,
                en: 'No government employees found',
                mr: 'कोणतेही शासकीय कर्मचारी आढळले नाहीत',
                hi: 'कोई सरकारी कर्मचारी नहीं मिला',
              ),
              style: const TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w500),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = DesktopResponsive.adaptiveGridColumns(
          constraints.maxWidth,
          targetCardWidth: 280,
          spacing: 20,
          minColumns: 2,
          maxColumns: 7,
        );

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 20,
            mainAxisSpacing: 20,
            mainAxisExtent: 230,
          ),
          itemBuilder: (context, index) {
            final emp = items[index];
            return Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: const [BoxShadow(color: Color(0x04000000), blurRadius: 4, offset: Offset(0, 1))],
              ),
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0F9FF),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0xFFBAE6FD)),
                          ),
                          child: Text(
                            emp.societyName?.isNotEmpty == true
                                ? emp.societyName!
                                : AppTranslations.pick(lang, en: 'Govt. Employee', mr: 'शासकीय कर्मचारी', hi: 'सरकारी कर्मचारी'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0369A1)),
                          ),
                        ),
                      ),
                      if (emp.area != null && emp.area!.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(4)),
                          child: Text(
                            AppTranslations.getAreaName(emp.area!, lang),
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  AppTranslatedText(
                    emp.displayNameFor(lang),
                    targetLanguage: lang,
                    isName: true,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                  ),
                  const SizedBox(height: 4),
                  AppTranslatedText(
                    emp.role,
                    targetLanguage: lang,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                  ),
                  const Spacer(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      InkWell(
                        onTap: () => launchUrl(Uri.parse('tel:${emp.mobile}')),
                        child: Row(
                          children: [
                            const Icon(Icons.phone_outlined, size: 15, color: Color(0xFF0284C7)),
                            const SizedBox(width: 6),
                            Text(
                              AppTranslations.formatDigits(emp.mobile, lang),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0284C7)),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 18, color: Color(0xFF0284C7)),
                            tooltip: AppTranslations.pick(lang, en: 'Edit', mr: 'संपादित करा', hi: 'संपादित करें'),
                            onPressed: () => _showAddEmployeeModal(editingMember: emp),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, size: 18, color: Color(0xFFEF4444)),
                            tooltip: AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'हटाएं'),
                            onPressed: () async {
                              try {
                                await ref.read(teamRepoProvider).deleteTeamMember(emp.id);
                                await _fetchOffices();
                              } catch (e) {
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Failed to delete worker: $e'),
                                      backgroundColor: const Color(0xFFDC2626),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                }
                              }
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildHeader(String lang) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.account_balance_outlined, size: 26, color: Color(0xFF0369A1)),
                const SizedBox(width: 10),
                Text(
                  AppTranslations.pick(
                    lang,
                    en: 'Government Offices',
                    mr: 'शासकीय कार्यालये',
                    hi: 'सरकारी कार्यालय',
                  ),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              AppTranslations.pick(
                lang,
                en: 'Government departments, officers in-charge and emergency contact numbers',
                mr: 'शासकीय विभाग, प्रभारी अधिकारी आणि तातडीचे संपर्क क्रमांक',
                hi: 'सरकारी विभाग, प्रभारी अधिकारी और आपातकालीन संपर्क नंबर',
              ),
              style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
            ),
          ],
        ),

        // Actions
        Row(
          children: [
            // Download Report
            OutlinedButton.icon(
              onPressed: () {
                GovOfficeReportGenerator.generateAndPrintOfficeReport(
                  context: context,
                  offices: _filteredOffices,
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
            const SizedBox(width: 12),

            // Add Office (ns-btn-primary matching GovtOffices.tsx)
            ElevatedButton(
              onPressed: _activeTab == 'Offices' ? _showAddOfficeModal : _showAddEmployeeModal,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7), // bg-brand-600
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), // rounded-xl
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.add, size: 16, color: Colors.white), // Plus w-4 h-4
                  const SizedBox(width: 8), // gap-2
                  Text(
                    _activeTab == 'Offices'
                        ? AppTranslations.pick(lang, en: 'Add Office', mr: 'कार्यालय जोडा', hi: 'कार्यालय जोड़ें')
                        : AppTranslations.pick(lang, en: 'Add Employee', mr: 'कर्मचारी जोडा', hi: 'कर्मचारी जोड़ें'),
                    style: const TextStyle(
                      fontSize: 14, // text-sm
                      fontWeight: FontWeight.w600, // font-semibold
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

  Widget _buildSearchBar(String lang) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: TextField(
        onChanged: (val) => setState(() {
          _searchTerm = val;
          _displayedLimit = 20;
        }),
        decoration: InputDecoration(
          hintText: AppTranslations.pick(
            lang,
            en: 'Search office by name, department, officer or area...',
            mr: 'नाव, विभाग, अधिकारी किंवा परिसरानुसार कार्यालय शोधा...',
            hi: 'नाम, विभाग, अधिकारी या क्षेत्र के अनुसार कार्यालय खोजें...',
          ),
          hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
          prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF94A3B8)),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          suffixIcon: _searchTerm.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear, size: 16),
                  tooltip: AppTranslations.pick(lang, en: 'Clear', mr: 'साफ करा', hi: 'साफ़ करें'),
                  onPressed: () => setState(() => _searchTerm = ''),
                )
              : null,
        ),
      ),
    );
  }

  Widget _buildOfficeGrid(List<GovernmentOfficeModel> items, String lang) {
    if (items.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(48),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          children: [
            const Icon(Icons.business_outlined, size: 48, color: Color(0xFFCBD5E1)),
            const SizedBox(height: 12),
            Text(
              AppTranslations.pick(
                lang,
                en: 'No offices found',
                mr: 'कोणतेही कार्यालय आढळले नाही',
                hi: 'कोई कार्यालय नहीं मिला',
              ),
              style: const TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w500),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = DesktopResponsive.adaptiveGridColumns(
          constraints.maxWidth,
          targetCardWidth: 280,
          spacing: 20,
          minColumns: 2,
          maxColumns: 7,
        );

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 20,
            mainAxisSpacing: 20,
            mainAxisExtent: 280,
          ),
          itemBuilder: (context, index) {
            final item = items[index];
            final knownCat = _knownCategoryLabel(item.category, lang);
            final catStyle = TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0369A1),
            );
            final isDefaultOfficer =
                item.officerName.trim().toLowerCase() == 'officer in-charge';

            return Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: const [BoxShadow(color: Color(0x04000000), blurRadius: 4, offset: Offset(0, 1))],
              ),
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top Row: Category badge & Area
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: item.isEmergency ? const Color(0xFFE0F2FE) : const Color(0xFFF0F9FF),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0xFFBAE6FD)),
                          ),
                          child: knownCat != null
                              ? Text(knownCat, maxLines: 1, overflow: TextOverflow.ellipsis, style: catStyle)
                              : AppTranslatedText(item.category, targetLanguage: lang, maxLines: 1, overflow: TextOverflow.ellipsis, style: catStyle),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(4)),
                        child: AppTranslatedText(
                          AppTranslations.getAreaName(item.area, lang),
                          targetLanguage: lang,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Office Name
                  AppTranslatedText(
                    item.name,
                    targetLanguage: lang,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A), height: 1.3),
                  ),
                  const SizedBox(height: 12),

                  // Officer In-Charge
                  Row(
                    children: [
                      const Icon(Icons.person_outline, size: 14, color: Color(0xFF64748B)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: isDefaultOfficer
                            ? Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'Officer In-Charge',
                                  mr: 'प्रभारी अधिकारी',
                                  hi: 'प्रभारी अधिकारी',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              )
                            : AppTranslatedText(
                                item.officerName,
                                isName: true,
                                targetLanguage: lang,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // Address
                  Row(
                    children: [
                      const Icon(Icons.location_on_outlined, size: 14, color: Color(0xFF94A3B8)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: AppTranslatedText(
                          item.address,
                          targetLanguage: lang,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),

                  // Bottom Action: Call button & Delete
                  Container(
                    padding: const EdgeInsets.only(top: 10),
                    decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: Color(0xFFF1F5F9))),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        InkWell(
                          onTap: () async {
                            final asciiPhone = AppTranslations.normalizeAsciiDigits(item.contactNumber);
                            final uri = Uri.parse('tel:$asciiPhone');
                            if (await canLaunchUrl(uri)) {
                              await launchUrl(uri);
                            }
                          },
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0F9FF),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFFBAE6FD)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.phone, size: 13, color: Color(0xFF0284C7)),
                                const SizedBox(width: 6),
                                Text(
                                  AppTranslations.formatDigits(item.contactNumber, lang),
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0369A1)),
                                ),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, size: 18, color: Color(0xFFDC2626)),
                          onPressed: () => _showDeleteConfirm(item),
                          tooltip: AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'हटाएं'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildLoadingGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = DesktopResponsive.adaptiveGridColumns(
          constraints.maxWidth,
          targetCardWidth: 280,
          spacing: 20,
          minColumns: 2,
          maxColumns: 7,
        );
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 6,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 20,
            mainAxisSpacing: 20,
            mainAxisExtent: 260,
          ),
          itemBuilder: (_, __) => Container(
            decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(20)),
          ),
        );
      },
    );
  }
}
