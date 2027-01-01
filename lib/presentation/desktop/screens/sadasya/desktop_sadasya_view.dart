import 'dart:async';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/realtime_sync_service.dart';
import '../../../../core/services/translation_service.dart';
import '../../../providers/language_provider.dart';
import '../../common/desktop_modal_dialog.dart';
import '../../common/desktop_overview_card.dart';
import '../../common/desktop_responsive.dart';
import 'package:flutter/material.dart';
import 'package:nagarsevak_mobile/core/services/form_draft_service.dart';
import 'package:nagarsevak_mobile/presentation/providers/tenant_provider.dart';
import 'package:nagarsevak_mobile/presentation/widgets/draft_status_banner.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../data/models/sadasya_model.dart';
import '../../../../data/models/voter_model.dart';
import '../../../../data/repositories/sadasya_repository.dart';
import '../../../../data/repositories/voters_repository.dart';
import '../../../screens/sadasya/sadasya_report_generator.dart';
import '../../../widgets/app_dropdown.dart';
import '../../../widgets/app_load_more_footer.dart';
import '../../../widgets/app_required_fields_dialog.dart';

class DesktopSadasyaView extends ConsumerStatefulWidget {
  const DesktopSadasyaView({super.key});

  @override
  ConsumerState<DesktopSadasyaView> createState() => _DesktopSadasyaViewState();
}

