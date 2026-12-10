import 'package:flutter/material.dart';
import '../../common/desktop_overview_card.dart';
import '../../../../core/services/ward_setup_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/translation_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../data/models/social_organization_model.dart';
import '../../../../data/repositories/social_organization_repository.dart';
import '../../../providers/language_provider.dart';
import '../../../screens/social_organizations/social_org_detail_screen.dart';
import '../../../screens/social_organizations/social_org_report_generator.dart';
import '../../../widgets/app_dropdown.dart';
import '../../../widgets/app_load_more_footer.dart';
import '../../common/desktop_modal_dialog.dart';

class DesktopNgoMandalsView extends ConsumerStatefulWidget {
  const DesktopNgoMandalsView({super.key});

  @override
  ConsumerState<DesktopNgoMandalsView> createState() => _DesktopNgoMandalsViewState();
}

class _DesktopNgoMandalsViewState extends ConsumerState<DesktopNgoMandalsView> {
  bool _loading = true;
  List<SocialOrganizationModel> _orgs = [];
  String _selectedType = 'All';
  String _searchTerm = '';
  String _statusFilter = 'all';
  int _displayedLimit = 20;

  List<SocialOrganizationModel> get _visibleOrgs =>
      _filteredOrgs.take(_displayedLimit).toList();

  @override
  void initState() {
    super.initState();
    _fetchOrganizations();
  }

