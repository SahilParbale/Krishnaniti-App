import 'dart:async';
import 'package:flutter/material.dart';
import 'package:nagarsevak_mobile/core/services/form_draft_service.dart';
import 'package:nagarsevak_mobile/presentation/providers/tenant_provider.dart';
import 'package:nagarsevak_mobile/presentation/widgets/draft_status_banner.dart';
import 'package:flutter/services.dart';
import '../../common/desktop_overview_card.dart';
import '../../common/desktop_responsive.dart';
import '../../../../core/services/ward_setup_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/realtime_sync_service.dart';
import '../../../../core/services/translation_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/social_organization_model.dart';
import '../../../../data/repositories/social_organization_repository.dart';
import '../../../providers/language_provider.dart';
import '../../../screens/social_organizations/social_org_detail_screen.dart';
import '../../../screens/social_organizations/social_org_report_generator.dart';
import '../../../widgets/app_dropdown.dart';
import '../../../widgets/app_load_more_footer.dart';
import '../../../widgets/app_required_fields_dialog.dart';
import '../../common/desktop_modal_dialog.dart';
import 'package:url_launcher/url_launcher.dart';

class DesktopNgoMandalsView extends ConsumerStatefulWidget {
  const DesktopNgoMandalsView({super.key});

  @override
  ConsumerState<DesktopNgoMandalsView> createState() => _DesktopNgoMandalsViewState();
}

