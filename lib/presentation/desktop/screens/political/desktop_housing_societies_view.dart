import 'dart:async';
import 'package:flutter/material.dart';
import 'package:nagarsevak_mobile/core/services/form_draft_service.dart';
import 'package:nagarsevak_mobile/presentation/providers/tenant_provider.dart';
import 'package:nagarsevak_mobile/presentation/widgets/draft_status_banner.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../common/desktop_overview_card.dart';
import '../../common/desktop_responsive.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/realtime_sync_service.dart';
import '../../../../core/services/translation_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/housing_society_model.dart';
import '../../../../data/repositories/housing_society_repository.dart';
import '../../../providers/language_provider.dart';
import '../../../screens/housing_societies/housing_society_detail_screen.dart';
import '../../../screens/housing_societies/housing_society_report_generator.dart';
import '../../../widgets/app_dropdown.dart';
import '../../../widgets/app_load_more_footer.dart';
import '../../../widgets/app_required_fields_dialog.dart';
import '../../common/desktop_modal_dialog.dart';
import 'package:url_launcher/url_launcher.dart';

class DesktopHousingSocietiesView extends ConsumerStatefulWidget {
  const DesktopHousingSocietiesView({super.key});

  @override
  ConsumerState<DesktopHousingSocietiesView> createState() => _DesktopHousingSocietiesViewState();
}