  Future<void> _fetchOrganizations() async {
    setState(() => _loading = true);
    try {
      final repo = ref.read(socialOrgRepoProvider);
      final list = await repo.getOrganizations(type: _selectedType);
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

      final matchesStatus = _statusFilter == 'all' ||
          o.status.toLowerCase() == _statusFilter.toLowerCase();

      return matchesSearch && matchesStatus;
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
          en: 'Sports & Cricket Club',
          mr: 'क्रीडा व क्रिकेट क्लब',
          hi: 'खेल और क्रिकेट क्लब',
        );
      case 'ganpati_mandal':
        return AppTranslations.pick(
          lang,
          en: 'Festival Mandal',
          mr: 'गणपती मंडळ',
          hi: 'गणपति मंडल',
        );
      case 'navratri_mandal':
        return AppTranslations.pick(
          lang,
          en: 'Cultural Group',
          mr: 'नवरात्रौत्सव मंडळ',
          hi: 'सांस्कृतिक मंडल',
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

  void _showAddOrgModal({SocialOrganizationModel? item}) {
    final initialLang = ref.read(desktopLanguageProvider);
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
    final establishedController = TextEditingController(text: item?.establishedYear ?? '');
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

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => ValueListenableBuilder<String>(
        valueListenable: appLanguageValueNotifier,
        builder: (ctx, lang, _) => StatefulBuilder(
          builder: (ctx, setModalState) {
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
                    if (nameMain.isEmpty) {
                      setModalState(() {
                        formError = AppTranslations.pick(
                          lang,
                          en: 'Please enter organization name.',
                          mr: 'कृपया संस्थेचे नाव टाका.',
                          hi: 'कृपया संगठन का नाम दर्ज करें।',
                        );
                      });
                      return;
                    }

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
                          backgroundColor: const Color(0xFF16A34A),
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
                                if (val != null) setModalState(() => type = val);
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
                        onTap: () => setModalState(() => status = 'Active'),
                        child: Row(
                          children: [
                            Radio<String>(
                              value: 'Active',
                              groupValue: status,
                              activeColor: const Color(0xFF0284C7),
                              onChanged: (val) {
                                if (val != null) setModalState(() => status = val);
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
                        onTap: () => setModalState(() => status = 'Inactive'),
                        child: Row(
                          children: [
                            Radio<String>(
                              value: 'Inactive',
                              groupValue: status,
                              activeColor: const Color(0xFF0284C7),
                              onChanged: (val) {
                                if (val != null) setModalState(() => status = val);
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
                                    child: Text(
                                      '$evtTitle (${AppTranslations.formatDigits(evt.year, lang)})',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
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
    );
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

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          _buildHeader(filtered.length, lang),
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
                // Type Pills Row
                _buildTypePills(lang),
                const SizedBox(height: 16),

                // Search Row
                _buildSearchRow(lang),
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
                  const Icon(Icons.corporate_fare_rounded, size: 26, color: Color(0xFF0369A1)),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      AppTranslations.pick(
                        lang,
                        en: 'NGO & Mandals Info',
                        mr: 'NGO व मंडळ माहिती',
                        hi: 'एनजीओ और मंडल जानकारी',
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
                  en: 'Directory of NGOs, sports clubs, festival organizations and community trusts',
                  mr: 'एनजीओ, क्रीडा क्लब, उत्सव मंडळे आणि सामाजिक संस्थांची निर्देशिका',
                  hi: 'एनजीओ, स्पोर्ट्स क्लब, उत्सव मंडलों और सामुदायिक ट्रस्टों की निर्देशिका',
                ),
                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),

        // Actions Row matching SocialOrganizations.tsx
        Row(
          children: [
            // Download Report
            OutlinedButton.icon(
              onPressed: () {
                SocialOrgReportGenerator.generateAndPrintReport(
                  context: context,
                  organizations: _filteredOrgs,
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

            // Add Button
            ElevatedButton(
              onPressed: () => _showAddOrgModal(),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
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
                      en: 'Add Organization',
                      mr: 'संस्था जोडा',
                      hi: 'संगठन जोड़ें',
                    ),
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

  Widget _buildTypePills(String lang) {
    final types = [
      {'key': 'All', 'label': AppTranslations.getAll(lang)},
      {
        'key': 'ngo',
        'label': AppTranslations.pick(lang, en: 'NGO / Social Trust', mr: 'NGO / सामाजिक संस्था', hi: 'एनजीओ / सामाजिक ट्रस्ट'),
      },
      {
        'key': 'sports_cricket',
        'label': AppTranslations.pick(lang, en: 'Sports Club', mr: 'क्रीडा मंडळ', hi: 'स्पोर्ट्स क्लब'),
      },
      {
        'key': 'ganpati_mandal',
        'label': AppTranslations.pick(lang, en: 'Festival Committee', mr: 'उत्सव मंडळ', hi: 'उत्सव समिति'),
      },
      {
        'key': 'navratri_mandal',
        'label': AppTranslations.pick(lang, en: 'Cultural Association', mr: 'सांस्कृतिक मंडळ', hi: 'सांस्कृतिक संघ'),
      },
      {
        'key': 'other',
        'label': AppTranslations.pick(lang, en: 'Other', mr: 'इतर', hi: 'अन्य'),
      },
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: types.map((t) {
        final key = t['key']!;
        final label = t['label']!;
        final isSelected = _selectedType == key;

        return InkWell(
          onTap: () {
            setState(() {
              _selectedType = key;
              _displayedLimit = 20;
            });
            _fetchOrganizations();
          },
          borderRadius: BorderRadius.circular(100),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: isSelected ? const Color(0xFF0284C7) : Colors.white,
              borderRadius: BorderRadius.circular(100),
              border: Border.all(color: isSelected ? const Color(0xFF0284C7) : const Color(0xFFE2E8F0)),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isSelected ? Colors.white : const Color(0xFF475569),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildSearchRow(String lang) {
    return Row(
      children: [
        Expanded(
          child: Container(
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
                  en: 'Search organization by name, president or area...',
                  mr: 'संस्थेचे नाव, अध्यक्ष किंवा परिसराने शोधा...',
                  hi: 'संगठन, अध्यक्ष या क्षेत्र के नाम से खोजें...',
                ),
                hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF94A3B8)),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),

        // Status Filter
        AppDropdown<String>(
          value: _statusFilter,
          height: 44,
          width: 150,
          prefixIcon: const Icon(Icons.check_circle_outline, size: 16, color: Color(0xFF94A3B8)),
          backgroundColor: Colors.white,
          borderColor: const Color(0xFFE2E8F0),
          items: [
            DropdownMenuItem(
              value: 'all',
              child: Text(AppTranslations.pick(lang, en: 'All Status', mr: 'सर्व स्थिती', hi: 'सभी स्थिति')),
            ),
            DropdownMenuItem(
              value: 'Active',
              child: Text(AppTranslations.pick(lang, en: 'Active', mr: 'सक्रिय', hi: 'सक्रिय')),
            ),
            DropdownMenuItem(
              value: 'Inactive',
              child: Text(AppTranslations.pick(lang, en: 'Inactive', mr: 'निष्क्रिय', hi: 'निष्क्रिय')),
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
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          children: [
            const Icon(Icons.corporate_fare_outlined, size: 48, color: Color(0xFFCBD5E1)),
            const SizedBox(height: 12),
            Text(
              AppTranslations.pick(
                lang,
                en: 'No organizations found',
                mr: 'कोणत्याही संस्था आढळल्या नाहीत',
                hi: 'कोई संगठन नहीं मिला',
              ),
              style: const TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w500),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth < 650 ? 2 : 3;
        final cardWidth = (constraints.maxWidth - (crossAxisCount - 1) * 20) / crossAxisCount;

        return Wrap(
          spacing: 20,
          runSpacing: 20,
          children: items.map((item) {
            final estYearStr = AppTranslations.formatDigits(
              item.establishedYear.isNotEmpty ? item.establishedYear : '-',
              lang,
            );
            final membersStr = AppTranslations.formatDigits(item.membersCount, lang);
            final isActive = item.status.toLowerCase() != 'inactive';

            return SizedBox(
              width: cardWidth,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => SocialOrgDetailScreen(organization: item)),
                  ).then((_) => _fetchOrganizations());
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: const [BoxShadow(color: Color(0x04000000), blurRadius: 4, offset: Offset(0, 1))],
                  ),
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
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
                                _orgTypeLabel(item.type, lang),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0369A1)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: isActive ? const Color(0xFFDCFCE7) : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              isActive
                                  ? AppTranslations.pick(lang, en: 'Active', mr: 'सक्रिय', hi: 'सक्रिय')
                                  : AppTranslations.pick(lang, en: 'Inactive', mr: 'निष्क्रिय', hi: 'निष्क्रिय'),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: isActive ? const Color(0xFF15803D) : const Color(0xFF64748B),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Title
                      AppTranslatedText(
                        _orgNameFor(item, lang),
                        targetLanguage: lang,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                      ),
                      const SizedBox(height: 6),

                      // Area
                      if (item.area.trim().isNotEmpty) ...[
                        Row(
                          children: [
                            const Icon(Icons.location_on_outlined, size: 14, color: Color(0xFF94A3B8)),
                            const SizedBox(width: 4),
                            Expanded(
                              child: AppTranslatedText(
                                AppTranslations.getAreaName(item.area.trim(), lang),
                                targetLanguage: lang,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                      ],

                      // President
                      Row(
                        children: [
                          const Icon(Icons.person_outline_rounded, size: 14, color: Color(0xFF94A3B8)),
                          const SizedBox(width: 4),
                          Text(
                            AppTranslations.pick(lang, en: 'President: ', mr: 'अध्यक्ष: ', hi: 'अध्यक्ष: '),
                            style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                          ),
                          Flexible(
                            child: item.presidentName.trim().isNotEmpty
                                ? AppTranslatedText(
                                    item.presidentName,
                                    isName: true,
                                    targetLanguage: lang,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                                  )
                                : Text(
                                    AppTranslations.pick(lang, en: 'Not recorded', mr: 'नोंद नाही', hi: 'दर्ज नहीं'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                                  ),
                          ),
                          if (item.presidentMobile.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Text(
                              '(${AppTranslations.formatDigits(item.presidentMobile, lang)})',
                              style: const TextStyle(fontSize: 11, color: Color(0xFF16A34A), fontWeight: FontWeight.w600),
                            ),
                          ],
                        ],
                      ),

                      if (item.eventsConducted.isNotEmpty || item.establishedYear.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          children: [
                            if (item.establishedYear.isNotEmpty)
                              Text(
                                AppTranslations.pick(lang, en: 'Est: $estYearStr', mr: 'स्थापना: $estYearStr', hi: 'स्थापित: $estYearStr'),
                                style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                              ),
                            if (item.eventsConducted.isNotEmpty)
                              Text(
                                '${AppTranslations.formatDigits('${item.eventsConducted.length}', lang)} ${AppTranslations.pick(lang, en: 'Events', mr: 'कार्यक्रम', hi: 'कार्यक्रम')}',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF0284C7)),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),

                      // Bottom Action Buttons
                      Container(
                        padding: const EdgeInsets.only(top: 8),
                        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFF1F5F9)))),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Members: $membersStr',
                                mr: 'सदस्य: $membersStr',
                                hi: 'सदस्य: $membersStr',
                              ),
                              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                            ),
                            Row(
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined, size: 16),
                                  tooltip: AppTranslations.pick(lang, en: 'Edit', mr: 'संपादित करा', hi: 'संपादित करें'),
                                  onPressed: () => _showAddOrgModal(item: item),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, size: 16, color: Color(0xFFDC2626)),
                                  tooltip: AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'हटाएं'),
                                  onPressed: () => _showDeleteConfirm(item),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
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
        final crossAxisCount = constraints.maxWidth < 650 ? 2 : 3;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 6,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 20,
            mainAxisSpacing: 20,
            mainAxisExtent: 240,
          ),
          itemBuilder: (_, _) => Container(
            decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(20)),
          ),
        );
      },
    );
  }
}