class _DesktopNgoMandalsViewState extends ConsumerState<DesktopNgoMandalsView>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['social_organizations'];

  @override
  void onRealtimeSync() => _fetchOrganizations(showLoading: false);
  bool _loading = true;
  List<SocialOrganizationModel> _orgs = [];
  String _selectedType = 'all';
  String _searchTerm = '';
  String _statusFilter = 'all';
  String? _expandedOrgId;
  String? _copiedId;
  Timer? _copyTimer;
  int _displayedLimit = 20;

  List<SocialOrganizationModel> get _visibleOrgs =>
      _filteredOrgs.take(_displayedLimit).toList();

  @override
  void initState() {
    super.initState();
    _fetchOrganizations();
  }

  @override
  void dispose() {
    _copyTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchOrganizations({bool showLoading = true}) async {
    if (showLoading) setState(() => _loading = true);
    try {
      final repo = ref.read(socialOrgRepoProvider);
      final list = await repo.getOrganizations();
      if (mounted) {
        setState(() {
          _orgs = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _orgs = [];
          _loading = false;
        });
      }
    }
  }

  void _copyToClipboard(String text, String id, String lang) {
    Clipboard.setData(ClipboardData(text: text));
    _copyTimer?.cancel();
    setState(() => _copiedId = id);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppTranslations.pick(
            lang,
            en: 'Mobile number copied!',
            mr: 'मोबाईल नंबर कॉपी केला!',
            hi: 'मोबाइल नंबर कॉपी किया गया!',
          ),
        ),
        backgroundColor: const Color(0xFF0284C7),
        duration: const Duration(seconds: 2),
      ),
    );
    _copyTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copiedId = null);
    });
  }

  List<SocialOrganizationModel> get _filteredOrgs {
    final normalizedSearch = AppTranslations.normalizeAsciiDigits(_searchTerm).trim().toLowerCase();

    return _orgs.where((o) {
      final matchesSearch = normalizedSearch.isEmpty ||
          o.name.toLowerCase().contains(normalizedSearch) ||
          (o.nameMarathi?.toLowerCase().contains(normalizedSearch) ?? false) ||
          (o.nameEnglish?.toLowerCase().contains(normalizedSearch) ?? false) ||
          o.presidentName.toLowerCase().contains(normalizedSearch) ||
          AppTranslations.normalizeAsciiDigits(o.presidentMobile).contains(normalizedSearch) ||
          o.area.toLowerCase().contains(normalizedSearch);

      final matchesType = _selectedType == 'all' ||
          o.type.toLowerCase() == _selectedType.toLowerCase();

      final matchesStatus = _statusFilter == 'all' ||
          o.status.toLowerCase() == _statusFilter.toLowerCase();

      return matchesSearch && matchesType && matchesStatus;
    }).toList();
  }

  String _orgNameFor(SocialOrganizationModel item, String lang) {
    if (lang == 'en' && item.nameEnglish != null && item.nameEnglish!.trim().isNotEmpty) {
      return item.nameEnglish!.trim();
    }
    return item.displayName;
  }

  String _orgTypeLabel(String type, String lang) {
    switch (type) {
      case 'ngo':
        return AppTranslations.pick(
          lang,
          en: 'NGO / Foundation',
          mr: 'एन.जी.ओ / सामाजिक संस्था',
          hi: 'एनजीओ / सामाजिक संस्था',
        );
      case 'sports_cricket':
        return AppTranslations.pick(
          lang,
          en: 'Cricket & Sports Club',
          mr: 'क्रीडा व क्रिकेट क्लब',
          hi: 'खेल और क्रिकेट क्लब',
        );
      case 'ganpati_mandal':
        return AppTranslations.pick(
          lang,
          en: 'Ganpati Mandal',
          mr: 'गणपती मंडळ',
          hi: 'गणपति मंडल',
        );
      case 'navratri_mandal':
        return AppTranslations.pick(
          lang,
          en: 'Navratri Mandal',
          mr: 'नवरात्रौत्सव मंडळ',
          hi: 'नवरात्रोत्सव मंडल',
        );
      default:
        return AppTranslations.pick(
          lang,
          en: 'Other Organization',
          mr: 'इतर संस्था व मंडळ',
          hi: 'अन्य संगठन',
        );
    }
  }

  _OrgTheme _getOrgTheme(String type) {
    switch (type) {
      case 'ngo':
        return const _OrgTheme(
          headerBg: Color(0xFFEFF6FF),
          border: Color(0xFFDBEAFE),
          iconBg: Color(0xFFDBEAFE),
          iconColor: Color(0xFF2563EB),
          icon: Icons.apartment_rounded,
        );
      case 'sports_cricket':
        return const _OrgTheme(
          headerBg: Color(0xFFF0F9FF),
          border: Color(0xFFE0F2FE),
          iconBg: Color(0xFFE0F2FE),
          iconColor: Color(0xFF0284C7),
          icon: Icons.sports_cricket_outlined,
        );
      case 'ganpati_mandal':
        return const _OrgTheme(
          headerBg: Color(0xFFF8FAFC),
          border: Color(0xFFF1F5F9),
          iconBg: Color(0xFFF1F5F9),
          iconColor: Color(0xFF475569),
          icon: Icons.auto_awesome_outlined,
        );
      case 'navratri_mandal':
        return const _OrgTheme(
          headerBg: Color(0xFFF0F9FF),
          border: Color(0xFFE0F2FE),
          iconBg: Color(0xFFE0F2FE),
          iconColor: Color(0xFF0369A1),
          icon: Icons.outlined_flag_rounded,
        );
      default:
        return const _OrgTheme(
          headerBg: Color(0xFFF8FAFC),
          border: Color(0xFFF1F5F9),
          iconBg: Color(0xFFF1F5F9),
          iconColor: Color(0xFF475569),
          icon: Icons.favorite_border_rounded,
        );
    }
  }

  void _showAddOrgModal({SocialOrganizationModel? item}) {
    final nameEnController = TextEditingController(text: item?.nameEnglish ?? item?.name ?? '');
    final nameMrController = TextEditingController(text: item?.nameMarathi ?? item?.name ?? '');
    final presNameController = TextEditingController(text: item?.presidentName ?? '');
    final presMobileController = TextEditingController(
      text: item != null ? AppTranslations.normalizeAsciiDigits(item.presidentMobile) : '',
    );
    final areaController = TextEditingController(text: item?.area ?? '');
    final membersCountController = TextEditingController(
      text: item != null && item.membersCount > 0 ? item.membersCount.toString() : '',
    );
    final establishedController = TextEditingController(
      text: item?.establishedYear.isNotEmpty == true
          ? item!.establishedYear
          : DateTime.now().year.toString(),
    );
    final supportController = TextEditingController(text: item?.supportReceived ?? '');
    final descriptionController = TextEditingController(text: item?.description ?? '');
    String type = item?.type ?? 'ngo';
    String status = (item?.status == 'Inactive') ? 'Inactive' : 'Active';

    final List<SocialOrgEventModel> tempEvents = List.from(item?.eventsConducted ?? const []);
    final evtTitleEnController = TextEditingController();
    final evtTitleMrController = TextEditingController();
    final evtYearController = TextEditingController(text: DateTime.now().year.toString());
    final evtDescController = TextEditingController();
    bool isSaving = false;
    String? formError;

    final initialType = type;
    final initialStatus = status;
    final draft = FormDraftBinding(
      draftKey: item == null ? 'ngo_org_form' : 'ngo_org_edit_${item.id}',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'nameEn': nameEnController,
        'nameMr': nameMrController,
        'presName': presNameController,
        'presMobile': presMobileController,
        'area': areaController,
        'members': membersCountController,
        'est': establishedController,
        'support': supportController,
        'desc': descriptionController,
        'evtTitleEn': evtTitleEnController,
        'evtTitleMr': evtTitleMrController,
        'evtYear': evtYearController,
        'evtDesc': evtDescController,
      },
      extraValues: () => {'type': type, 'status': status},
      restoreExtra: (extra) {
        if (extra['type'] is String && extra['type'].toString().isNotEmpty) {
          type = extra['type'].toString();
        }
        if (extra['status'] is String && extra['status'].toString().isNotEmpty) {
          status = extra['status'].toString();
        }
      },
      hasExtraChanges: () => type != initialType || status != initialStatus,
      resetExtra: () {
        type = initialType;
        status = initialStatus;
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
              title: item == null
                  ? AppTranslations.pick(
                      lang,
                      en: 'Log New Organization / Mandal',
                      mr: 'नवीन संस्था / मंडळ नोंदवा',
                      hi: 'नया संगठन / मंडल दर्ज करें',
                    )
                  : AppTranslations.pick(
                      lang,
                      en: 'Edit Organization Info',
                      mr: 'संस्थेची माहिती सुधारा',
                      hi: 'संगठन जानकारी संपादित करें',
                    ),
              subtitle: AppTranslations.pick(
                lang,
                en: 'Community groups, Ganeshotsav mandals, sports clubs and NGOs',
                mr: 'प्रभागातील एनजीओ, क्रीडा क्लब व उत्सव मंडळे नोंदवा',
                hi: 'सामुदायिक समूह, गणेशोत्सव मंडल, खेल क्लब और एनजीओ दर्ज करें',
              ),
              icon: Icons.diversity_3_rounded,
              width: 660,
              onClose: isSaving ? null : () => Navigator.pop(ctx),
              actions: [
                DesktopModalDialog.cancelButton(
                  ctx,
                  onPressed: isSaving ? () {} : null,
                ),
                const SizedBox(width: 12),
                DesktopModalDialog.primaryButton(
                  isLoading: isSaving,
                  text: item == null
                      ? AppTranslations.pick(
                          lang,
                          en: 'Save Details',
                          mr: 'माहिती जतन करा',
                          hi: 'विवरण सहेजें',
                        )
                      : AppTranslations.pick(
                          lang,
                          en: 'Save Changes',
                          mr: 'बदल जतन करा',
                          hi: 'बदलाव सहेजें',
                        ),
                  onPressed: () async {
                    final rawMr = nameMrController.text.trim();
                    final rawEn = nameEnController.text.trim();
                    final nameMain = rawMr.isNotEmpty ? rawMr : rawEn;
                    final ok = await validateAndShowRequiredPopup(
                      ctx,
                      lang: lang,
                      fields: [
                        RequiredFieldCheck(
                          AppTranslations.pick(
                            lang,
                            en: 'Organization Name (Marathi)',
                            mr: 'संस्थेचे नाव (मराठी)',
                            hi: 'संगठन का नाम (मराठी)',
                          ),
                          nameMain.isEmpty,
                        ),
                      ],
                    );
                    if (!ok) return;

                    final cleanMobile = AppTranslations.normalizeAsciiDigits(presMobileController.text.trim())
                        .replaceAll(RegExp(r'[^0-9]'), '');
                    final membersCount = int.tryParse(
                          AppTranslations.normalizeAsciiDigits(membersCountController.text.trim()),
                        ) ??
                        0;
                    final estYearRaw = AppTranslations.normalizeAsciiDigits(establishedController.text.trim())
                        .replaceAll(RegExp(r'[^0-9]'), '');

                    final newOrg = SocialOrganizationModel(
                      id: item?.id ?? '',
                      name: nameMain,
                      nameMarathi: rawMr.isNotEmpty ? rawMr : nameMain,
                      nameEnglish: rawEn.isNotEmpty ? rawEn : nameMain,
                      type: type,
                      area: areaController.text.trim(),
                      presidentName: presNameController.text.trim(),
                      presidentMobile: cleanMobile,
                      membersCount: membersCount,
                      establishedYear: estYearRaw,
                      supportReceived: supportController.text.trim(),
                      eventsConducted: tempEvents,
                      description: descriptionController.text.trim(),
                      status: status,
                      createdAt: item?.createdAt ?? DateTime.now(),
                    );

                    setModalState(() {
                      isSaving = true;
                      formError = null;
                    });

                    try {
                      final messenger = ScaffoldMessenger.of(context);
                      final repo = ref.read(socialOrgRepoProvider);
                      if (item == null) {
                        await repo.addOrganization(newOrg);
                      } else {
                        await repo.updateOrganization(newOrg);
                      }
                      await draft.markSubmitted();
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (!mounted) return;
                      _fetchOrganizations();
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            item == null
                                ? AppTranslations.pick(
                                    lang,
                                    en: 'Organization registered successfully!',
                                    mr: 'नवीन संस्था नोंदणी यशस्वी झाली!',
                                    hi: 'संगठन सफलतापूर्वक पंजीकृत हो गया!',
                                  )
                                : AppTranslations.pick(
                                    lang,
                                    en: 'Organization updated successfully!',
                                    mr: 'माहिती यशस्वीरित्या अद्यतनित केली!',
                                    hi: 'विवरण सफलतापूर्वक अपडेट किया गया!',
                                  ),
                          ),
                          backgroundColor: const Color(0xFF0284C7),
                        ),
                      );
                    } catch (e) {
                      setModalState(() {
                        isSaving = false;
                        formError = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
                      });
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
                  if (formError != null) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline_rounded, size: 18, color: Color(0xFFDC2626)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              formError!,
                              style: const TextStyle(fontSize: 12.5, color: Color(0xFFB91C1C), fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Organization Name (English & Marathi) matching Web SocialOrganizations.tsx
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Organization Name (English)',
                                mr: 'संस्थेचे नाव (इंग्रजी)',
                                hi: 'संगठन का नाम (अंग्रेजी)',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: nameEnController,
                              onChanged: (_) {
                                if (formError != null) setModalState(() => formError = null);
                              },
                              decoration: desktopInputDecoration(
                                hintText: 'e.g. Shivtej Sports Club',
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
                                en: 'Organization Name (Marathi) *',
                                mr: 'संस्थेचे नाव (मराठी) *',
                                hi: 'संगठन का नाम (मराठी) *',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: nameMrController,
                              onChanged: (_) {
                                if (formError != null) setModalState(() => formError = null);
                              },
                              decoration: desktopInputDecoration(
                                hintText: AppTranslations.pick(
                                  lang,
                                  en: 'e.g. शिवतेज क्रीडा मंडळ',
                                  mr: 'उदा. शिवतेज क्रीडा मंडळ',
                                  hi: 'उदा. शिवतेज खेल मंडल',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Type & Area
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(lang, en: 'Organization Type *', mr: 'संस्थेचा प्रकार *', hi: 'संगठन का प्रकार *'),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            AppDropdown<String>(
                              value: type,
                              height: 44,
                              backgroundColor: const Color(0xFFF8FAFC),
                              borderColor: const Color(0xFFE2E8F0),
                              items: {
                                ...ref.watch(wardSetupProvider).ngoTypes,
                                'other',
                                type,
                              }.map((t) => DropdownMenuItem(value: t, child: Text(_orgTypeLabel(t, lang)))).toList(),
                              onChanged: (val) {
                                if (val != null) {
                                  setModalState(() => type = val);
                                  draft.notifyChanged();
                                }
                              },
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
                              AppTranslations.pick(lang, en: 'Area / Ward', mr: 'परिसर / प्रभाग क्षेत्र', hi: 'क्षेत्र / वार्ड'),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: areaController,
                              decoration: desktopInputDecoration(
                                hintText: AppTranslations.pick(
                                  lang,
                                  en: 'e.g. Nehru Chowk',
                                  mr: 'उदा. नेहरू चौक',
                                  hi: 'उदा. नेहरू चौक',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // President Name & Mobile
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'President / Contact Person',
                                mr: 'प्रमुख व्यक्ती / अध्यक्ष नाव',
                                hi: 'प्रमुख व्यक्ति / अध्यक्ष का नाम',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: presNameController,
                              decoration: desktopInputDecoration(
                                hintText: AppTranslations.pick(
                                  lang,
                                  en: 'e.g. Sachin Kadam',
                                  mr: 'उदा. सचिन कदम',
                                  hi: 'उदा. सचिन कदम',
                                ),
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
                              AppTranslations.pick(lang, en: 'Mobile Number', mr: 'मोबाईल नंबर', hi: 'मोबाइल नंबर'),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: presMobileController,
                              keyboardType: TextInputType.phone,
                              maxLength: 10,
                              decoration: desktopInputDecoration(
                                hintText: AppTranslations.formatDigits('98XXXXXXXX', lang),
                              ).copyWith(counterText: ''),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Members Count & Established Year matching Web SocialOrganizations.tsx
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Members Count (Approx)',
                                mr: 'सदस्य संख्या (अंदाजे)',
                                hi: 'सदस्य संख्या (अनुमानित)',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: membersCountController,
                              keyboardType: TextInputType.number,
                              decoration: desktopInputDecoration(
                                hintText: AppTranslations.pick(lang, en: 'e.g. 50', mr: 'उदा. ५०', hi: 'उदा. ५०'),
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
                                en: 'Established Year',
                                mr: 'स्थापना वर्ष',
                                hi: 'स्थापना वर्ष',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: establishedController,
                              keyboardType: TextInputType.number,
                              maxLength: 4,
                              decoration: desktopInputDecoration(
                                hintText: AppTranslations.pick(lang, en: 'e.g. 2020', mr: 'उदा. २०२०', hi: 'उदा. २०२०'),
                              ).copyWith(counterText: ''),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Support Received
                  Text(
                    AppTranslations.pick(
                      lang,
                      en: 'Support Provided by You (Nagar Sevak Support)',
                      mr: 'आपल्या वतीने मिळालेली मदत / प्रायोजकत्व',
                      hi: 'आपकी ओर से दी गई सहायता / प्रायोजन',
                    ),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: supportController,
                    maxLines: 2,
                    decoration: desktopInputDecoration(
                      hintText: AppTranslations.pick(
                        lang,
                        en: 'e.g. Funded Ganesh pandal sound system, distributed cricket kits...',
                        mr: 'उदा. क्रिकेट किट वाटप केले किंवा मंडप घालण्यास आर्थिक मदत पुरवली...',
                        hi: 'उदा. क्रिकेट किट वितरित की या मंडप के लिए आर्थिक सहायता दी...',
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // General Notes / Description matching Web SocialOrganizations.tsx
                  Text(
                    AppTranslations.pick(
                      lang,
                      en: 'General Notes / Description',
                      mr: 'संस्थेची थोडक्यात माहिती / टिपण',
                      hi: 'संगठन के बारे में संक्षिप्त जानकारी / विवरण',
                    ),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: descriptionController,
                    maxLines: 2,
                    decoration: desktopInputDecoration(
                      hintText: AppTranslations.pick(
                        lang,
                        en: 'A brief description of goals, works or comments...',
                        mr: 'संस्थेचे सामाजिक उद्देश किंवा इतर माहिती...',
                        hi: 'संगठन के सामाजिक उद्देश्य, कार्य या टिप्पणी...',
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Status Selection matching Web SocialOrganizations.tsx
                  Row(
                    children: [
                      Text(
                        AppTranslations.pick(lang, en: 'Status:', mr: 'संस्थेची स्थिती:', hi: 'संगठन की स्थिति:'),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                      ),
                      const SizedBox(width: 16),
                      InkWell(
                        onTap: () {
                          setModalState(() => status = 'Active');
                          draft.notifyChanged();
                        },
                        child: Row(
                          children: [
                            Radio<String>(
                              value: 'Active',
                              groupValue: status,
                              activeColor: const Color(0xFF0284C7),
                              onChanged: (val) {
                                if (val != null) {
                                  setModalState(() => status = val);
                                  draft.notifyChanged();
                                }
                              },
                            ),
                            Text(
                              AppTranslations.pick(lang, en: 'Active', mr: 'सक्रिय', hi: 'सक्रिय'),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      InkWell(
                        onTap: () {
                          setModalState(() => status = 'Inactive');
                          draft.notifyChanged();
                        },
                        child: Row(
                          children: [
                            Radio<String>(
                              value: 'Inactive',
                              groupValue: status,
                              activeColor: const Color(0xFF0284C7),
                              onChanged: (val) {
                                if (val != null) {
                                  setModalState(() => status = val);
                                  draft.notifyChanged();
                                }
                              },
                            ),
                            Text(
                              AppTranslations.pick(lang, en: 'Inactive', mr: 'निष्क्रिय', hi: 'निष्क्रिय'),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Log Major Events & Programs subsection matching Web SocialOrganizations.tsx
                  Container(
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
                            const Icon(Icons.calendar_month_rounded, size: 16, color: Color(0xFF475569)),
                            const SizedBox(width: 6),
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Log Major Events & Programs',
                                mr: 'प्रमुख उपक्रम / उत्सव नोंदवा',
                                hi: 'प्रमुख कार्यक्रम / उत्सव दर्ज करें',
                              ),
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                            ),
                          ],
                        ),
                        if (tempEvents.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          ...tempEvents.asMap().entries.map((entry) {
                            final idx = entry.key;
                            final evt = entry.value;
                            final evtTitle = (lang == 'mr' && evt.titleMr != null && evt.titleMr!.isNotEmpty)
                                ? evt.titleMr!
                                : evt.title;
                            final evtDesc = (lang == 'mr' && evt.descriptionMr != null && evt.descriptionMr!.isNotEmpty)
                                ? evt.descriptionMr!
                                : evt.description;
                            return Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                evtTitle,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFF1F5F9),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                AppTranslations.formatDigits(evt.year, lang),
                                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (evtDesc.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            evtDesc,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B)),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.close_rounded, size: 16, color: Color(0xFFDC2626)),
                                    constraints: const BoxConstraints(),
                                    padding: EdgeInsets.zero,
                                    onPressed: () => setModalState(() => tempEvents.removeAt(idx)),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: TextField(
                                controller: evtTitleEnController,
                                style: const TextStyle(fontSize: 12),
                                decoration: desktopInputDecoration(
                                  hintText: AppTranslations.pick(lang, en: 'Event Title (Eng)', mr: 'कार्यक्रम (इंग्रजी)', hi: 'कार्यक्रम (अंग्रेजी)'),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 3,
                              child: TextField(
                                controller: evtTitleMrController,
                                style: const TextStyle(fontSize: 12),
                                decoration: desktopInputDecoration(
                                  hintText: AppTranslations.pick(lang, en: 'Event Title (Mar)', mr: 'कार्यक्रम (मराठी)', hi: 'कार्यक्रम (मराठी)'),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: evtYearController,
                                keyboardType: TextInputType.number,
                                maxLength: 4,
                                style: const TextStyle(fontSize: 12),
                                decoration: desktopInputDecoration(
                                  hintText: AppTranslations.pick(lang, en: 'Year', mr: 'वर्ष', hi: 'वर्ष'),
                                ).copyWith(counterText: ''),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: evtDescController,
                                style: const TextStyle(fontSize: 12),
                                decoration: desktopInputDecoration(
                                  hintText: AppTranslations.pick(lang, en: 'Brief details...', mr: 'थोडक्यात वर्णन...', hi: 'संक्षिप्त विवरण...'),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: () {
                                final titleEn = evtTitleEnController.text.trim();
                                final titleMr = evtTitleMrController.text.trim();
                                if (titleEn.isEmpty && titleMr.isEmpty) {
                                  setModalState(() {
                                    formError = AppTranslations.pick(
                                      lang,
                                      en: 'Please enter event title.',
                                      mr: 'कृपया कार्यक्रमाचे नाव टाका.',
                                      hi: 'कृपया कार्यक्रम का नाम दर्ज करें।',
                                    );
                                  });
                                  return;
                                }
                                final yr = int.tryParse(AppTranslations.normalizeAsciiDigits(evtYearController.text.trim())) ?? DateTime.now().year;
                                final desc = evtDescController.text.trim();
                                setModalState(() {
                                  tempEvents.add(
                                    SocialOrgEventModel(
                                      id: 'evt-${DateTime.now().millisecondsSinceEpoch}',
                                      title: titleEn.isNotEmpty ? titleEn : titleMr,
                                      titleMr: titleMr.isNotEmpty ? titleMr : titleEn,
                                      year: yr,
                                      description: desc,
                                      descriptionMr: desc,
                                    ),
                                  );
                                  evtTitleEnController.clear();
                                  evtTitleMrController.clear();
                                  evtDescController.clear();
                                  formError = null;
                                });
                              },
                              icon: const Icon(Icons.add_rounded, size: 16),
                              label: Text(AppTranslations.pick(lang, en: 'Add Event', mr: 'हा कार्यक्रम जोडा', hi: 'कार्यक्रम जोड़ें')),
                            ),
                          ],
                        ),
                      ],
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

  void _showDeleteConfirm(SocialOrganizationModel item) {
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => ValueListenableBuilder<String>(
        valueListenable: appLanguageValueNotifier,
        builder: (ctx, lang, _) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            AppTranslations.pick(
              lang,
              en: 'Delete Organization',
              mr: 'संस्था हटवायची का?',
              hi: 'संगठन हटाएं?',
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppTranslations.pick(
                  lang,
                  en: 'Are you sure you want to delete this organization?',
                  mr: 'तुम्हाला खात्री आहे की तुम्ही ही संस्था हटवू इच्छिता?',
                  hi: 'क्या आप वाकई इस संगठन को हटाना चाहते हैं?',
                ),
              ),
              const SizedBox(height: 8),
              AppTranslatedText(
                _orgNameFor(item, lang),
                targetLanguage: lang,
                prefix: '"',
                suffix: '"',
                style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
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
                final repo = ref.read(socialOrgRepoProvider);
                await repo.deleteOrganization(item.id);
                if (ctx.mounted) Navigator.pop(ctx);
                _fetchOrganizations();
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
    final filtered = _filteredOrgs;
    final visible = _visibleOrgs;

    final totalCount = filtered.length;
    final ngoCount = filtered.where((o) => o.type == 'ngo').length;
    final sportsCount = filtered.where((o) => o.type == 'sports_cricket').length;
    final mandalCount = filtered
        .where((o) => o.type == 'ganpati_mandal' || o.type == 'navratri_mandal')
        .length;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          _buildHeader(filtered.length, lang),
          const SizedBox(height: 20),

          // Stats Section matching SocialOrganizations.tsx
          _buildStatsRow(
            lang: lang,
            total: totalCount,
            ngos: ngoCount,
            sports: sportsCount,
            mandals: mandalCount,
          ),
          const SizedBox(height: 20),

          DesktopOverviewCard(
            title: AppTranslations.pick(
              lang,
              en: 'NGO & Mandals Overview',
              mr: 'NGO व मंडळे आढावा',
              hi: 'एनजीओ और मंडल अवलोकन',
            ),
            count: filtered.length,
            lang: lang,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Filter Bar (Search + Type Dropdown + Status Dropdown) matching SocialOrganizations.tsx
                _buildFilterBar(lang),
                const SizedBox(height: 24),

                // Content Grid
                if (_loading)
                  _buildLoadingGrid()
                else
                  _buildCardGrid(visible, lang),

                if (!_loading && filtered.isNotEmpty)
                  AppLoadMoreFooter(
                    currentCount: visible.length,
                    totalCount: filtered.length,
                    pageSize: 20,
                    onLoadMore: () {
                      setState(() => _displayedLimit += 20);
                    },
                    label: AppTranslations.pick(lang, en: 'organizations', mr: 'संस्था', hi: 'संगठन'),
                    isMarathi: lang == 'mr',
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(int count, String lang) {
    final countStr = AppTranslations.formatDigits(count, lang);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.apartment_rounded, size: 28, color: Color(0xFF0284C7)),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      AppTranslations.pick(
                        lang,
                        en: 'NGOs, Clubs & Mandals Registry',
                        mr: 'एन.जी.ओ., क्रीडा व सार्वजनिक मंडळ माहिती',
                        hi: 'एनजीओ, क्लब और मंडल रजिस्ट्री',
                      ),
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF0F172A), letterSpacing: -0.5),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F9FF),
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(color: const Color(0xFFBAE6FD)),
                    ),
                    child: Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Total: $countStr',
                        mr: 'एकूण: $countStr',
                        hi: 'कुल: $countStr',
                      ),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0369A1)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                AppTranslations.pick(
                  lang,
                  en: 'Manage details, contact persons, activities and support history for local organizations',
                  mr: 'प्रभागातील एनजीओ, क्रिकेट क्लब आणि गणपती/नवरात्र मंडळांचे व्यवस्थापन व संपर्क यादी',
                  hi: 'प्रभाग के एनजीओ, क्रिकेट क्लब और गणेश/नवरात्र मंडलों का प्रबंधन एवं संपर्क सूची',
                ),
                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),

        // Actions Row matching SocialOrganizations.tsx
        Row(
          children: [
            // Download PDF
            OutlinedButton.icon(
              onPressed: () {
                SocialOrgReportGenerator.generateAndPrintReport(
                  context: context,
                  organizations: _filteredOrgs,
                  lang: lang,
                );
              },
              icon: const Icon(Icons.description_outlined, size: 16, color: Color(0xFF0369A1)),
              label: Text(
                AppTranslations.pick(
                  lang,
                  en: 'Download PDF',
                  mr: 'पीडीएफ डाउनलोड करा',
                  hi: 'पीडीएफ डाउनलोड करें',
                ),
                style: const TextStyle(color: Color(0xFF0369A1), fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: const Color(0xFFF0F9FF),
                side: const BorderSide(color: Color(0xFFBAE6FD)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(width: 10),

            // Add New Mandal/Club Button
            ElevatedButton(
              onPressed: () => _showAddOrgModal(),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
                elevation: 1,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.add, size: 16, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(
                    AppTranslations.pick(
                      lang,
                      en: 'Add New Mandal/Club',
                      mr: 'नवीन मंडळ जोडा',
                      hi: 'नया मंडल जोड़ें',
                    ),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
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

  Widget _buildStatsRow({
    required String lang,
    required int total,
    required int ngos,
    required int sports,
    required int mandals,
  }) {
    final cards = [
      _StatCardData(
        label: AppTranslations.pick(lang, en: 'Total Registered', mr: 'एकूण नोंदणीकृत', hi: 'कुल पंजीकृत'),
        value: AppTranslations.formatDigits(total, lang),
        icon: Icons.layers_outlined,
        iconBg: const Color(0xFFF8FAFC),
        iconColor: const Color(0xFF475569),
        labelColor: const Color(0xFF94A3B8),
        valueColor: const Color(0xFF1E293B),
      ),
      _StatCardData(
        label: AppTranslations.pick(lang, en: 'Total NGOs', mr: 'एकूण एनजीओ', hi: 'कुल एनजीओ'),
        value: AppTranslations.formatDigits(ngos, lang),
        icon: Icons.apartment_rounded,
        iconBg: const Color(0xFFF0F9FF),
        iconColor: const Color(0xFF0284C7),
        labelColor: const Color(0xFF64748B),
        valueColor: const Color(0xFF0F172A),
      ),
      _StatCardData(
        label: AppTranslations.pick(lang, en: 'Cricket / Sports', mr: 'क्रीडा व क्रिकेट क्लब', hi: 'खेल / क्रिकेट क्लब'),
        value: AppTranslations.formatDigits(sports, lang),
        icon: Icons.sports_cricket_outlined,
        iconBg: const Color(0xFFF0F9FF),
        iconColor: const Color(0xFF0284C7),
        labelColor: const Color(0xFF64748B),
        valueColor: const Color(0xFF0284C7),
      ),
      _StatCardData(
        label: AppTranslations.pick(lang, en: 'Festival Mandals', mr: 'उत्सव मंडळे', hi: 'उत्सव मंडल'),
        value: AppTranslations.formatDigits(mandals, lang),
        icon: Icons.auto_awesome_outlined,
        iconBg: const Color(0xFFF8FAFC),
        iconColor: const Color(0xFF475569),
        labelColor: const Color(0xFF64748B),
        valueColor: const Color(0xFF334155),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth < 760 ? 2 : 4;
        final cardWidth = (constraints.maxWidth - (cols - 1) * 16) / cols;

        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: cards.map((c) {
            return SizedBox(
              width: cardWidth,
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                  boxShadow: const [BoxShadow(color: Color(0x04000000), blurRadius: 4, offset: Offset(0, 1))],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: c.iconBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(c.icon, size: 24, color: c.iconColor),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.label.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                              color: c.labelColor,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            c.value,
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: c.valueColor,
                            ),
                          ),
                        ],
                      ),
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

  Widget _buildFilterBar(String lang) {
    final setupTypes = {
      'ngo',
      'sports_cricket',
      'ganpati_mandal',
      'navratri_mandal',
      ...ref.watch(wardSetupProvider).ngoTypes,
      'other',
    }.where((t) => t.trim().isNotEmpty && t.toLowerCase() != 'all').toList();

    return Row(
      children: [
        Expanded(
          child: Container(
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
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
                  en: 'Search by name, president, area...',
                  mr: 'नाव, अध्यक्ष, परिसर याद्वारे शोधा...',
                  hi: 'नाम, अध्यक्ष, क्षेत्र द्वारा खोजें...',
                ),
                hintStyle: const TextStyle(fontSize: 13.5, color: Color(0xFF94A3B8)),
                prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF94A3B8)),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),

        // Type Filter Dropdown matching SocialOrganizations.tsx
        AppDropdown<String>(
          value: _selectedType,
          height: 44,
          width: 210,
          backgroundColor: Colors.white,
          borderColor: const Color(0xFFE2E8F0),
          items: [
            DropdownMenuItem(
              value: 'all',
              child: Text(
                AppTranslations.pick(lang, en: 'All Types', mr: 'सर्व प्रकार', hi: 'सभी प्रकार'),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
            ...setupTypes.map(
              (t) => DropdownMenuItem(
                value: t,
                child: Text(
                  _orgTypeLabel(t, lang),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
          onChanged: (val) {
            if (val != null) {
              setState(() {
                _selectedType = val;
                _displayedLimit = 20;
              });
            }
          },
        ),
        const SizedBox(width: 10),

        // Status Filter Dropdown matching SocialOrganizations.tsx
        AppDropdown<String>(
          value: _statusFilter,
          height: 44,
          width: 145,
          prefixIcon: const Icon(Icons.check_circle_outline, size: 16, color: Color(0xFF94A3B8)),
          backgroundColor: Colors.white,
          borderColor: const Color(0xFFE2E8F0),
          items: [
            DropdownMenuItem(
              value: 'all',
              child: Text(
                AppTranslations.pick(lang, en: 'All Status', mr: 'सर्व स्थिती', hi: 'सभी स्थिति'),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
            DropdownMenuItem(
              value: 'Active',
              child: Text(
                AppTranslations.pick(lang, en: 'Active', mr: 'सक्रिय', hi: 'सक्रिय'),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
            DropdownMenuItem(
              value: 'Inactive',
              child: Text(
                AppTranslations.pick(lang, en: 'Inactive', mr: 'निष्क्रिय', hi: 'निष्क्रिय'),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          ],
          onChanged: (val) {
            if (val != null) {
              setState(() {
                _statusFilter = val;
                _displayedLimit = 20;
              });
            }
          },
        ),
      ],
    );
  }

  Widget _buildCardGrid(List<SocialOrganizationModel> items, String lang) {
    if (items.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(48),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          children: [
            const Icon(Icons.corporate_fare_outlined, size: 48, color: Color(0xFFCBD5E1)),
            const SizedBox(height: 12),
            Text(
              AppTranslations.pick(
                lang,
                en: 'No organizations or mandals found.',
                mr: 'कोणतेही मंडळ/क्लब आढळले नाहीत.',
                hi: 'कोई संगठन या मंडल नहीं मिला।',
              ),
              style: const TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w600),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = DesktopResponsive.adaptiveGridColumns(
          constraints.maxWidth,
          targetCardWidth: 300,
          spacing: 20,
          minColumns: 1,
          maxColumns: 6,
        );
        final cardWidth = (constraints.maxWidth - (crossAxisCount - 1) * 20) / crossAxisCount;

        return Wrap(
          spacing: 20,
          runSpacing: 20,
          children: items.map((item) {
            final theme = _getOrgTheme(item.type);
            final estYearStr = AppTranslations.formatDigits(
              item.establishedYear.isNotEmpty ? item.establishedYear : '-',
              lang,
            );
            final membersStr = AppTranslations.formatDigits(item.membersCount, lang);
            final isActive = item.status.toLowerCase() != 'inactive';
            final isExpanded = _expandedOrgId == item.id;
            final isCopied = _copiedId == item.id;

            return SizedBox(
              width: cardWidth,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: theme.border),
                  boxShadow: const [BoxShadow(color: Color(0x06000000), blurRadius: 6, offset: Offset(0, 2))],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Card Header matching SocialOrganizations.tsx
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: theme.headerBg.withValues(alpha: 0.7),
                        border: Border(bottom: BorderSide(color: theme.border)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => SocialOrgDetailScreen(organization: item)),
                                ).then((_) => _fetchOrganizations());
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: theme.iconBg,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(theme.icon, size: 20, color: theme.iconColor),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        AppTranslatedText(
                                          _orgNameFor(item, lang),
                                          targetLanguage: lang,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF1E293B),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          _orgTypeLabel(item.type, lang).toUpperCase(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.5,
                                            color: Color(0xFF94A3B8),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 16, color: Color(0xFF64748B)),
                            tooltip: AppTranslations.pick(lang, en: 'Edit', mr: 'संपादन', hi: 'संपादित करें'),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _showAddOrgModal(item: item),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Color(0xFFDC2626)),
                            tooltip: AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'हटाएं'),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _showDeleteConfirm(item),
                          ),
                        ],
                      ),
                    ),

                    // Card Body matching SocialOrganizations.tsx lines 533-638
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (item.description.trim().isNotEmpty) ...[
                            AppTranslatedText(
                              item.description.trim(),
                              prefix: '"',
                              suffix: '"',
                              targetLanguage: lang,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontStyle: FontStyle.italic,
                                color: Color(0xFF475569),
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],

                          // Quick Details 2x2 Grid Box
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFF1F5F9)),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            AppTranslations.pick(lang, en: 'PRESIDENT', mr: 'अध्यक्ष', hi: 'अध्यक्ष'),
                                            style: const TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.6,
                                              color: Color(0xFF94A3B8),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          item.presidentName.trim().isNotEmpty
                                              ? AppTranslatedText(
                                                  item.presidentName,
                                                  isName: true,
                                                  targetLanguage: lang,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.bold,
                                                    color: Color(0xFF334155),
                                                  ),
                                                )
                                              : const Text(
                                                  '-',
                                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8)),
                                                ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            AppTranslations.pick(lang, en: 'MOBILE', mr: 'मोबाईल', hi: 'मोबाइल'),
                                            style: const TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.6,
                                              color: Color(0xFF94A3B8),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          if (item.presidentMobile.trim().isNotEmpty)
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: InkWell(
                                                    onTap: () async {
                                                      final uri = Uri(scheme: 'tel', path: item.presidentMobile.trim());
                                                      if (await canLaunchUrl(uri)) {
                                                        await launchUrl(uri);
                                                      }
                                                    },
                                                    child: Text(
                                                      AppTranslations.formatDigits(item.presidentMobile, lang),
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontSize: 12,
                                                        fontFamily: AppTheme.monoFontFamily,
                                                        fontFamilyFallback: AppTheme.monoFontFallback,
                                                        fontWeight: FontWeight.bold,
                                                        color: Color(0xFF0284C7),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 4),
                                                InkWell(
                                                  onTap: () => _copyToClipboard(item.presidentMobile.trim(), item.id, lang),
                                                  borderRadius: BorderRadius.circular(4),
                                                  child: Padding(
                                                    padding: const EdgeInsets.all(2),
                                                    child: Icon(
                                                      isCopied ? Icons.check_rounded : Icons.copy_rounded,
                                                      size: 13,
                                                      color: isCopied ? const Color(0xFF0284C7) : const Color(0xFF94A3B8),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            )
                                          else
                                            const Text(
                                              '-',
                                              style: TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            AppTranslations.pick(lang, en: 'MEMBERS COUNT', mr: 'एकूण सदस्य', hi: 'कुल सदस्य'),
                                            style: const TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.6,
                                              color: Color(0xFF94A3B8),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '$membersStr ${AppTranslations.pick(lang, en: "members", mr: "सदस्य", hi: "सदस्य")}',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF334155),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            AppTranslations.pick(lang, en: 'EST. YEAR', mr: 'स्थापना वर्ष', hi: 'स्थापना वर्ष'),
                                            style: const TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.6,
                                              color: Color(0xFF94A3B8),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            estYearStr,
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontFamily: AppTheme.monoFontFamily,
                                              fontFamilyFallback: AppTheme.monoFontFallback,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF334155),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Area and Status Row
                          Container(
                            padding: const EdgeInsets.only(top: 10),
                            decoration: const BoxDecoration(
                              border: Border(top: BorderSide(color: Color(0xFFF1F5F9))),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      const Icon(Icons.location_on_outlined, size: 14, color: Color(0xFF94A3B8)),
                                      const SizedBox(width: 5),
                                      Expanded(
                                        child: item.area.trim().isNotEmpty
                                            ? AppTranslatedText(
                                                AppTranslations.getAreaName(item.area.trim(), lang),
                                                targetLanguage: lang,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color: Color(0xFF64748B),
                                                ),
                                              )
                                            : const Text(
                                                '-',
                                                style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                                              ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: isActive ? const Color(0xFFF0F9FF) : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: isActive ? const Color(0xFFE0F2FE) : const Color(0xFFE2E8F0),
                                    ),
                                  ),
                                  child: Text(
                                    isActive
                                        ? AppTranslations.pick(lang, en: 'Active', mr: 'सक्रिय', hi: 'सक्रिय')
                                        : AppTranslations.pick(lang, en: 'Inactive', mr: 'निष्क्रिय', hi: 'निष्क्रिय'),
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: isActive ? const Color(0xFF0369A1) : const Color(0xFF475569),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Nagar Sevak Support History Notes
                          if (item.supportReceived.trim().isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0F9FF).withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFE0F2FE)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.workspace_premium_outlined, size: 14, color: Color(0xFF0369A1)),
                                      const SizedBox(width: 5),
                                      Expanded(
                                        child: Text(
                                          AppTranslations.pick(
                                            lang,
                                            en: 'NAGAR SEVAK SUPPORT HISTORY',
                                            mr: 'नगरसेवक मदत/प्रायोजकत्व इतिहास',
                                            hi: 'नगरसेवक सहायता / प्रायोजन इतिहास',
                                          ),
                                          style: const TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.5,
                                            color: Color(0xFF0369A1),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  AppTranslatedText(
                                    item.supportReceived.trim(),
                                    targetLanguage: lang,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                      color: Color(0xFF0F172A),
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],

                          // Expandable Events Conducted Accordion
                          if (item.eventsConducted.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            InkWell(
                              onTap: () {
                                setState(() {
                                  _expandedOrgId = isExpanded ? null : item.id;
                                });
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Row(
                                        children: [
                                          const Icon(Icons.calendar_today_outlined, size: 14, color: Color(0xFF94A3B8)),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              AppTranslations.pick(
                                                lang,
                                                en: 'Key Events / Festivals (${item.eventsConducted.length})',
                                                mr: 'प्रमुख उपक्रम / उत्सव (${AppTranslations.formatDigits(item.eventsConducted.length, lang)})',
                                                hi: 'प्रमुख कार्यक्रम / उत्सव (${AppTranslations.formatDigits(item.eventsConducted.length, lang)})',
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF475569),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(
                                      isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                                      size: 16,
                                      color: const Color(0xFF94A3B8),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (isExpanded) ...[
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.only(left: 10),
                                decoration: const BoxDecoration(
                                  border: Border(left: BorderSide(color: Color(0xFFE2E8F0), width: 2)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: item.eventsConducted.map((evt) {
                                    final evtTitle = (lang == 'mr' && evt.titleMr != null && evt.titleMr!.isNotEmpty)
                                        ? evt.titleMr!
                                        : (evt.title.isNotEmpty ? evt.title : (evt.titleMr ?? ''));
                                    final evtDesc = (lang == 'mr' && evt.descriptionMr != null && evt.descriptionMr!.isNotEmpty)
                                        ? evt.descriptionMr!
                                        : (evt.description.isNotEmpty ? evt.description : (evt.descriptionMr ?? ''));
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 10),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: AppTranslatedText(
                                                  evtTitle,
                                                  targetLanguage: lang,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.bold,
                                                    color: Color(0xFF1E293B),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFF1F5F9),
                                                  borderRadius: BorderRadius.circular(999),
                                                ),
                                                child: Text(
                                                  AppTranslations.formatDigits(evt.year, lang),
                                                  style: const TextStyle(
                                                    fontSize: 9.5,
                                                    fontFamily: AppTheme.monoFontFamily,
                                                    fontFamilyFallback: AppTheme.monoFontFallback,
                                                    fontWeight: FontWeight.bold,
                                                    color: Color(0xFF64748B),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (evtDesc.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            AppTranslatedText(
                                              evtDesc,
                                              targetLanguage: lang,
                                              style: const TextStyle(
                                                fontSize: 10.5,
                                                color: Color(0xFF64748B),
                                                height: 1.35,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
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

  Widget _buildLoadingGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = DesktopResponsive.adaptiveGridColumns(
          constraints.maxWidth,
          targetCardWidth: 300,
          spacing: 20,
          minColumns: 1,
          maxColumns: 6,
        );
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 3,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 20,
            mainAxisSpacing: 20,
            mainAxisExtent: 260,
          ),
          itemBuilder: (_, _) => Container(
            decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(16)),
          ),
        );
      },
    );
  }
}

class _OrgTheme {
  final Color headerBg;
  final Color border;
  final Color iconBg;
  final Color iconColor;
  final IconData icon;

  const _OrgTheme({
    required this.headerBg,
    required this.border,
    required this.iconBg,
    required this.iconColor,
    required this.icon,
  });
}

class _StatCardData {
  final String label;
  final String value;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final Color labelColor;
  final Color valueColor;

  const _StatCardData({
    required this.label,
    required this.value,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.labelColor,
    required this.valueColor,
  });
}
