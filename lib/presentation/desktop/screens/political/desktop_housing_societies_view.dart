import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../common/desktop_overview_card.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/translation_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../data/models/housing_society_model.dart';
import '../../../../data/repositories/housing_society_repository.dart';
import '../../../providers/language_provider.dart';
import '../../../screens/housing_societies/housing_society_detail_screen.dart';
import '../../../screens/housing_societies/housing_society_report_generator.dart';
import '../../../widgets/app_dropdown.dart';
import '../../../widgets/app_load_more_footer.dart';
import '../../common/desktop_modal_dialog.dart';

class DesktopHousingSocietiesView extends ConsumerStatefulWidget {
  const DesktopHousingSocietiesView({super.key});

  @override
  ConsumerState<DesktopHousingSocietiesView> createState() => _DesktopHousingSocietiesViewState();
}

class _DesktopHousingSocietiesViewState extends ConsumerState<DesktopHousingSocietiesView> {
  bool _loading = true;
  List<HousingSocietyModel> _societies = [];
  String _searchTerm = '';
  String _selectedArea = 'All';
  String _statusFilter = 'all';
  List<String> _availableAreas = ['All'];
  int _displayedLimit = 20;

  List<HousingSocietyModel> get _visibleSocieties =>
      _filteredSocieties.take(_displayedLimit).toList();

  @override
  void initState() {
    super.initState();
    _fetchSocieties();
  }

  Future<void> _fetchSocieties() async {
    setState(() => _loading = true);
    try {
      final repo = ref.read(housingSocietyRepoProvider);
      final list = await repo.getSocieties();
      final areas = await repo.getUniqueAreas();

      if (mounted) {
        setState(() {
          _societies = list;
          _availableAreas = areas;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _societies = [];
          _loading = false;
        });
      }
    }
  }

  List<HousingSocietyModel> get _filteredSocieties {
    final normalizedSearch = AppTranslations.normalizeAsciiDigits(_searchTerm).trim().toLowerCase();

    return _societies.where((s) {
      final matchesSearch = normalizedSearch.isEmpty ||
          s.name.toLowerCase().contains(normalizedSearch) ||
          (s.nameMarathi?.toLowerCase().contains(normalizedSearch) ?? false) ||
          (s.nameEnglish?.toLowerCase().contains(normalizedSearch) ?? false) ||
          s.chairmanName.toLowerCase().contains(normalizedSearch) ||
          s.secretaryName.toLowerCase().contains(normalizedSearch) ||
          AppTranslations.normalizeAsciiDigits(s.chairmanMobile).contains(normalizedSearch) ||
          AppTranslations.normalizeAsciiDigits(s.secretaryMobile).contains(normalizedSearch) ||
          s.area.toLowerCase().contains(normalizedSearch);

      final matchesArea = _selectedArea == 'All' || s.area.toLowerCase() == _selectedArea.toLowerCase();
      final matchesStatus = _statusFilter == 'all' || s.status.toLowerCase() == _statusFilter.toLowerCase();

      return matchesSearch && matchesArea && matchesStatus;
    }).toList();
  }