class _DesktopSadasyaViewState extends ConsumerState<DesktopSadasyaView>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['sadasya'];

  @override
  void onRealtimeSync() => _fetchSadasyas(showLoading: false);
  bool _loading = true;
  List<SadasyaModel> _sadasyas = [];
  String _searchTerm = '';
  String _areaFilter = 'All';
  String _addressSearch = '';
  String _voterFilter = 'all'; // 'all', 'voter', 'non-voter'
  String _viewMode = 'grid'; // 'grid' | 'table'
  List<String> _availableAreas = [];
  int _displayedLimit = 20;

  List<SadasyaModel> get _visibleSadasyas =>
      _filteredSadasyas.take(_displayedLimit).toList();

  @override
  void initState() {
    super.initState();
    _fetchSadasyas();
  }

  Future<void> _fetchSadasyas({bool showLoading = true}) async {
    if (showLoading) setState(() => _loading = true);
    try {
      final repo = ref.read(sadasyaRepoProvider);
      final list = await repo.getSadasyas();
      if (mounted) {
        final areas = list.map((s) => s.area ?? '').where((a) => a.isNotEmpty).toSet().toList();
        setState(() {
          _sadasyas = list;
          _availableAreas = ['All', ...areas];
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _sadasyas = [];
          _loading = false;
        });
      }
    }
  }

  List<SadasyaModel> get _filteredSadasyas {
    final normSearch = AppTranslations.normalizeAsciiDigits(_searchTerm).toLowerCase();
    final normAddress = AppTranslations.normalizeAsciiDigits(_addressSearch).toLowerCase();
    return _sadasyas.where((s) {
      final matchesSearch = _searchTerm.isEmpty ||
          s.name.toLowerCase().contains(normSearch) ||
          (s.nameEnglish?.toLowerCase().contains(normSearch) ?? false) ||
          (s.nameMarathi?.toLowerCase().contains(normSearch) ?? false) ||
          AppTranslations.normalizeAsciiDigits(s.mobile).contains(normSearch) ||
          (s.voterId?.toLowerCase().contains(normSearch) ?? false);

      final matchesArea = _areaFilter == 'All' || (s.area ?? '').toLowerCase() == _areaFilter.toLowerCase();
      final matchesAddress = _addressSearch.isEmpty ||
          AppTranslations.normalizeAsciiDigits(s.displayAddress).toLowerCase().contains(normAddress) ||
          AppTranslations.normalizeAsciiDigits(s.address).toLowerCase().contains(normAddress) ||
          (s.addressEnglish != null &&
              AppTranslations.normalizeAsciiDigits(s.addressEnglish!).toLowerCase().contains(normAddress));

      bool matchesVoter = true;
      if (_voterFilter == 'voter') matchesVoter = s.isVoter;
      if (_voterFilter == 'non-voter') matchesVoter = !s.isVoter;

      return matchesSearch && matchesArea && matchesAddress && matchesVoter;
    }).toList();
  }

  void _showAddEditModal({SadasyaModel? item}) {
    final existingName = item != null ? item.displayName.trim() : '';
    final parts = existingName.isNotEmpty ? existingName.split(RegExp(r'\s+')) : <String>[];
    final initFirst = parts.isNotEmpty ? parts[0] : '';
    final initMiddle = parts.length >= 3 ? parts[1] : '';
    final initLast = parts.length == 2
        ? parts[1]
        : (parts.length >= 3 ? parts.sublist(2).join(' ') : '');

    final firstNameController = TextEditingController(text: initFirst);
    final middleNameController = TextEditingController(text: initMiddle);
    final lastNameController = TextEditingController(text: initLast);
    final mobileController = TextEditingController(
      text: item != null ? SadasyaRepository.extractLocalMobileDigits(item.mobile) : '',
    );
    final ageController = TextEditingController(
      text: item != null && item.age > 0 ? item.age.toString() : '',
    );
    String manualGender =
        (item != null && const ['M', 'F', 'O'].contains(item.gender.toUpperCase()))
            ? item.gender.toUpperCase()
            : '';
    final wardController = TextEditingController(text: item?.ward ?? '');
    final areaController = TextEditingController(text: item?.area ?? '');
    final addressController = TextEditingController(text: item?.displayAddress ?? '');

    String activeTab = item != null ? 'manual' : 'search'; // 'search' | 'manual'
    bool isSaving = false;

    // Voter Search Tab state
    final voterNameCtrl = TextEditingController();
    final voterAgeCtrl = TextEditingController();
    String voterGenderFilter = '';
    List<VoterModel> voterResults = [];
    bool searchingVoters = false;
    VoterModel? selectedVoter;
    final confirmMobileCtrl = TextEditingController();
    final confirmAreaCtrl = TextEditingController();
    Timer? debounce;

    final initialGender = manualGender;
    final draft = FormDraftBinding(
      draftKey: item == null ? 'sadasya_form' : 'sadasya_edit_${item.id}',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'first': firstNameController,
        'middle': middleNameController,
        'last': lastNameController,
        'mobile': mobileController,
        'age': ageController,
        'ward': wardController,
        'area': areaController,
        'addr': addressController,
      },
      extraValues: () => {'gender': manualGender},
      restoreExtra: (extra) {
        if (extra['gender'] is String) manualGender = extra['gender'].toString();
      },
      hasExtraChanges: () => manualGender != initialGender,
      resetExtra: () => manualGender = initialGender,
    );
    draft.attachAndRestore();
    if (item == null && draft.hasDraft) {
      activeTab = 'manual';
    }
    var modalAlive = true;

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          draft.onChanged = () {
            if (modalAlive && ctx.mounted) setModalState(() {});
          };
          Future<void> runVoterSearch() async {
            final q = AppTranslations.normalizeAsciiDigits(voterNameCtrl.text.trim());
            final ageStr = AppTranslations.normalizeAsciiDigits(voterAgeCtrl.text.trim());
            if (q.isEmpty && ageStr.isEmpty && voterGenderFilter.isEmpty) {
              setModalState(() => voterResults = []);
              return;
            }
            setModalState(() => searchingVoters = true);
            try {
              final results = await ref.read(votersRepoProvider).searchVoters(
                    query: q.isNotEmpty ? q : null,
                    genderFilter: voterGenderFilter.isNotEmpty ? voterGenderFilter : null,
                    ageRangeFilter: ageStr.isNotEmpty ? ageStr : null,
                    pageSize: 30,
                  );
              if (ctx.mounted) {
                setModalState(() {
                  voterResults = results;
                  searchingVoters = false;
                });
              }
            } catch (_) {
              if (ctx.mounted) setModalState(() => searchingVoters = false);
            }
          }

          void scheduleVoterSearch() {
            debounce?.cancel();
            debounce = Timer(const Duration(milliseconds: 400), runVoterSearch);
          }

          return ValueListenableBuilder<String>(
            valueListenable: appLanguageValueNotifier,
            builder: (ctx, lang, _) {
              final showPrimaryAction = item != null || activeTab == 'manual' || selectedVoter != null;
              return DesktopModalDialog(
                title: item == null
                    ? AppTranslations.pick(lang, en: 'Add Member', mr: 'सदस्य जोडा', hi: 'सदस्य जोड़ें')
                    : AppTranslations.pick(lang, en: 'Edit Member', mr: 'सदस्य संपादित करा', hi: 'सदस्य संपादित करें'),
                subtitle: AppTranslations.pick(
                  lang,
                  en: 'Search registered voters or register a new Sadasya manually',
                  mr: 'नोंदणीकृत मतदार शोधा किंवा स्वतः नवीन सदस्य नोंदवा',
                  hi: 'पंजीकृत मतदाता खोजें या मैन्युअल रूप से नया सदस्य दर्ज करें',
                ),
                icon: Icons.people_alt_rounded,
                width: 620,
                onClose: () {
                  debounce?.cancel();
                  Navigator.pop(ctx);
                },
                actions: [
                  DesktopModalDialog.cancelButton(ctx),
                  if (showPrimaryAction) ...[
                    const SizedBox(width: 12),
                    DesktopModalDialog.primaryButton(
                      text: isSaving
                          ? AppTranslations.pick(lang, en: 'Saving...', mr: 'जतन होत आहे...', hi: 'सहेजा जा रहा है...')
                          : item != null
                              ? AppTranslations.pick(lang, en: 'Update Member', mr: 'सदस्य अपडेट करा', hi: 'सदस्य अपडेट करें')
                              : (activeTab == 'search'
                                  ? AppTranslations.pick(lang, en: 'Confirm & Add', mr: 'निश्चित करून जोडा', hi: 'पुष्टि करें और जोड़ें')
                                  : AppTranslations.pick(lang, en: 'Add Member', mr: 'सदस्य जोडा', hi: 'सदस्य जोड़ें')),
                      onPressed: isSaving
                          ? () {}
                          : () async {
                              final repo = ref.read(sadasyaRepoProvider);
                              if (item == null && activeTab == 'search' && selectedVoter != null) {
                                final digits = SadasyaRepository.extractLocalMobileDigits(
                                  confirmMobileCtrl.text,
                                );
                                final okSearch = await validateAndShowRequiredPopup(
                                  ctx,
                                  lang: lang,
                                  fields: [
                                    RequiredFieldCheck(
                                      AppTranslations.pick(lang, en: 'Mobile Number', mr: 'मोबाईल क्रमांक', hi: 'मोबाइल नंबर'),
                                      digits.length != 10,
                                      detail: AppTranslations.pick(lang, en: '10 digits required', mr: '१० अंकी आवश्यक', hi: '१० अंक आवश्यक'),
                                    ),
                                  ],
                                );
                                if (!okSearch) return;
                                setModalState(() => isSaving = true);
                                try {
                                  final v = selectedVoter!;
                                  final newMember = SadasyaModel(
                                    id: '',
                                    name: v.displayName,
                                    nameMarathi: v.nameMarathi,
                                    nameEnglish: v.nameEnglish,
                                    mobile: SadasyaRepository.formatMobileForDb(digits),
                                    age: v.age,
                                    gender: v.gender,
                                    area: confirmAreaCtrl.text.trim(),
                                    address: v.address,
                                    addressMarathi: v.address,
                                    addressEnglish: v.address,
                                    isVoter: true,
                                    voterId: v.epicNo,
                                    linkedVoterId: v.id,
                                    status: 'Active',
                                    registeredAt: DateTime.now(),
                                  );
                                  await repo.addSadasya(newMember);
                                  debounce?.cancel();
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  await _fetchSadasyas();
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          AppTranslations.pick(
                                            lang,
                                            en: 'Member added successfully!',
                                            mr: 'सदस्य यशस्वीरित्या जोडला गेला!',
                                            hi: 'सदस्य सफलतापूर्वक जोड़ा गया!',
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
                                        content: Text('Failed to add member: $e'),
                                        backgroundColor: const Color(0xFFDC2626),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  }
                                }
                                return;
                              }

                              // Manual Entry / Edit
                              final fName = firstNameController.text.trim();
                              final mName = middleNameController.text.trim();
                              final lName = lastNameController.text.trim();
                              final fullName = [fName, mName, lName].where((p) => p.isNotEmpty).join(' ');
                              final ageInt = int.tryParse(
                                AppTranslations.normalizeAsciiDigits(ageController.text.trim()),
                              );
                              final address = addressController.text.trim();

                              final okManual = await validateAndShowRequiredPopup(
                                ctx,
                                lang: lang,
                                fields: [
                                  RequiredFieldCheck(
                                    AppTranslations.pick(lang, en: 'First Name', mr: 'पहिले नाव', hi: 'पहला नाम'),
                                    fName.isEmpty,
                                  ),
                                  RequiredFieldCheck(
                                    AppTranslations.pick(lang, en: 'Last Name', mr: 'आडनाव', hi: 'उपनाम'),
                                    lName.isEmpty,
                                  ),
                                  RequiredFieldCheck(
                                    AppTranslations.pick(lang, en: 'Age (18+)', mr: 'वय (१८+)', hi: 'आयु (१८+)'),
                                    ageInt == null || ageInt < 18,
                                    detail: ageInt != null && ageInt < 18
                                        ? AppTranslations.pick(lang, en: 'Minimum 18 years', mr: 'किमान १८ वर्षे', hi: 'न्यूनतम १८ वर्ष')
                                        : null,
                                  ),
                                  RequiredFieldCheck(
                                    AppTranslations.pick(lang, en: 'Address', mr: 'पत्ता', hi: 'पता'),
                                    address.isEmpty,
                                  ),
                                ],
                              );
                              if (!okManual || ageInt == null) return;

                              final mobileDigits = SadasyaRepository.extractLocalMobileDigits(
                                mobileController.text,
                              );
                              if (mobileController.text.trim().isNotEmpty && mobileDigits.length != 10) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      AppTranslations.pick(
                                        lang,
                                        en: 'Please enter valid 10-digit mobile number',
                                        mr: 'कृपया वैध १० अंकी मोबाईल नंबर भरा',
                                        hi: 'कृपया मान्य १० अंकों का मोबाइल नंबर दर्ज करें',
                                      ),
                                    ),
                                    backgroundColor: const Color(0xFFDC2626),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                                return;
                              }

                              setModalState(() => isSaving = true);
                              try {
                                final newSadasya = SadasyaModel(
                                  id: item?.id ?? '',
                                  name: fullName,
                                  nameMarathi: fullName,
                                  nameEnglish: fullName,
                                  mobile: mobileDigits.isNotEmpty
                                      ? SadasyaRepository.formatMobileForDb(mobileDigits)
                                      : '',
                                  age: ageInt,
                                  gender: manualGender,
                                  ward: AppTranslations.normalizeAsciiDigits(wardController.text.trim()),
                                  area: areaController.text.trim(),
                                  address: address,
                                  addressMarathi: address,
                                  addressEnglish: address,
                                  isVoter: item?.isVoter ?? false,
                                  voterId: item?.voterId,
                                  linkedVoterId: item?.linkedVoterId,
                                  status: item?.status ?? 'Active',
                                  registeredAt: item?.registeredAt ?? DateTime.now(),
                                );

                                if (item == null) {
                                  await repo.addSadasya(newSadasya);
                                } else {
                                  await repo.updateSadasya(newSadasya);
                                }
                                await draft.markSubmitted();
                                debounce?.cancel();
                                if (ctx.mounted) Navigator.pop(ctx);
                                await _fetchSadasyas();
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        item == null
                                            ? AppTranslations.pick(
                                                lang,
                                                en: 'Member added successfully!',
                                                mr: 'सदस्य यशस्वीरित्या जोडला गेला!',
                                                hi: 'सदस्य सफलतापूर्वक जोड़ा गया!',
                                              )
                                            : AppTranslations.pick(
                                                lang,
                                                en: 'Member updated successfully!',
                                                mr: 'सदस्य माहिती अद्यतनित केली!',
                                                hi: 'सदस्य विवरण सफलतापूर्वक अपडेट किया गया!',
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
                                      content: Text('Failed to save member: $e'),
                                      backgroundColor: const Color(0xFFDC2626),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                }
                              }
                            },
                    ),
                  ],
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
                    if (item == null) ...[
                      // Tabs matching Web SadasyaList.tsx (Search Voter | Manual Entry)
                      Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: () => setModalState(() => activeTab = 'search'),
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  decoration: BoxDecoration(
                                    color: activeTab == 'search' ? Colors.white : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    AppTranslations.pick(lang, en: 'Search Voter', mr: 'मतदार शोधा', hi: 'मतदाता खोजें'),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: activeTab == 'search' ? const Color(0xFF0284C7) : const Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: InkWell(
                                onTap: () => setModalState(() => activeTab = 'manual'),
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  decoration: BoxDecoration(
                                    color: activeTab == 'manual' ? Colors.white : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    AppTranslations.pick(lang, en: 'Manual Entry', mr: 'स्वतः नोंदणी', hi: 'मैन्युअल प्रविष्टि'),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: activeTab == 'manual' ? const Color(0xFF0284C7) : const Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    if (item == null && activeTab == 'search') ...[
                      if (selectedVoter != null) ...[
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0F9FF),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFBAE6FD)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      selectedVoter!.displayName,
                                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0369A1)),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'EPIC: ${selectedVoter!.epicNo} • ${selectedVoter!.address}',
                                      style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                                    ),
                                  ],
                                ),
                              ),
                              TextButton(
                                onPressed: () => setModalState(() => selectedVoter = null),
                                child: Text(AppTranslations.pick(lang, en: 'Change', mr: 'बदला', hi: 'बदलें')),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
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
                                controller: confirmMobileCtrl,
                                keyboardType: TextInputType.phone,
                                maxLength: 10,
                                decoration: InputDecoration(
                                  counterText: '',
                                  hintText: AppTranslations.formatDigits('9876543210', lang),
                                  fillColor: const Color(0xFFF8FAFC),
                                  filled: true,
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
                        const SizedBox(height: 14),
                        Text(
                          AppTranslations.pick(lang, en: 'Area / Colony', mr: 'परिसर / कॉलनी', hi: 'क्षेत्र / कॉलोनी'),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: confirmAreaCtrl,
                          decoration: InputDecoration(
                            hintText: AppTranslations.pick(lang, en: 'Enter Area / Colony Name', mr: 'परिसर / कॉलनीचे नाव प्रविष्ट करा', hi: 'क्षेत्र / कॉलोनी का नाम दर्ज करें'),
                            fillColor: const Color(0xFFF8FAFC),
                            filled: true,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                          ),
                        ),
                      ] else ...[
                        TextField(
                          controller: voterNameCtrl,
                          onChanged: (_) => scheduleVoterSearch(),
                          decoration: InputDecoration(
                            hintText: AppTranslations.pick(lang, en: 'Search by voter name, EPIC No. or mobile...', mr: 'नाव, EPIC नंबर किंवा मोबाईलने शोधा...', hi: 'नाम, EPIC नंबर या मोबाइल से खोजें...'),
                            prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF64748B)),
                            fillColor: const Color(0xFFF8FAFC),
                            filled: true,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: voterAgeCtrl,
                                onChanged: (_) => scheduleVoterSearch(),
                                decoration: InputDecoration(
                                  hintText: AppTranslations.pick(lang, en: 'Age or Range (e.g. 25-40)', mr: 'वय (उदा. २५-४०)', hi: 'आयु (जैसे २५-४०)'),
                                  fillColor: const Color(0xFFF8FAFC),
                                  filled: true,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: AppDropdown<String>(
                                value: voterGenderFilter,
                                height: 44,
                                backgroundColor: const Color(0xFFF8FAFC),
                                borderColor: const Color(0xFFE2E8F0),
                                items: [
                                  DropdownMenuItem(value: '', child: Text(AppTranslations.pick(lang, en: 'All Genders', mr: 'सर्व लिंग', hi: 'सभी लिंग'))),
                                  DropdownMenuItem(value: 'M', child: Text(AppTranslations.getGender('M', lang))),
                                  DropdownMenuItem(value: 'F', child: Text(AppTranslations.getGender('F', lang))),
                                  DropdownMenuItem(value: 'O', child: Text(AppTranslations.getGender('O', lang))),
                                ],
                                onChanged: (val) {
                                  setModalState(() => voterGenderFilter = val ?? '');
                                  runVoterSearch();
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          height: 220,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: searchingVoters
                              ? const Center(child: CircularProgressIndicator())
                              : voterResults.isEmpty
                                  ? Center(
                                      child: Text(
                                        AppTranslations.pick(lang, en: 'Search voters by name, EPIC, age or gender', mr: 'मतदार शोधण्यासाठी वरील चौकटीत माहिती टाका', hi: 'मतदाता खोजने के लिए ऊपर जानकारी दर्ज करें'),
                                        style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                                      ),
                                    )
                                  : ListView.separated(
                                      itemCount: voterResults.length,
                                      separatorBuilder: (_, _) => const Divider(height: 1),
                                      itemBuilder: (context, idx) {
                                        final v = voterResults[idx];
                                        return ListTile(
                                          title: Text(v.displayName, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                                          subtitle: Text('EPIC: ${v.epicNo} • Age: ${v.age} • ${v.address}', maxLines: 1, overflow: TextOverflow.ellipsis),
                                          trailing: const Icon(Icons.add_circle_outline_rounded, color: Color(0xFF0284C7)),
                                          onTap: () {
                                            setModalState(() {
                                              selectedVoter = v;
                                              confirmMobileCtrl.text = SadasyaRepository.extractLocalMobileDigits(v.mobile ?? '');
                                              confirmAreaCtrl.clear();
                                            });
                                          },
                                        );
                                      },
                                    ),
                        ),
                      ],
                    ] else ...[
                      // Manual Entry / Edit Form matching Web SadasyaList.tsx (L1222-1321)
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppTranslations.pick(lang, en: 'First Name *', mr: 'पहिले नाव *', hi: 'पहला नाम *'),
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: firstNameController,
                                  decoration: InputDecoration(
                                    hintText: AppTranslations.pick(lang, en: 'e.g. Rahul', mr: 'उदा. राहुल', hi: 'जैसे राहुल'),
                                    fillColor: const Color(0xFFF8FAFC),
                                    filled: true,
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppTranslations.pick(lang, en: 'Middle Name', mr: 'मधले नाव', hi: 'मध्य नाम'),
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: middleNameController,
                                  decoration: InputDecoration(
                                    fillColor: const Color(0xFFF8FAFC),
                                    filled: true,
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppTranslations.pick(lang, en: 'Last Name *', mr: 'आडनाव *', hi: 'उपनाम *'),
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: lastNameController,
                                  decoration: InputDecoration(
                                    hintText: AppTranslations.pick(lang, en: 'e.g. Patil', mr: 'उदा. पाटील', hi: 'जैसे पाटिल'),
                                    fillColor: const Color(0xFFF8FAFC),
                                    filled: true,
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Mobile & Age & Gender
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppTranslations.pick(lang, en: 'Mobile', mr: 'मोबाईल', hi: 'मोबाइल'),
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
                                          fillColor: const Color(0xFFF8FAFC),
                                          filled: true,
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
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppTranslations.pick(lang, en: 'Age (18+) *', mr: 'वय (१८+) *', hi: 'आयु (१८+) *'),
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: ageController,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    hintText: AppTranslations.formatDigits('32', lang),
                                    fillColor: const Color(0xFFF8FAFC),
                                    filled: true,
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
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
                                  AppTranslations.pick(lang, en: 'Gender', mr: 'लिंग', hi: 'लिंग'),
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                                ),
                                const SizedBox(height: 6),
                                AppDropdown<String>(
                                  value: manualGender,
                                  height: 48,
                                  backgroundColor: const Color(0xFFF8FAFC),
                                  borderColor: const Color(0xFFE2E8F0),
                                  items: [
                                    DropdownMenuItem(value: '', child: Text(AppTranslations.pick(lang, en: 'Select', mr: 'निवडा', hi: 'चुनें'))),
                                    DropdownMenuItem(value: 'M', child: Text(AppTranslations.getGender('M', lang))),
                                    DropdownMenuItem(value: 'F', child: Text(AppTranslations.getGender('F', lang))),
                                    DropdownMenuItem(value: 'O', child: Text(AppTranslations.getGender('O', lang))),
                                  ],
                                  onChanged: (val) {
                                    setModalState(() => manualGender = val ?? '');
                                    draft.notifyChanged();
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Ward & Area
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppTranslations.pick(lang, en: 'Ward', mr: 'प्रभाग', hi: 'वार्ड'),
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: wardController,
                                  decoration: InputDecoration(
                                    hintText: AppTranslations.pick(lang, en: 'Enter Ward No.', mr: 'प्रभाग क्रमांक', hi: 'वार्ड संख्या'),
                                    fillColor: const Color(0xFFF8FAFC),
                                    filled: true,
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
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
                                  AppTranslations.pick(lang, en: 'Area / Colony', mr: 'परिसर / कॉलनी', hi: 'क्षेत्र / कॉलोनी'),
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: areaController,
                                  decoration: InputDecoration(
                                    hintText: AppTranslations.pick(lang, en: 'Enter Area / Colony', mr: 'परिसर / कॉलनी', hi: 'क्षेत्र / कॉलोनी'),
                                    fillColor: const Color(0xFFF8FAFC),
                                    filled: true,
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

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
                          hintText: AppTranslations.pick(lang, en: 'Residential address...', mr: 'निवासी पत्ता...', hi: 'निवासी पता...'),
                          fillColor: const Color(0xFFF8FAFC),
                          filled: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
    ).whenComplete(() {
      modalAlive = false;
      draft.dispose();
    });
  }

  void _showDeleteConfirm(SadasyaModel item) {
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => ValueListenableBuilder<String>(
        valueListenable: appLanguageValueNotifier,
        builder: (ctx, lang, _) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            AppTranslations.pick(lang, en: 'Delete Member', mr: 'सदस्य हटवा', hi: 'सदस्य हटाएं'),
          ),
          content: AppTranslatedText(
            item.displayNameFor(lang),
            isName: true,
            targetLanguage: lang,
            builder: (context, translatedName) => Text(
              AppTranslations.pick(
                lang,
                en: 'Are you sure you want to delete "$translatedName"?',
                mr: 'तुम्हाला खात्री आहे की तुम्ही "$translatedName" यांना हटवू इच्छिता?',
                hi: 'क्या आप वाकई "$translatedName" को हटाना चाहते हैं?',
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                AppTranslations.pick(lang, en: 'Cancel', mr: 'रद्द करा', hi: 'रद्द करें'),
              ),
            ),
            ElevatedButton(
              onPressed: () async {
                try {
                  final repo = ref.read(sadasyaRepoProvider);
                  await repo.deleteSadasya(item.id);
                  if (ctx.mounted) Navigator.pop(ctx);
                  await _fetchSadasyas();
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Failed to delete member: $e'),
                        backgroundColor: const Color(0xFFDC2626),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                }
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
    final filtered = _filteredSadasyas;
    final visible = _visibleSadasyas;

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
              en: 'Sadasya Overview',
              mr: 'सदस्य आढावा',
              hi: 'सदस्य अवलोकन',
            ),
            count: filtered.length,
            lang: lang,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Search and Filters Bar
                _buildFiltersBar(lang),
                const SizedBox(height: 24),

                // Content Grid or Table
                if (_loading)
                  _buildLoadingGrid()
                else if (_viewMode == 'table')
                  _buildReportTable(visible, lang)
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
                    label: AppTranslations.pick(lang, en: 'members', mr: 'सदस्य', hi: 'सदस्य'),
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
                  const Icon(Icons.group_add_rounded, size: 26, color: Color(0xFF0369A1)),
                  const SizedBox(width: 10),
                  Text(
                    AppTranslations.pick(
                      lang,
                      en: 'Sadasya (Members)',
                      mr: 'सदस्य नोंदणी (Sadasya)',
                      hi: 'सदस्य (Sadasya)',
                    ),
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF0F172A), letterSpacing: -0.5),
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
                  en: 'Registered party members, booth heads and active cadre directory',
                  mr: 'नोंदणीकृत पक्ष सदस्य, बूथ प्रमुख आणि सक्रिय कार्यकर्त्यांची यादी',
                  hi: 'पंजीकृत पार्टी सदस्यों, बूथ प्रमुखों और सक्रिय कार्यकर्ताओं की निर्देशिका',
                ),
                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),

        // Actions: Download Report + Add Member
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: () {
                SadasyaReportGenerator.generateAndPrintReport(
                  context: context,
                  members: _filteredSadasyas,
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

            // Add Member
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
                    AppTranslations.pick(lang, en: 'Add Member', mr: 'सदस्य जोडा', hi: 'सदस्य जोड़ें'),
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

  Widget _buildFiltersBar(String lang) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          // Search Input
          Expanded(
            flex: 3,
            child: TextField(
              onChanged: (val) => setState(() {
                _searchTerm = val;
                _displayedLimit = 20;
              }),
              decoration: InputDecoration(
                hintText: AppTranslations.pick(
                  lang,
                  en: 'Search member by name, mobile, EPIC...',
                  mr: 'नाव, मोबाईल, EPIC क्र. ने सदस्य शोधा...',
                  hi: 'नाम, मोबाइल, ईपीआईसी से सदस्य खोजें...',
                ),
                hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF94A3B8)),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
          ),
          const SizedBox(width: 16),

          // Area Dropdown
          AppDropdown<String>(
            value: _areaFilter,
            height: 40,
            width: 155,
            prefixIcon: const Icon(Icons.location_on_outlined, size: 16, color: Color(0xFF94A3B8)),
            backgroundColor: Colors.white,
            borderColor: const Color(0xFFE2E8F0),
            items: _availableAreas.map((a) {
              final label = a == 'All'
                  ? AppTranslations.getAllAreas(lang)
                  : AppTranslations.getAreaName(a, lang);
              return DropdownMenuItem(
                value: a,
                child: AppTranslatedText(
                  label,
                  targetLanguage: lang,
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList(),
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  _areaFilter = val;
                  _displayedLimit = 20;
                });
              }
            },
          ),
          const SizedBox(width: 12),

          // Address Search Input
          Expanded(
            flex: 2,
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: TextField(
                onChanged: (val) => setState(() {
                  _addressSearch = val;
                  _displayedLimit = 20;
                }),
                decoration: InputDecoration(
                  hintText: AppTranslations.pick(
                    lang,
                    en: 'Search Address...',
                    mr: 'पत्ता शोधा...',
                    hi: 'पता खोजें...',
                  ),
                  hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                  prefixIcon: const Icon(Icons.home_outlined, size: 18, color: Color(0xFF94A3B8)),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Voter Filter Dropdown
          AppDropdown<String>(
            value: _voterFilter,
            height: 40,
            width: 145,
            prefixIcon: const Icon(Icons.people_outline, size: 16, color: Color(0xFF94A3B8)),
            backgroundColor: Colors.white,
            borderColor: const Color(0xFFE2E8F0),
            items: [
              DropdownMenuItem(value: 'all', child: Text(AppTranslations.getAll(lang))),
              DropdownMenuItem(
                value: 'voter',
                child: Text(AppTranslations.pick(lang, en: 'Voters', mr: 'मतदार', hi: 'मतदाता')),
              ),
              DropdownMenuItem(
                value: 'non-voter',
                child: Text(AppTranslations.pick(lang, en: 'Non-Voters', mr: 'बिगर-मतदार', hi: 'गैर-मतदाता')),
              ),
            ],
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  _voterFilter = val;
                  _displayedLimit = 20;
                });
              }
            },
          ),
          const SizedBox(width: 14),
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
                  label: AppTranslations.pick(lang, en: 'Grid', mr: 'ग्रिड', hi: 'ग्रिड'),
                  isActive: _viewMode == 'grid',
                  onTap: () => setState(() => _viewMode = 'grid'),
                ),
                const SizedBox(width: 4),
                _buildViewToggleButton(
                  icon: Icons.table_rows_rounded,
                  label: AppTranslations.pick(lang, en: 'Table', mr: 'तक्ता', hi: 'तालिका'),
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

  Widget _buildCardGrid(List<SadasyaModel> items, String lang) {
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
            const Icon(Icons.people_outline_rounded, size: 48, color: Color(0xFFCBD5E1)),
            const SizedBox(height: 12),
            Text(
              AppTranslations.pick(
                lang,
                en: 'No members found',
                mr: 'कोणतेही सदस्य सापडले नाहीत',
                hi: 'कोई सदस्य नहीं मिला',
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
            mainAxisExtent: 270,
          ),
          itemBuilder: (context, index) {
            final item = items[index];
            final roleText = (item.role != null && item.role!.trim().isNotEmpty) ? item.role! : 'Active Worker';
            final areaRaw = (item.area != null && item.area!.trim().isNotEmpty) ? item.area! : 'Ward 12';
            final areaLabel = AppTranslations.getAreaName(areaRaw, lang);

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
                  // Top Avatar + Name + Status
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: const Color(0xFFF0F9FF),
                        child: Text(
                          item.initials,
                          style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0369A1), fontSize: 14),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppTranslatedText(
                              item.displayNameFor(lang),
                              isName: true,
                              targetLanguage: lang,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                            ),
                            const SizedBox(height: 2),
                            AppTranslatedText(
                              roleText,
                              targetLanguage: lang,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: item.isVoter ? const Color(0xFFE0F2FE) : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Text(
                          item.isVoter
                              ? AppTranslations.pick(lang, en: 'Voter', mr: 'मतदार', hi: 'मतदाता')
                              : AppTranslations.pick(lang, en: 'Non-Voter', mr: 'बिगर-मतदार', hi: 'गैर-मतदाता'),
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: item.isVoter ? const Color(0xFF0369A1) : const Color(0xFF64748B)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Mobile
                  Row(
                    children: [
                      const Icon(Icons.phone_outlined, size: 14, color: Color(0xFF94A3B8)),
                      const SizedBox(width: 6),
                      Text(
                        AppTranslations.formatDigits(item.mobile, lang),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // Area
                  Row(
                    children: [
                      const Icon(Icons.location_on_outlined, size: 14, color: Color(0xFF94A3B8)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: AppTranslatedText(
                          areaLabel,
                          targetLanguage: lang,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // Address
                  Expanded(
                    child: AppTranslatedText(
                      item.displayAddressFor(lang),
                      targetLanguage: lang,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8), height: 1.3),
                    ),
                  ),

                  // Bottom Action Buttons
                  Container(
                    padding: const EdgeInsets.only(top: 10),
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFF1F5F9)))),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (item.voterId != null && item.voterId!.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(4), border: Border.all(color: const Color(0xFFE2E8F0))),
                            child: Text(
                              item.voterId!,
                              style: const TextStyle(
                                fontSize: 10,
                                fontFamily: AppTheme.monoFontFamily,
                                fontFamilyFallback: AppTheme.monoFontFallback,
                                color: Color(0xFF475569),
                              ),
                            ),
                          )
                        else
                          const SizedBox(),
                        Row(
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit_outlined, size: 16, color: Color(0xFF64748B)),
                              onPressed: () => _showAddEditModal(item: item),
                              tooltip: AppTranslations.pick(lang, en: 'Edit', mr: 'संपादित करा', hi: 'संपादित करें'),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 16, color: Color(0xFFDC2626)),
                              onPressed: () => _showDeleteConfirm(item),
                              tooltip: AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'हटाएं'),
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
        );
      },
    );
  }

  Widget _buildReportTable(List<SadasyaModel> items, String lang) {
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
            const Icon(Icons.people_outline_rounded, size: 48, color: Color(0xFFCBD5E1)),
            const SizedBox(height: 12),
            Text(
              AppTranslations.pick(
                lang,
                en: 'No members found',
                mr: 'कोणतेही सदस्य सापडले नाहीत',
                hi: 'कोई सदस्य नहीं मिला',
              ),
              style: const TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w500),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [BoxShadow(color: Color(0x05000000), blurRadius: 4, offset: Offset(0, 1))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
                columnSpacing: 24,
                horizontalMargin: 20,
                columns: [
                  DataColumn(
                    label: Text(
                      AppTranslations.pick(lang, en: 'Member Name', mr: 'सदस्याचे नाव', hi: 'सदस्य का नाम'),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      AppTranslations.pick(lang, en: 'Mobile', mr: 'मोबाईल', hi: 'मोबाइल'),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      AppTranslations.pick(lang, en: 'Area', mr: 'परिसर', hi: 'क्षेत्र'),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      AppTranslations.pick(lang, en: 'Address', mr: 'पत्ता', hi: 'पता'),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      AppTranslations.pick(lang, en: 'EPIC No.', mr: 'मतदार ओळखपत्र क्र.', hi: 'ईपीआईसी नंबर'),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      AppTranslations.pick(lang, en: 'Actions', mr: 'कृती', hi: 'कार्रवाई'),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)),
                    ),
                  ),
                ],
                rows: items.map((item) {
                  final roleText = (item.role != null && item.role!.trim().isNotEmpty) ? item.role! : 'Active Worker';
                  final hasArea = item.area != null && item.area!.trim().isNotEmpty;
                  return DataRow(
                    cells: [
                      DataCell(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            AppTranslatedText(
                              item.displayNameFor(lang),
                              isName: true,
                              targetLanguage: lang,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A)),
                            ),
                            AppTranslatedText(
                              roleText,
                              targetLanguage: lang,
                              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ),
                      DataCell(
                        Text(
                          AppTranslations.formatDigits(item.mobile, lang),
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                        ),
                      ),
                      DataCell(
                        hasArea
                            ? AppTranslatedText(
                                AppTranslations.getAreaName(item.area!, lang),
                                targetLanguage: lang,
                                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                              )
                            : const Text('-', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                      ),
                      DataCell(
                        AppTranslatedText(
                          item.displayAddressFor(lang),
                          targetLanguage: lang,
                          style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                        ),
                      ),
                      DataCell(
                        Text(
                          item.voterId ?? '-',
                          style: const TextStyle(
                            fontSize: 11,
                            fontFamily: AppTheme.monoFontFamily,
                            fontFamilyFallback: AppTheme.monoFontFallback,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ),
                      DataCell(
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
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
        ),
      ),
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