class _DesktopHousingSocietiesViewState extends ConsumerState<DesktopHousingSocietiesView>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['housing_societies'];

  @override
  void onRealtimeSync() => _fetchSocieties(showLoading: false);
  bool _loading = true;
  List<HousingSocietyModel> _societies = [];
  String _searchTerm = '';
  String _selectedArea = 'All';
  String _statusFilter = 'all';
  List<String> _availableAreas = ['All'];
  String? _copiedId;
  Timer? _copyTimer;
  int _displayedLimit = 20;

  List<HousingSocietyModel> get _visibleSocieties =>
      _filteredSocieties.take(_displayedLimit).toList();

  @override
  void initState() {
    super.initState();
    _fetchSocieties();
  }

  @override
  void dispose() {
    _copyTimer?.cancel();
    super.dispose();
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

  Future<void> _fetchSocieties({bool showLoading = true}) async {
    if (showLoading) setState(() => _loading = true);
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

    final initialStatus = status;
    final draft = FormDraftBinding(
      draftKey: item == null ? 'housing_society_form' : 'housing_society_edit_${item.id}',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'nameEn': nameEnController,
        'nameMr': nameMrController,
        'area': areaController,
        'addr': addressController,
        'chairName': chairmanController,
        'chairPhone': chairMobileController,
        'secName': secretaryController,
        'secPhone': secMobileController,
        'voters': voterCountController,
        'favVoters': favVoterController,
        'notes': notesController,
      },
      extraValues: () => {'status': status},
      restoreExtra: (extra) {
        if (extra['status'] is String && extra['status'].toString().isNotEmpty) {
          status = extra['status'].toString();
        }
      },
      hasExtraChanges: () => status != initialStatus,
      resetExtra: () => status = initialStatus,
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
                    final ok = await validateAndShowRequiredPopup(
                      ctx,
                      lang: lang,
                      fields: [
                        RequiredFieldCheck(
                          AppTranslations.pick(
                            lang,
                            en: 'Society Name (Marathi)',
                            mr: 'सोसायटीचे नाव (मराठी)',
                            hi: 'सोसायटी का नाम (मराठी)',
                          ),
                          nameMain.isEmpty,
                        ),
                      ],
                    );
                    if (!ok) return;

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
                      await draft.markSubmitted();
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
                  const Icon(Icons.home_outlined, size: 28, color: Color(0xFF0284C7)),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Housing Societies Chairman & Voter Registry',
                        mr: 'सोसायटी, अध्यक्ष-सचिव व मतदार माहिती',
                        hi: 'हाउसिंग सोसायटी अध्यक्ष, सचिव एवं मतदाता रजिस्ट्री',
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
                  en: 'Track housing society executives, contact details, total voter count, and favourable support metric',
                  mr: 'सहकारी गृहनिर्माण सोसायट्यांचे चेअरमन, सेक्रेटरी संपर्क आणि मतदार संख्यांचे विश्लेषण',
                  hi: 'सहकारी आवास समितियों के अध्यक्ष, सचिव संपर्क, कुल मतदाता संख्या और समर्थन विश्लेषण',
                ),
                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),

        // Actions Row matching HousingSocieties.tsx
        Row(
          children: [
            // Download PDF
            OutlinedButton.icon(
              onPressed: () {
                HousingSocietyReportGenerator.generateAndPrintReport(
                  context: context,
                  societies: _filteredSocieties,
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

            // Add Button
            ElevatedButton(
              onPressed: () => _showAddEditModal(),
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
                      en: 'Register New Society',
                      mr: 'नवीन सोसायटी नोंदवा',
                      hi: 'नई सोसायटी पंजीकृत करें',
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

  Widget _buildStatsRow(int totalSoc, int totalVoters, int favVoters, int avgSupport, String lang) {
    final cards = [
      _SocietyStatData(
        label: AppTranslations.pick(lang, en: 'Total Societies', mr: 'एकूण सोसायट्या', hi: 'कुल सोसायटियाँ'),
        value: AppTranslations.formatDigits(totalSoc, lang),
        icon: Icons.apartment_rounded,
        iconBg: const Color(0xFFF0F9FF),
        iconColor: const Color(0xFF0284C7),
        labelColor: const Color(0xFF94A3B8),
        valueColor: const Color(0xFF1E293B),
      ),
      _SocietyStatData(
        label: AppTranslations.pick(lang, en: 'Total Voters', mr: 'एकूण मतदार', hi: 'कुल मतदाता'),
        value: AppTranslations.formatDigits(totalVoters, lang),
        icon: Icons.groups_rounded,
        iconBg: const Color(0xFFF0F9FF),
        iconColor: const Color(0xFF0284C7),
        labelColor: const Color(0xFF64748B),
        valueColor: const Color(0xFF0F172A),
      ),
      _SocietyStatData(
        label: AppTranslations.pick(lang, en: 'Favourable Voters', mr: 'फेवर मतदार', hi: 'अनुकूल मतदाता'),
        value: AppTranslations.formatDigits(favVoters, lang),
        icon: Icons.check_circle_outline_rounded,
        iconBg: const Color(0xFFF0F9FF),
        iconColor: const Color(0xFF0284C7),
        labelColor: const Color(0xFF64748B),
        valueColor: const Color(0xFF0284C7),
      ),
      _SocietyStatData(
        label: AppTranslations.pick(lang, en: 'Support Rating', mr: 'अंदाजे पाठिंबा', hi: 'अनुमानित समर्थन'),
        value: AppTranslations.formatDigits('$avgSupport%', lang),
        icon: Icons.trending_up_rounded,
        iconBg: const Color(0xFFF0F9FF),
        iconColor: const Color(0xFF0284C7),
        labelColor: const Color(0xFF64748B),
        valueColor: const Color(0xFF0284C7),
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
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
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
                  en: 'Search by society, chairman, secretary, area...',
                  mr: 'सोसायटीचे नाव, अध्यक्ष, सचिव किंवा परिसर याद्वारे शोधा...',
                  hi: 'सोसायटी, चेयरमैन, सचिव या क्षेत्र द्वारा खोजें...',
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

        // Area Filter
        AppDropdown<String>(
          value: _availableAreas.contains(_selectedArea) ? _selectedArea : 'All',
          height: 44,
          width: 190,
          prefixIcon: const Icon(Icons.location_on_outlined, size: 16, color: Color(0xFF94A3B8)),
          backgroundColor: Colors.white,
          borderColor: const Color(0xFFE2E8F0),
          items: _availableAreas.map((a) {
            return DropdownMenuItem(
              value: a,
              child: Text(
                a == 'All' ? AppTranslations.getAllAreas(lang) : AppTranslations.getAreaName(a, lang),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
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
        const SizedBox(width: 10),

        // Status Filter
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

  Widget _buildCardGrid(List<HousingSocietyModel> items, String lang) {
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
            const Icon(Icons.home_work_outlined, size: 48, color: Color(0xFFCBD5E1)),
            const SizedBox(height: 12),
            Text(
              AppTranslations.pick(
                lang,
                en: 'No housing societies found.',
                mr: 'कोणतीही सोसायटी सापडली नाही.',
                hi: 'कोई हाउसिंग सोसायटी नहीं मिली।',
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
            final pctStr = AppTranslations.formatDigits('${item.supportPercentage}%', lang);
            final favStr = AppTranslations.formatDigits(item.favourableVoterCount, lang);
            final totalStr = AppTranslations.formatDigits(item.voterCount, lang);
            final isActive = item.status.toLowerCase() != 'inactive';
            final chairCopied = _copiedId == '${item.id}-c';
            final secCopied = _copiedId == '${item.id}-s';

            return SizedBox(
              width: cardWidth,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                  boxShadow: const [BoxShadow(color: Color(0x06000000), blurRadius: 6, offset: Offset(0, 2))],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Card Header matching HousingSocieties.tsx lines 500-532
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFFF0F9FF), Colors.white],
                        ),
                        border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => HousingSocietyDetailScreen(society: item)),
                                ).then((_) => _fetchSocieties());
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF0F9FF),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: Colors.white),
                                    ),
                                    child: const Icon(Icons.home_outlined, size: 20, color: Color(0xFF0284C7)),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        AppTranslatedText(
                                          item.displayNameFor(lang),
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
                                          AppTranslations.pick(
                                            lang,
                                            en: 'CO-OPERATIVE HOUSING SOCIETY',
                                            mr: 'सहकारी गृहनिर्माण संस्था',
                                            hi: 'सहकारी आवास समिति',
                                          ),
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
                            onPressed: () => _showAddEditModal(item: item),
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

                    // Card Body matching HousingSocieties.tsx lines 535-641
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Chairman / Secretary Contacts Block
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFF1F5F9)),
                            ),
                            child: Column(
                              children: [
                                // Chairman row
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            AppTranslations.pick(lang, en: 'CHAIRMAN', mr: 'चेअरमन', hi: 'चेयरमैन'),
                                            style: const TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.6,
                                              color: Color(0xFF94A3B8),
                                            ),
                                          ),
                                          const SizedBox(height: 1),
                                          item.chairmanName.trim().isNotEmpty
                                              ? AppTranslatedText(
                                                  item.chairmanName,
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
                                    const SizedBox(width: 8),
                                    if (item.chairmanMobile.trim().isNotEmpty)
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          InkWell(
                                            onTap: () async {
                                              final uri = Uri(scheme: 'tel', path: item.chairmanMobile.trim());
                                              if (await canLaunchUrl(uri)) await launchUrl(uri);
                                            },
                                            child: Text(
                                              AppTranslations.formatDigits(item.chairmanMobile.trim(), lang),
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontFamily: AppTheme.monoFontFamily,
                                                fontFamilyFallback: AppTheme.monoFontFallback,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF0284C7),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          InkWell(
                                            onTap: () => _copyToClipboard(item.chairmanMobile.trim(), '${item.id}-c', lang),
                                            borderRadius: BorderRadius.circular(4),
                                            child: Padding(
                                              padding: const EdgeInsets.all(2),
                                              child: Icon(
                                                chairCopied ? Icons.check_rounded : Icons.copy_rounded,
                                                size: 13,
                                                color: chairCopied ? const Color(0xFF0284C7) : const Color(0xFF94A3B8),
                                              ),
                                            ),
                                          ),
                                        ],
                                      )
                                    else
                                      const Text('-', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                                  ],
                                ),
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 8),
                                  child: Divider(height: 1, color: Color(0xFFE2E8F0)),
                                ),
                                // Secretary row
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            AppTranslations.pick(lang, en: 'SECRETARY', mr: 'सेक्रेटरी', hi: 'सचिव'),
                                            style: const TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.6,
                                              color: Color(0xFF94A3B8),
                                            ),
                                          ),
                                          const SizedBox(height: 1),
                                          item.secretaryName.trim().isNotEmpty
                                              ? AppTranslatedText(
                                                  item.secretaryName,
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
                                    const SizedBox(width: 8),
                                    if (item.secretaryMobile.trim().isNotEmpty)
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          InkWell(
                                            onTap: () async {
                                              final uri = Uri(scheme: 'tel', path: item.secretaryMobile.trim());
                                              if (await canLaunchUrl(uri)) await launchUrl(uri);
                                            },
                                            child: Text(
                                              AppTranslations.formatDigits(item.secretaryMobile.trim(), lang),
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontFamily: AppTheme.monoFontFamily,
                                                fontFamilyFallback: AppTheme.monoFontFallback,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF0284C7),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          InkWell(
                                            onTap: () => _copyToClipboard(item.secretaryMobile.trim(), '${item.id}-s', lang),
                                            borderRadius: BorderRadius.circular(4),
                                            child: Padding(
                                              padding: const EdgeInsets.all(2),
                                              child: Icon(
                                                secCopied ? Icons.check_rounded : Icons.copy_rounded,
                                                size: 13,
                                                color: secCopied ? const Color(0xFF0284C7) : const Color(0xFF94A3B8),
                                              ),
                                            ),
                                          ),
                                        ],
                                      )
                                    else
                                      const Text('-', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Voter Progress Bar & Counts Block
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0F9FF).withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFE0F2FE).withValues(alpha: 0.7)),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      AppTranslations.pick(lang, en: 'Total Voters', mr: 'एकूण मतदार', hi: 'कुल मतदाता'),
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                    ),
                                    Text(
                                      totalStr,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontFamily: AppTheme.monoFontFamily,
                                        fontFamilyFallback: AppTheme.monoFontFallback,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1E293B),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        const Icon(Icons.check_circle_outline_rounded, size: 14, color: Color(0xFF0284C7)),
                                        const SizedBox(width: 5),
                                        Text(
                                          AppTranslations.pick(lang, en: 'Favourable Support', mr: 'फेवर मतदार', hi: 'अनुकूल समर्थन'),
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0369A1)),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      favStr,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontFamily: AppTheme.monoFontFamily,
                                        fontFamilyFallback: AppTheme.monoFontFallback,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF0369A1),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      AppTranslations.pick(lang, en: 'Support Rating', mr: 'पाठिंबा प्रमाण', hi: 'समर्थन दर'),
                                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                                    ),
                                    Text(
                                      pctStr,
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF0369A1)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(100),
                                  child: LinearProgressIndicator(
                                    value: item.voterCount > 0 ? (item.favourableVoterCount / item.voterCount).clamp(0.0, 1.0) : 0,
                                    backgroundColor: const Color(0xFFE2E8F0),
                                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF0284C7)),
                                    minHeight: 8,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Ward / Area and Status Row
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
                                            : const Text('-', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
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

                          // Key Issues / Notes Amber Block
                          if (item.notes.trim().isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC).withValues(alpha: 0.7),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFF1F5F9)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.info_outline_rounded, size: 14, color: Color(0xFF334155)),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          AppTranslations.pick(
                                            lang,
                                            en: 'KEY ISSUES / NOTES',
                                            mr: 'महत्वाच्या समस्या / टिप्पण्या',
                                            hi: 'प्रमुख समस्याएं / टिप्पणियां',
                                          ),
                                          style: const TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.5,
                                            color: Color(0xFF334155),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  AppTranslatedText(
                                    item.notes.trim(),
                                    targetLanguage: lang,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                      color: Color(0xFF334155),
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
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
            mainAxisExtent: 280,
          ),
          itemBuilder: (_, _) => Container(
            decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(16)),
          ),
        );
      },
    );
  }
}

class _SocietyStatData {
  final String label;
  final String value;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final Color labelColor;
  final Color valueColor;

  const _SocietyStatData({
    required this.label,
    required this.value,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.labelColor,
    required this.valueColor,
  });
}