  void _showAddEditModal({HousingSocietyModel? item}) {
    final initialLang = ref.read(desktopLanguageProvider);
    final nameEnController = TextEditingController(text: item?.nameEnglish ?? item?.name ?? '');
    final nameMrController = TextEditingController(text: item?.nameMarathi ?? item?.name ?? '');
    final areaController = TextEditingController(text: item?.area ?? '');
    final addressController = TextEditingController(text: item?.address ?? '');
    final chairmanController = TextEditingController(text: item?.chairmanName ?? '');
    final chairMobileController = TextEditingController(
      text: item != null ? AppTranslations.normalizeAsciiDigits(item.chairmanMobile) : '',
    );
    final secretaryController = TextEditingController(text: item?.secretaryName ?? '');
    final secMobileController = TextEditingController(
      text: item != null ? AppTranslations.normalizeAsciiDigits(item.secretaryMobile) : '',
    );
    final voterCountController = TextEditingController(
      text: (item != null && item.voterCount > 0)
          ? AppTranslations.formatDigits(item.voterCount, initialLang)
          : '',
    );
    final favVoterController = TextEditingController(
      text: (item != null && item.favourableVoterCount > 0)
          ? AppTranslations.formatDigits(item.favourableVoterCount, initialLang)
          : '',
    );
    final notesController = TextEditingController(text: item?.notes ?? '');
    String status = (item?.status == 'Inactive') ? 'Inactive' : 'Active';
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
                      en: 'Register New Housing Society',
                      mr: 'नवीन सोसायटीची नोंदणी करा',
                      hi: 'नई हाउसिंग सोसायटी पंजीकृत करें',
                    )
                  : AppTranslations.pick(
                      lang,
                      en: 'Edit Society Details',
                      mr: 'सोसायटी माहिती सुधारणा',
                      hi: 'सोसायटी विवरण संपादित करें',
                    ),
              subtitle: AppTranslations.pick(
                lang,
                en: 'Input executive contacts, address, and voter metric data',
                mr: 'चेअरमन, सेक्रेटरी संपर्क व मतदार संख्यांची नोंद करा',
                hi: 'पदाधिकारी संपर्क, पता और मतदाता संख्या दर्ज करें',
              ),
              icon: Icons.domain_rounded,
              width: 650,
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
                          en: 'Please enter society name.',
                          mr: 'कृपया सोसायटीचे नाव टाका.',
                          hi: 'कृपया सोसायटी का नाम दर्ज करें।',
                        );
                      });
                      return;
                    }

                    final vCount = int.tryParse(
                          AppTranslations.normalizeAsciiDigits(voterCountController.text.trim()),
                        ) ??
                        0;
                    final favCount = int.tryParse(
                          AppTranslations.normalizeAsciiDigits(favVoterController.text.trim()),
                        ) ??
                        0;

                    if (favCount > vCount) {
                      setModalState(() {
                        formError = AppTranslations.pick(
                          lang,
                          en: 'Favourable voters cannot exceed total voters!',
                          mr: 'फेवर मतदार संख्या एकूण मतदार संख्येपेक्षा जास्त असू शकत नाही!',
                          hi: 'अनुकूल मतदाता कुल मतदाताओं से अधिक नहीं हो सकते!',
                        );
                      });
                      return;
                    }

                    final cleanChairMobile = AppTranslations.normalizeAsciiDigits(chairMobileController.text.trim())
                        .replaceAll(RegExp(r'[^0-9]'), '');
                    final cleanSecMobile = AppTranslations.normalizeAsciiDigits(secMobileController.text.trim())
                        .replaceAll(RegExp(r'[^0-9]'), '');

                    final newSoc = HousingSocietyModel(
                      id: item?.id ?? '',
                      tenantId: item?.tenantId,
                      name: nameMain,
                      nameMarathi: rawMr.isNotEmpty ? rawMr : nameMain,
                      nameEnglish: rawEn.isNotEmpty ? rawEn : nameMain,
                      area: areaController.text.trim(),
                      address: addressController.text.trim(),
                      chairmanName: chairmanController.text.trim(),
                      chairmanMobile: cleanChairMobile,
                      secretaryName: secretaryController.text.trim(),
                      secretaryMobile: cleanSecMobile,
                      voterCount: vCount,
                      favourableVoterCount: favCount,
                      notes: notesController.text.trim(),
                      status: status,
                      createdAt: item?.createdAt,
                    );

                    setModalState(() {
                      isSaving = true;
                      formError = null;
                    });

                    try {
                      final messenger = ScaffoldMessenger.of(context);
                      final repo = ref.read(housingSocietyRepoProvider);
                      if (item == null) {
                        await repo.addSociety(newSoc);
                      } else {
                        await repo.updateSociety(newSoc);
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (!mounted) return;
                      _fetchSocieties();
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            item == null
                                ? AppTranslations.pick(
                                    lang,
                                    en: 'Society registered successfully!',
                                    mr: 'नवीन सोसायटी नोंदणी यशस्वी झाली!',
                                    hi: 'सोसायटी सफलतापूर्वक पंजीकृत हो गई!',
                                  )
                                : AppTranslations.pick(
                                    lang,
                                    en: 'Society updated successfully!',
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

                  // Society Name (English & Marathi) matching Web HousingSocieties.tsx
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Society Name (English)',
                                mr: 'सोसायटीचे नाव (इंग्रजी)',
                                hi: 'सोसायटी का नाम (अंग्रेजी)',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: nameEnController,
                              onChanged: (_) {
                                if (formError != null) setModalState(() => formError = null);
                              },
                              decoration: desktopInputDecoration(hintText: 'e.g. Gokuldham CHS'),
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
                                en: 'Society Name (Marathi) *',
                                mr: 'सोसायटीचे नाव (मराठी) *',
                                hi: 'सोसायटी का नाम (मराठी) *',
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
                                  en: 'e.g. गोकुळधाम सोसायटी',
                                  mr: 'उदा. गोकुळधाम सोसायटी',
                                  hi: 'उदा. गोकुलधाम सोसायटी',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Area & Detailed Address matching Web HousingSocieties.tsx
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Area / Neighborhood',
                                mr: 'परिसर / गल्ली भाग',
                                hi: 'क्षेत्र / मोहल्ला',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: areaController,
                              decoration: desktopInputDecoration(
                                hintText: AppTranslations.pick(
                                  lang,
                                  en: 'e.g. Shanti Nagar',
                                  mr: 'उदा. शांती नगर',
                                  hi: 'उदा. शांति नगर',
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
                              AppTranslations.pick(
                                lang,
                                en: 'Detailed Address',
                                mr: 'सोसायटी पत्ता',
                                hi: 'विस्तृत पता',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: addressController,
                              decoration: desktopInputDecoration(
                                hintText: AppTranslations.pick(
                                  lang,
                                  en: 'e.g. Plot 12, Road 5',
                                  mr: 'उदा. प्लॉट १२, रोड ५',
                                  hi: 'उदा. प्लॉट १२, रोड ५',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Chairman Name & Mobile
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Chairman Name',
                                mr: 'चेअरमन नाव',
                                hi: 'चेयरमैन का नाम',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: chairmanController,
                              decoration: desktopInputDecoration(
                                hintText: AppTranslations.pick(
                                  lang,
                                  en: 'e.g. Ashok Bhide',
                                  mr: 'उदा. अशोक भिडे',
                                  hi: 'उदा. अशोक भिड़े',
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
                              AppTranslations.pick(
                                lang,
                                en: 'Chairman Mobile',
                                mr: 'चेअरमन मोबाईल',
                                hi: 'चेयरमैन मोबाइल',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: chairMobileController,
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

                  // Secretary Name & Mobile
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Secretary Name',
                                mr: 'सेक्रेटरी नाव',
                                hi: 'सचिव का नाम',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: secretaryController,
                              decoration: desktopInputDecoration(
                                hintText: AppTranslations.pick(
                                  lang,
                                  en: 'e.g. Aatmaram Bhide',
                                  mr: 'उदा. आत्माराम भिडे',
                                  hi: 'उदा. आत्माराम भिड़े',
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
                              AppTranslations.pick(
                                lang,
                                en: 'Secretary Mobile',
                                mr: 'सेक्रेटरी मोबाईल',
                                hi: 'सचिव मोबाइल',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: secMobileController,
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

                  // Total Voters & Favourable Voters
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Total Voters Count',
                                mr: 'एकूण मतदार संख्या',
                                hi: 'कुल मतदाता संख्या',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: voterCountController,
                              keyboardType: TextInputType.number,
                              onChanged: (_) {
                                if (formError != null) setModalState(() => formError = null);
                              },
                              decoration: desktopInputDecoration(
                                hintText: AppTranslations.pick(lang, en: 'e.g. 150', mr: 'उदा. १५०', hi: 'उदा. १५०'),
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
                                en: 'Favourable Voters Count',
                                mr: 'फेवर मतदार संख्या (आपले समर्थक)',
                                hi: 'अनुकूल मतदाता संख्या (समर्थक)',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: favVoterController,
                              keyboardType: TextInputType.number,
                              onChanged: (_) {
                                if (formError != null) setModalState(() => formError = null);
                              },
                              decoration: desktopInputDecoration(
                                hintText: AppTranslations.pick(lang, en: 'e.g. 100', mr: 'उदा. १००', hi: 'उदा. १००'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Notes / Grievances
                  Text(
                    AppTranslations.pick(
                      lang,
                      en: 'Society Grievances / Special Notes',
                      mr: 'सोसायटीमधील प्रमुख समस्या / विशेष नोंदी',
                      hi: 'सोसायटी की प्रमुख समस्याएं / विशेष नोट्स',
                    ),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: notesController,
                    maxLines: 3,
                    decoration: desktopInputDecoration(
                      hintText: AppTranslations.pick(
                        lang,
                        en: 'e.g. Potholes on entryway, streetlights non-functional, water line needs work...',
                        mr: 'उदा. कचरा समस्या, पाणी वेळेवर न मिळणे, रस्ते खराब असणे...',
                        hi: 'उदा. कचरा समस्या, समय पर पानी न मिलना, सड़क मरम्मत...',
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Status Selection matching Web HousingSocieties.tsx
                  Row(
                    children: [
                      Text(
                        AppTranslations.pick(lang, en: 'Status:', mr: 'सोसायटी स्थिती:', hi: 'सोसायटी की स्थिति:'),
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
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  void _showDeleteConfirm(HousingSocietyModel item) {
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
              en: 'Delete Society',
              mr: 'सोसायटी हटवायची का?',
              hi: 'सोसायटी हटाएं?',
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppTranslations.pick(
                  lang,
                  en: 'Are you sure you want to delete this society?',
                  mr: 'तुम्हाला खात्री आहे की तुम्ही ही सोसायटी हटवू इच्छिता?',
                  hi: 'क्या आप वाकई इस सोसायटी को हटाना चाहते हैं?',
                ),
              ),
              const SizedBox(height: 8),
              AppTranslatedText(
                item.displayNameFor(lang),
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
                final repo = ref.read(housingSocietyRepoProvider);
                await repo.deleteSociety(item.id);
                if (ctx.mounted) Navigator.pop(ctx);
                _fetchSocieties();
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
    final filtered = _filteredSocieties;
    final visible = _visibleSocieties;
    final totalVoters = filtered.fold<int>(0, (sum, s) => sum + s.voterCount);
    final favVoters = filtered.fold<int>(0, (sum, s) => sum + s.favourableVoterCount);
    final avgSupport = totalVoters > 0 ? ((favVoters / totalVoters) * 100).round() : 0;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          _buildHeader(filtered.length, lang),
          const SizedBox(height: 20),

          // 4 Stats Cards
          _buildStatsRow(filtered.length, totalVoters, favVoters, avgSupport, lang),
          const SizedBox(height: 24),

          DesktopOverviewCard(
            title: AppTranslations.pick(
              lang,
              en: 'Housing Societies Overview',
              mr: 'सोसायटी आढावा',
              hi: 'हाउसिंग सोसायटी अवलोकन',
            ),
            count: filtered.length,
            lang: lang,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Filter bar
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
                    label: AppTranslations.pick(lang, en: 'societies', mr: 'सोसायटी', hi: 'सोसायटियाँ'),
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
                  const Icon(Icons.home_work_outlined, size: 26, color: Color(0xFF0369A1)),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Housing Societies',
                        mr: 'गृहनिर्माण सोसायट्या',
                        hi: 'हाउसिंग सोसायटियां',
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
                  en: 'Co-operative housing societies, chairpersons, secretaries and voter outreach',
                  mr: 'सहकारी गृहनिर्माण संस्था, चेअरमन, सेक्रेटरी आणि मतदार संपर्क',
                  hi: 'सहकारी आवास समितियां, अध्यक्ष, सचिव और मतदाता संपर्क',
                ),
                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),

        // Actions Row matching HousingSocieties.tsx
        Row(
          children: [
            // Download Report
            OutlinedButton.icon(
              onPressed: () {
                HousingSocietyReportGenerator.generateAndPrintReport(
                  context: context,
                  societies: _filteredSocieties,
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
              onPressed: () => _showAddEditModal(),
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
                      en: 'Register Society',
                      mr: 'सोसायटी नोंदवा',
                      hi: 'सोसायटी पंजीकृत करें',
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

  Widget _buildStatsRow(int totalSoc, int totalVoters, int favVoters, int avgSupport, String lang) {
    return Row(
      children: [
        Expanded(
          child: _buildMetricCard(
            AppTranslations.pick(lang, en: 'Total Societies', mr: 'एकूण सोसायट्या', hi: 'कुल सोसायटियाँ'),
            AppTranslations.formatDigits(totalSoc, lang),
            Icons.apartment_rounded,
            const Color(0xFF4F46E5),
            const Color(0xFFEEF2FF),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildMetricCard(
            AppTranslations.pick(lang, en: 'Total Voters', mr: 'एकूण मतदार', hi: 'कुल मतदाता'),
            AppTranslations.formatDigits(totalVoters, lang),
            Icons.people_alt_outlined,
            const Color(0xFF0284C7),
            const Color(0xFFF0F9FF),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildMetricCard(
            AppTranslations.pick(lang, en: 'Favourable Voters', mr: 'अनुकूल मतदार', hi: 'अनुकूल मतदाता'),
            AppTranslations.formatDigits(favVoters, lang),
            Icons.how_to_reg_rounded,
            const Color(0xFF16A34A),
            const Color(0xFFF0FDF4),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildMetricCard(
            AppTranslations.pick(lang, en: 'Support Rate', mr: 'समर्थन प्रमाण', hi: 'समर्थन दर'),
            AppTranslations.formatDigits('$avgSupport%', lang),
            Icons.pie_chart_outline_rounded,
            const Color(0xFF9333EA),
            const Color(0xFFFAF5FF),
          ),
        ),
      ],
    );
  }

  Widget _buildMetricCard(String title, String value, IconData icon, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [BoxShadow(color: Color(0x04000000), blurRadius: 4, offset: Offset(0, 1))],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
            child: Icon(icon, color: color, size: 24),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar(String lang) {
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
                  en: 'Search society by name, chairman or secretary...',
                  mr: 'सोसायटीचे नाव, चेअरमन किंवा सेक्रेटरी शोधा...',
                  hi: 'सोसायटी, चेयरमैन या सचिव के नाम से खोजें...',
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

        // Area Filter
        AppDropdown<String>(
          value: _availableAreas.contains(_selectedArea) ? _selectedArea : 'All',
          height: 40,
          width: 170,
          prefixIcon: const Icon(Icons.location_on_outlined, size: 16, color: Color(0xFF94A3B8)),
          backgroundColor: Colors.white,
          borderColor: const Color(0xFFE2E8F0),
          items: _availableAreas.map((a) {
            return DropdownMenuItem(
              value: a,
              child: Text(a == 'All' ? AppTranslations.getAllAreas(lang) : AppTranslations.getAreaName(a, lang)),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() {
                _selectedArea = val;
                _displayedLimit = 20;
              });
            }
          },
        ),
        const SizedBox(width: 12),

        // Status Filter
        AppDropdown<String>(
          value: _statusFilter,
          height: 40,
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

  Widget _buildCardGrid(List<HousingSocietyModel> items, String lang) {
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
            const Icon(Icons.home_work_outlined, size: 48, color: Color(0xFFCBD5E1)),
            const SizedBox(height: 12),
            Text(
              AppTranslations.pick(
                lang,
                en: 'No housing societies found',
                mr: 'कोणत्याही गृहनिर्माण सोसायट्या आढळल्या नाहीत',
                hi: 'कोई हाउसिंग सोसायटी नहीं मिली',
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
            final pctStr = AppTranslations.formatDigits('${item.supportPercentage}%', lang);
            final favStr = AppTranslations.formatDigits(item.favourableVoterCount, lang);
            final totalStr = AppTranslations.formatDigits(item.voterCount, lang);
            final otherStr = AppTranslations.formatDigits(item.otherVotersCount, lang);
            final hasArea = item.area.trim().isNotEmpty;

            return SizedBox(
              width: cardWidth,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => HousingSocietyDetailScreen(society: item)),
                  ).then((_) => _fetchSocieties());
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
                          if (hasArea)
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(color: const Color(0xFFF0F9FF), borderRadius: BorderRadius.circular(4)),
                                child: AppTranslatedText(
                                  AppTranslations.getAreaName(item.area.trim(), lang),
                                  targetLanguage: lang,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0369A1)),
                                ),
                              ),
                            )
                          else
                            const SizedBox.shrink(),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(100)),
                            child: Text(
                              AppTranslations.pick(
                                lang,
                                en: '$pctStr Favourable',
                                mr: '$pctStr अनुकूल',
                                hi: '$pctStr अनुकूल',
                              ),
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF15803D)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Title
                      AppTranslatedText(
                        item.displayNameFor(lang),
                        targetLanguage: lang,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                      ),
                      if (item.address.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        AppTranslatedText(
                          item.address.trim(),
                          targetLanguage: lang,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                        ),
                      ],
                      const SizedBox(height: 10),

                      // Chairman
                      Row(
                        children: [
                          const Icon(Icons.person_outline_rounded, size: 14, color: Color(0xFF64748B)),
                          const SizedBox(width: 4),
                          Text(
                            AppTranslations.pick(lang, en: 'Chairman: ', mr: 'चेअरमन: ', hi: 'चेयरमैन: '),
                            style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                          ),
                          Flexible(
                            child: item.chairmanName.trim().isNotEmpty
                                ? AppTranslatedText(
                                    item.chairmanName,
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
                          if (item.chairmanMobile.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Text(
                              '(${AppTranslations.formatDigits(item.chairmanMobile, lang)})',
                              style: const TextStyle(fontSize: 11, color: Color(0xFF16A34A)),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),

                      // Secretary
                      Row(
                        children: [
                          const Icon(Icons.badge_outlined, size: 14, color: Color(0xFF64748B)),
                          const SizedBox(width: 4),
                          Text(
                            AppTranslations.pick(lang, en: 'Secretary: ', mr: 'सेक्रेटरी: ', hi: 'सचिव: '),
                            style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                          ),
                          Flexible(
                            child: item.secretaryName.trim().isNotEmpty
                                ? AppTranslatedText(
                                    item.secretaryName,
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
                          if (item.secretaryMobile.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Text(
                              '(${AppTranslations.formatDigits(item.secretaryMobile, lang)})',
                              style: const TextStyle(fontSize: 11, color: Color(0xFF16A34A)),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Voter progress
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Voters: $favStr / $totalStr',
                              mr: 'मतदार: $favStr / $totalStr',
                              hi: 'मतदाता: $favStr / $totalStr',
                            ),
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                          ),
                          Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Other: $otherStr',
                              mr: 'इतर: $otherStr',
                              hi: 'अन्य: $otherStr',
                            ),
                            style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(100),
                        child: LinearProgressIndicator(
                          value: item.voterCount > 0 ? (item.favourableVoterCount / item.voterCount).clamp(0.0, 1.0) : 0,
                          backgroundColor: const Color(0xFFF1F5F9),
                          valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF16A34A)),
                          minHeight: 6,
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Bottom Action Buttons
                      Container(
                        padding: const EdgeInsets.only(top: 8),
                        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFF1F5F9)))),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              item.status == 'Active'
                                  ? AppTranslations.pick(lang, en: 'Active Society', mr: 'सक्रिय सोसायटी', hi: 'सक्रिय सोसायटी')
                                  : AppTranslations.pick(lang, en: 'Inactive', mr: 'निष्क्रिय', hi: 'निष्क्रिय'),
                              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                            ),
                            Row(
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined, size: 16),
                                  tooltip: AppTranslations.pick(lang, en: 'Edit', mr: 'संपादित करा', hi: 'संपादित करें'),
                                  onPressed: () => _showAddEditModal(item: item),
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
            mainAxisExtent: 260,
          ),
          itemBuilder: (_, _) => Container(
            decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(20)),
          ),
        );
      },
    );
  }
}
