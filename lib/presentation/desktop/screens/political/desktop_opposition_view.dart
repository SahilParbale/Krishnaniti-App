import '../../../../core/theme/app_colors.dart';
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
import '../../../../data/models/opposition_model.dart';
import '../../../../data/repositories/opposition_repository.dart';
import '../../../screens/opposition/opposition_detail_screen.dart';
import '../../../screens/opposition/opposition_report_generator.dart';
import '../../../widgets/app_dropdown.dart';
import '../../../widgets/app_load_more_footer.dart';
import '../../../widgets/app_required_fields_dialog.dart';

class DesktopOppositionView extends ConsumerStatefulWidget {
  const DesktopOppositionView({super.key});

  @override
  ConsumerState<DesktopOppositionView> createState() => _DesktopOppositionViewState();
}

class _DesktopOppositionViewState extends ConsumerState<DesktopOppositionView>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['opposition_karyakartas'];

  @override
  void onRealtimeSync() => _fetchMembers(showLoading: false);
  bool _loading = true;
  List<OppositionMemberModel> _members = [];
  String _searchTerm = '';
  String _partyFilter = 'All';
  String _typeFilter = 'all'; // 'all', 'candidates', 'workers'
  String _areaFilter = 'All';
  int _displayedLimit = 20;

  List<OppositionMemberModel> get _visibleMembers =>
      _filteredMembers.take(_displayedLimit).toList();

  List<String> get _uniqueAreas {
    final areas = _members
        .map((m) => (m.area ?? '').trim())
        .where((a) => a.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return ['All', ...areas];
  }

  List<String> get _uniqueParties {
    final presetOrder = OppositionRepository.partySuggestions.map((e) => e.val).toList();
    final set = <String>{
      ..._members.map((m) => m.party.trim()).where((p) => p.isNotEmpty),
      ...presetOrder,
    };
    return ['All', ...set];
  }

  @override
  void initState() {
    super.initState();
    _fetchMembers();
  }

  Future<void> _fetchMembers({bool showLoading = true}) async {
    if (showLoading) setState(() => _loading = true);
    try {
      final repo = ref.read(oppositionRepoProvider);
      final list = await repo.getMembers();
      if (mounted) {
        setState(() {
          _members = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _members = [];
          _loading = false;
        });
      }
    }
  }

  List<OppositionMemberModel> get _filteredMembers {
    final normSearch = AppTranslations.normalizeAsciiDigits(_searchTerm).trim().toLowerCase();
    return _members.where((m) {
      final matchesSearch = normSearch.isEmpty ||
          m.name.toLowerCase().contains(normSearch) ||
          m.party.toLowerCase().contains(normSearch) ||
          (m.role?.toLowerCase().contains(normSearch) ?? false) ||
          (m.notes?.toLowerCase().contains(normSearch) ?? false) ||
          (m.constituency?.toLowerCase().contains(normSearch) ?? false) ||
          (m.opposingCandidate?.toLowerCase().contains(normSearch) ?? false) ||
          m.strongholds.any((s) => s.toLowerCase().contains(normSearch)) ||
          (m.mobile != null && AppTranslations.normalizeAsciiDigits(m.mobile!).contains(normSearch)) ||
          (m.area?.toLowerCase().contains(normSearch) ?? false);

      final matchesParty = _partyFilter == 'All' || m.party == _partyFilter;

      final matchesType = _typeFilter == 'all' ||
          (_typeFilter == 'candidates' && m.isCandidate) ||
          (_typeFilter == 'workers' && !m.isCandidate);

      final matchesArea = _areaFilter == 'All' ||
          (m.area != null && m.area!.toLowerCase().contains(_areaFilter.toLowerCase()));

      return matchesSearch && matchesParty && matchesType && matchesArea;
    }).toList();
  }

  void _showAddMemberModal({OppositionMemberModel? item}) {
    final nameController = TextEditingController(text: item?.name ?? '');
    final mobileController = TextEditingController(
      text: item?.mobile != null ? AppTranslations.normalizeAsciiDigits(item!.mobile!) : '',
    );
    final partyController = TextEditingController(text: item?.party ?? '');
    final roleController = TextEditingController(text: item?.role ?? '');
    final areaController = TextEditingController(text: item?.area ?? '');
    final strongholdsController = TextEditingController(text: (item?.strongholds ?? []).join(', '));
    final notesController = TextEditingController(text: item?.notes ?? '');
    final constituencyController = TextEditingController(text: item?.constituency ?? '');
    final opposingCandidateController = TextEditingController(text: item?.opposingCandidate ?? '');

    bool isCandidate = item?.isCandidate ?? false;
    String candidacyStatus = (item?.candidacyStatus != null &&
            OppositionRepository.candidacyStatuses.contains(item!.candidacyStatus))
        ? item.candidacyStatus!
        : 'Declared';
    final candidateOptions = _members.where((m) => m.isCandidate && m.id != item?.id).toList();
    String selectedCandidateId = (item?.candidateId != null &&
            candidateOptions.any((c) => c.id == item!.candidateId))
        ? item!.candidateId!
        : '';
    bool isSaving = false;
    String? formError;

    final initialIsCandidate = isCandidate;
    final initialCandidacyStatus = candidacyStatus;
    final initialCandidateId = selectedCandidateId;
    final draft = FormDraftBinding(
      draftKey: item == null ? 'opposition_form' : 'opposition_edit_${item.id}',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'name': nameController,
        'phone': mobileController,
        'party': partyController,
        'role': roleController,
        'area': areaController,
        'strongholds': strongholdsController,
        'notes': notesController,
        'const': constituencyController,
        'opp': opposingCandidateController,
      },
      extraValues: () => {
        'isCandidate': isCandidate,
        'candidacyStatus': candidacyStatus,
        'candidateId': selectedCandidateId,
      },
      restoreExtra: (extra) {
        if (extra['isCandidate'] is bool) isCandidate = extra['isCandidate'] as bool;
        if (extra['candidacyStatus'] is String && extra['candidacyStatus'].toString().isNotEmpty) {
          candidacyStatus = extra['candidacyStatus'].toString();
        }
        if (extra['candidateId'] is String) {
          selectedCandidateId = extra['candidateId'].toString();
        }
      },
      hasExtraChanges: () =>
          isCandidate != initialIsCandidate ||
          candidacyStatus != initialCandidacyStatus ||
          selectedCandidateId != initialCandidateId,
      resetExtra: () {
        isCandidate = initialIsCandidate;
        candidacyStatus = initialCandidacyStatus;
        selectedCandidateId = initialCandidateId;
      },
    );
    draft.attachAndRestore();
    var modalAlive = true;

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          draft.onChanged = () {
            if (modalAlive && ctx.mounted) setModalState(() {});
          };
          return ValueListenableBuilder<String>(
            valueListenable: appLanguageValueNotifier,
            builder: (ctx, lang, _) {
              return DesktopModalDialog(
                title: item == null
                    ? AppTranslations.pick(
                        lang,
                        en: 'Add Opposition Member',
                        mr: 'विरोधी सदस्य जोडा',
                        hi: 'विपक्षी सदस्य जोड़ें',
                      )
                    : AppTranslations.pick(
                        lang,
                        en: 'Edit Opposition Details',
                        mr: 'विरोधी सदस्याची माहिती संपादित करा',
                        hi: 'विपक्षी सदस्य विवरण संपादित करें',
                      ),
                subtitle: AppTranslations.pick(
                  lang,
                  en: 'Track opposition candidates, workers, strongholds, and tactics',
                  mr: 'विरोधी उमेदवार, कार्यकर्ते, प्रभाव क्षेत्रे आणि रणनीती ट्रॅक करा',
                  hi: 'विपक्षी उम्मीदवारों, कार्यकर्ताओं, प्रभाव क्षेत्रों और रणनीति को ट्रैक करें',
                ),
                icon: Icons.shield_outlined,
                width: 620,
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
                            en: 'Add Member',
                            mr: 'सदस्य जोडा',
                            hi: 'सदस्य जोड़ें',
                          )
                        : AppTranslations.pick(
                            lang,
                            en: 'Save Changes',
                            mr: 'बदल जतन करा',
                            hi: 'परिवर्तन सहेजें',
                          ),
                    onPressed: () async {
                      final ok = await validateAndShowRequiredPopup(
                        ctx,
                        lang: lang,
                        fields: [
                          RequiredFieldCheck(
                            AppTranslations.pick(lang, en: 'Full Name', mr: 'पूर्ण नाव', hi: 'पूरा नाम'),
                            nameController.text.trim().isEmpty,
                          ),
                          RequiredFieldCheck(
                            AppTranslations.pick(lang, en: 'Party / Affiliation', mr: 'पक्ष / संलग्नता', hi: 'पार्टी / संबद्धता'),
                            partyController.text.trim().isEmpty,
                          ),
                        ],
                      );
                      if (!ok) return;

                      final cleanMobile = AppTranslations.normalizeAsciiDigits(mobileController.text.trim())
                          .replaceAll(RegExp(r'[^0-9]'), '');

                      final strongholds = strongholdsController.text
                          .split(',')
                          .map((s) => s.trim())
                          .where((s) => s.isNotEmpty)
                          .toList();

                      final newMember = OppositionMemberModel(
                        id: item?.id ?? '',
                        name: nameController.text.trim(),
                        party: partyController.text.trim(),
                        mobile: cleanMobile.isNotEmpty ? cleanMobile : null,
                        role: roleController.text.trim().isNotEmpty ? roleController.text.trim() : null,
                        area: areaController.text.trim().isNotEmpty ? areaController.text.trim() : null,
                        strongholds: strongholds,
                        notes: notesController.text.trim().isNotEmpty ? notesController.text.trim() : null,
                        isCandidate: isCandidate,
                        constituency: isCandidate && constituencyController.text.trim().isNotEmpty
                            ? constituencyController.text.trim()
                            : null,
                        opposingCandidate: isCandidate && opposingCandidateController.text.trim().isNotEmpty
                            ? opposingCandidateController.text.trim()
                            : null,
                        candidacyStatus: isCandidate ? candidacyStatus : null,
                        candidateId: !isCandidate && selectedCandidateId.isNotEmpty ? selectedCandidateId : null,
                        activities: item?.activities ?? const [],
                        negativeStories: item?.negativeStories ?? const [],
                        createdAt: item?.createdAt ?? DateTime.now(),
                      );

                      setModalState(() {
                        isSaving = true;
                        formError = null;
                      });

                      try {
                        final messenger = ScaffoldMessenger.of(context);
                        final repo = ref.read(oppositionRepoProvider);
                        if (item == null) {
                          await repo.addMember(newMember);
                        } else {
                          await repo.updateMember(newMember);
                        }
                        await draft.markSubmitted();
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (!mounted) return;
                        _fetchMembers();
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              item == null
                                  ? AppTranslations.pick(
                                      lang,
                                      en: 'Opposition member added successfully!',
                                      mr: 'विरोधी सदस्य यशस्वीरित्या जोडला गेला!',
                                      hi: 'विपक्षी सदस्य सफलतापूर्वक जोड़ा गया!',
                                    )
                                  : AppTranslations.pick(
                                      lang,
                                      en: 'Opposition member updated successfully!',
                                      mr: 'विरोधी सदस्याची माहिती अद्यतनित केली!',
                                      hi: 'विपक्षी सदस्य की जानकारी अपडेट की गई!',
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

                    // Record Type Toggle matching Web OppositionManagement.tsx
                    Text(
                      AppTranslations.pick(lang, en: 'Record Type', mr: 'नोंदणी प्रकार', hi: 'रिकॉर्ड प्रकार'),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                setModalState(() => isCandidate = false);
                                draft.notifyChanged();
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 9),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: !isCandidate ? Colors.white : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: !isCandidate ? const Color(0xFFBAE6FD) : Colors.transparent,
                                  ),
                                ),
                                child: Text(
                                  AppTranslations.pick(lang, en: 'Opposition Worker', mr: 'विरोधी कार्यकर्ता', hi: 'विपक्षी कार्यकर्ता'),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    color: !isCandidate ? const Color(0xFF0369A1) : const Color(0xFF475569),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                setModalState(() => isCandidate = true);
                                draft.notifyChanged();
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 9),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: isCandidate ? const Color(0xFF0284C7) : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  AppTranslations.pick(lang, en: 'Opposition Candidate', mr: 'विरोधी उमेदवार', hi: 'विपक्षी उम्मीदवार'),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    color: isCandidate ? Colors.white : const Color(0xFF475569),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Full Name *
                    Text(
                      AppTranslations.pick(lang, en: 'Full Name *', mr: 'पूर्ण नाव *', hi: 'पूरा नाम *'),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: nameController,
                      onChanged: (_) {
                        if (formError != null) setModalState(() => formError = null);
                      },
                      decoration: desktopInputDecoration(
                        hintText: AppTranslations.pick(
                          lang,
                          en: 'e.g. Anand Shinde',
                          mr: 'उदा. आनंद शिंदे',
                          hi: 'उदा. आनंद शिंदे',
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Party * & Role
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppTranslations.pick(lang, en: 'Party / Affiliation *', mr: 'पक्ष / संलग्नता *', hi: 'पार्टी / संबद्धता *'),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: partyController,
                                onChanged: (_) {
                                  if (formError != null) setModalState(() => formError = null);
                                },
                                decoration: desktopInputDecoration(
                                  hintText: AppTranslations.pick(
                                    lang,
                                    en: 'e.g. INC, NCP, UBT, MNS',
                                    mr: 'उदा. आयएनसी, एनसीपी, यूबीटी',
                                    hi: 'उदा. INC, NCP, UBT, MNS',
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 5,
                                runSpacing: 5,
                                children: OppositionRepository.partySuggestions.map((p) {
                                  return ActionChip(
                                    label: Text(p.val, style: const TextStyle(fontSize: 11)),
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: const Color(0xFFF0F9FF),
                                    side: const BorderSide(color: Color(0xFFBAE6FD)),
                                    onPressed: () => setModalState(() {
                                      partyController.text = p.val;
                                      formError = null;
                                    }),
                                  );
                                }).toList(),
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
                                AppTranslations.pick(lang, en: 'Designation / Role', mr: 'पद / भूमिका', hi: 'पद / भूमिका'),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: roleController,
                                decoration: desktopInputDecoration(
                                  hintText: isCandidate
                                      ? AppTranslations.pick(lang, en: 'e.g. MLA Candidate', mr: 'उदा. आमदार उमेदवार', hi: 'उदा. विधायक उम्मीदवार')
                                      : AppTranslations.pick(lang, en: 'e.g. Ward President', mr: 'उदा. प्रभाग अध्यक्ष', hi: 'उदा. वार्ड अध्यक्ष'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Mobile & Base Operating Area
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppTranslations.pick(lang, en: 'Mobile Number', mr: 'मोबाईल क्रमांक', hi: 'मोबाइल नंबर'),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: mobileController,
                                keyboardType: TextInputType.phone,
                                maxLength: 10,
                                decoration: desktopInputDecoration(
                                  hintText: AppTranslations.pick(lang, en: '10-digit number', mr: '१०-अंकी मोबाईल क्रमांक', hi: '१०-अंकों का नंबर'),
                                ).copyWith(counterText: ''),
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
                                AppTranslations.pick(lang, en: 'Base Operating Area', mr: 'मुख्य कार्यक्षेत्र', hi: 'मुख्य कार्यक्षेत्र'),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: areaController,
                                decoration: desktopInputDecoration(
                                  hintText: AppTranslations.pick(lang, en: 'e.g. Ganesh Nagar', mr: 'उदा. गणेश नगर', hi: 'उदा. गणेश नगर'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Candidate-specific fields vs Worker candidate link (matching Web OppositionManagement.tsx)
                    if (isCandidate) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0F9FF).withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFBAE6FD)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        AppTranslations.pick(lang, en: 'Candidacy Constituency / Ward', mr: 'मतदारसंघ / प्रभाग', hi: 'निर्वाचन क्षेत्र / वार्ड'),
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                                      ),
                                      const SizedBox(height: 6),
                                      TextField(
                                        controller: constituencyController,
                                        decoration: desktopInputDecoration(
                                          hintText: AppTranslations.pick(lang, en: 'e.g. Ward 12 or Assembly 21', mr: 'उदा. प्रभाग १२ किंवा विधानसभा २१', hi: 'उदा. वार्ड १२ या विधानसभा २१'),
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
                                        AppTranslations.pick(lang, en: 'Opposing Candidate', mr: 'विरोधी उमेदवार', hi: 'प्रतिद्वंद्वी उम्मीदवार'),
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                                      ),
                                      const SizedBox(height: 6),
                                      TextField(
                                        controller: opposingCandidateController,
                                        decoration: desktopInputDecoration(
                                          hintText: AppTranslations.pick(lang, en: 'e.g. Rajesh Patil', mr: 'उदा. राजेश पाटील', hi: 'उदा. राजेश पाटिल'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              AppTranslations.pick(lang, en: 'Candidacy Status', mr: 'उमेदवारी स्थिती', hi: 'उम्मीदवारी स्थिति'),
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                            ),
                            const SizedBox(height: 6),
                            AppDropdown<String>(
                              value: candidacyStatus,
                              height: 44,
                              backgroundColor: Colors.white,
                              borderColor: AppColors.slate200,
                              items: [
                                DropdownMenuItem(value: 'Declared', child: Text(AppTranslations.pick(lang, en: 'Declared', mr: 'घोषित', hi: 'घोषित'))),
                                DropdownMenuItem(value: 'Contesting', child: Text(AppTranslations.pick(lang, en: 'Contesting', mr: 'लढत असलेले', hi: 'चुनाव लड़ रहे'))),
                                DropdownMenuItem(value: 'Withdrawn', child: Text(AppTranslations.pick(lang, en: 'Withdrawn', mr: 'मागे घेतलेले', hi: 'नाम वापस'))),
                                DropdownMenuItem(value: 'Won', child: Text(AppTranslations.pick(lang, en: 'Won', mr: 'विजयी', hi: 'विजयी'))),
                                DropdownMenuItem(value: 'Lost', child: Text(AppTranslations.pick(lang, en: 'Lost', mr: 'पराजित', hi: 'पराजित'))),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setModalState(() => candidacyStatus = val);
                                  draft.notifyChanged();
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ] else ...[
                      Text(
                        AppTranslations.pick(
                          lang,
                          en: 'Belongs to Candidate (Optional)',
                          mr: 'संबंधित उमेदवार (पर्यायी)',
                          hi: 'संबंधित उम्मीदवार (वैकल्पिक)',
                        ),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                      ),
                      const SizedBox(height: 6),
                      AppDropdown<String>(
                        value: selectedCandidateId,
                        height: 44,
                        backgroundColor: const Color(0xFFF8FAFC),
                        borderColor: AppColors.slate200,
                        items: [
                          DropdownMenuItem(
                            value: '',
                            child: Text(
                              AppTranslations.pick(lang, en: 'Unassigned / Independent', mr: 'स्वतंत्र कार्यकर्ता', hi: 'स्वतंत्र कार्यकर्ता'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          ...candidateOptions.map((c) {
                            final label = c.constituency != null && c.constituency!.trim().isNotEmpty
                                ? '${c.name} - ${c.party} (${c.constituency!.trim()})'
                                : '${c.name} - ${c.party}';
                            return DropdownMenuItem(
                              value: c.id,
                              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                            );
                          }),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setModalState(() => selectedCandidateId = val);
                            draft.notifyChanged();
                          }
                        },
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Strongholds
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Strongholds / Highly Active Areas (Comma separated)',
                        mr: 'प्रभाव क्षेत्रे (स्वल्पविरामाने वेगळे करा)',
                        hi: 'प्रभाव क्षेत्र / गढ़ (अल्पविराम से अलग करें)',
                      ),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: strongholdsController,
                      decoration: desktopInputDecoration(
                        hintText: AppTranslations.pick(
                          lang,
                          en: 'e.g. Ward 12 Lane 3, Shivaji Park, Durga Nagar',
                          mr: 'उदा. प्रभाग १२ गल्ली ३, शिवाजी पार्क',
                          hi: 'उदा. वार्ड १२ गली ३, शिवाजी पार्क',
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Notes / Strategy
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Internal Notes / Tactical Strategy',
                        mr: 'अंतर्गत नोंदी / राजकीय रणनीती',
                        hi: 'आंतरिक नोट्स / राजनीतिक रणनीति',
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
                          en: 'Add internal profiling, voter links, or campaign tactics...',
                          mr: 'राजकीय पार्श्वभूमी, प्रभाव किंवा मोहीम धोरण जोडा...',
                          hi: 'राजनीतिक पृष्ठभूमि, प्रभाव या अभियान रणनीति जोड़ें...',
                        ),
                      ),
                    ),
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

  void _showDeleteConfirm(OppositionMemberModel item) {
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
              en: 'Delete Profile',
              mr: 'प्रोफाइल हटवा',
              hi: 'प्रोफ़ाइल हटाएं',
            ),
          ),
          content: AppTranslatedText(
            item.name,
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
                final repo = ref.read(oppositionRepoProvider);
                await repo.deleteMember(item.id);
                if (ctx.mounted) Navigator.pop(ctx);
                _fetchMembers();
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
    final filtered = _filteredMembers;
    final visible = _visibleMembers;
    final candidateCount = _members.where((m) => m.isCandidate).length;
    final workerCount = _members.length - candidateCount;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          _buildHeader(filtered.length, lang),
          const SizedBox(height: 20),

          // Stats
          _buildStatsRow(candidateCount, workerCount, lang),
          const SizedBox(height: 24),

          DesktopOverviewCard(
            title: AppTranslations.pick(
              lang,
              en: 'Opposition Overview',
              mr: 'विरोधी पक्ष आढावा',
              hi: 'विपक्ष अवलोकन',
            ),
            count: filtered.length,
            lang: lang,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Search & Filter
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
                    label: AppTranslations.pick(
                      lang,
                      en: 'opposition members',
                      mr: 'विरोधी सदस्य',
                      hi: 'विपक्षी सदस्य',
                    ),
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
                  const Icon(Icons.visibility_outlined, size: 26, color: Color(0xFF0369A1)),
                  const SizedBox(width: 10),
                  Text(
                    AppTranslations.pick(
                      lang,
                      en: 'Opposition Info',
                      mr: 'विरोधी पक्ष माहिती',
                      hi: 'विपक्षी जानकारी',
                    ),
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF0F172A), letterSpacing: -0.5),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE0F2FE),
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
                  en: 'Track opposition candidates, key cadres and local political strongholds',
                  mr: 'विरोधी उमेदवार, प्रमुख कार्यकर्ते आणि स्थानिक राजकीय बालेकिल्ले ट्रॅक करा',
                  hi: 'विपक्षी उम्मीदवारों, प्रमुख कार्यकर्ताओं और स्थानीय राजनीतिक गढ़ों को ट्रैक करें',
                ),
                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),

        // Actions Row matching OppositionManagement.tsx
        Row(
          children: [
            // Download Report
            OutlinedButton.icon(
              onPressed: () {
                final repo = ref.read(oppositionRepoProvider);
                OppositionReportGenerator.generateAndPrintReport(
                  context: context,
                  members: _filteredMembers,
                  getCandidateName: repo.getCandidateName,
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
              onPressed: () => _showAddMemberModal(),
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
                      en: 'Add Profile',
                      mr: 'प्रोफाइल जोडा',
                      hi: 'प्रोफ़ाइल जोड़ें',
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

  Widget _buildStatsRow(int candidates, int workers, String lang) {
    return Row(
      children: [
        Expanded(
          child: _buildMetricCard(
            AppTranslations.pick(lang, en: 'Total Tracked', mr: 'एकूण नोंदणीकृत', hi: 'कुल ट्रैक किए गए'),
            AppTranslations.formatDigits(_members.length, lang),
            Icons.groups_outlined,
            const Color(0xFF475569),
            const Color(0xFFF1F5F9),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildMetricCard(
            AppTranslations.pick(lang, en: 'Candidates', mr: 'उमेदवार', hi: 'उम्मीदवार'),
            AppTranslations.formatDigits(candidates, lang),
            Icons.campaign_rounded,
            const Color(0xFF0369A1),
            const Color(0xFFF0F9FF),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildMetricCard(
            AppTranslations.pick(lang, en: 'Key Workers', mr: 'प्रमुख कार्यकर्ते', hi: 'प्रमुख कार्यकर्ता'),
            AppTranslations.formatDigits(workers, lang),
            Icons.person_pin_circle_outlined,
            const Color(0xFF475569),
            const Color(0xFFF8FAFC),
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
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text(value, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
            ],
          ),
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
        // Main Search (flex 4)
        Expanded(
          flex: 4,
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
                  en: 'Search leader by name, party, area...',
                  mr: 'नाव, पक्ष, परिसरानुसार नेता शोधा...',
                  hi: 'नाम, दल, क्षेत्र के अनुसार नेता खोजें...',
                ),
                hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF94A3B8)),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),

        // Record Type Filter (flex 3)
        Expanded(
          flex: 3,
          child: AppDropdown<String>(
            value: _typeFilter,
            height: 44,
            prefixIcon: const Icon(Icons.people_outline, size: 16, color: Color(0xFF94A3B8)),
            backgroundColor: Colors.white,
            borderColor: const Color(0xFFE2E8F0),
            items: [
              DropdownMenuItem(
                value: 'all',
                child: Text(AppTranslations.pick(lang, en: 'All Types', mr: 'सर्व प्रकार', hi: 'सभी प्रकार')),
              ),
              DropdownMenuItem(
                value: 'candidates',
                child: Text(AppTranslations.pick(lang, en: 'Opposition Candidate', mr: 'विरोधी उमेदवार', hi: 'विपक्षी उम्मीदवार')),
              ),
              DropdownMenuItem(
                value: 'workers',
                child: Text(AppTranslations.pick(lang, en: 'Opposition Worker', mr: 'विरोधी कार्यकर्ता', hi: 'विपक्षी कार्यकर्ता')),
              ),
            ],
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  _typeFilter = val;
                  _displayedLimit = 20;
                });
              }
            },
          ),
        ),
        const SizedBox(width: 12),

        // Party Filter (flex 3)
        Expanded(
          flex: 3,
          child: AppDropdown<String>(
            value: _uniqueParties.contains(_partyFilter) ? _partyFilter : 'All',
            height: 44,
            prefixIcon: const Icon(Icons.flag_outlined, size: 16, color: Color(0xFF94A3B8)),
            backgroundColor: Colors.white,
            borderColor: const Color(0xFFE2E8F0),
            items: _uniqueParties.map((party) {
              if (party == 'All') {
                return DropdownMenuItem(
                  value: 'All',
                  child: Text(AppTranslations.pick(lang, en: 'All Opposition Parties', mr: 'सर्व विरोधी पक्ष', hi: 'सभी विपक्षी दल')),
                );
              }
              final match = OppositionRepository.partySuggestions.where((p) => p.val == party).firstOrNull;
              final label = match != null
                  ? AppTranslations.pick(lang, en: match.en, mr: match.mr, hi: match.hi)
                  : party;
              return DropdownMenuItem(
                value: party,
                child: Text(label, overflow: TextOverflow.ellipsis),
              );
            }).toList(),
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  _partyFilter = val;
                  _displayedLimit = 20;
                });
              }
            },
          ),
        ),
        const SizedBox(width: 12),

        // Area Filter (flex 2)
        Expanded(
          flex: 2,
          child: AppDropdown<String>(
            value: _areaFilter,
            height: 44,
            prefixIcon: const Icon(Icons.location_on_outlined, size: 16, color: Color(0xFF94A3B8)),
            backgroundColor: Colors.white,
            borderColor: const Color(0xFFE2E8F0),
            items: _uniqueAreas.map((area) {
              final label = area == 'All'
                  ? AppTranslations.getAllAreas(lang)
                  : AppTranslations.getAreaName(area, lang);
              return DropdownMenuItem(
                value: area,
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
        ),
      ],
    );
  }

  Widget _buildCardGrid(List<OppositionMemberModel> items, String lang) {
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
            const Icon(Icons.shield_outlined, size: 48, color: Color(0xFFCBD5E1)),
            const SizedBox(height: 12),
            Text(
              AppTranslations.pick(
                lang,
                en: 'No opposition members found',
                mr: 'कोणतेही विरोधी सदस्य सापडले नाहीत',
                hi: 'कोई विपक्षी सदस्य नहीं मिला',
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
          targetCardWidth: 285,
          spacing: 20,
          minColumns: 2,
          maxColumns: 7,
        );
        final cardWidth = (constraints.maxWidth - (crossAxisCount - 1) * 20) / crossAxisCount;
        final repo = ref.read(oppositionRepoProvider);

        return Wrap(
          spacing: 20,
          runSpacing: 20,
          children: items.map((item) {
            final roleText = (item.role != null && item.role!.trim().isNotEmpty)
                ? item.role!.trim()
                : (item.isCandidate
                    ? AppTranslations.pick(lang, en: 'Candidate', mr: 'उमेदवार', hi: 'उम्मीदवार')
                    : AppTranslations.pick(lang, en: 'Worker', mr: 'कार्यकर्ता', hi: 'कार्यकर्ता'));
            final areaRaw = (item.area ?? '').trim();
            final hasArea = areaRaw.isNotEmpty;
            final areaLabel = hasArea ? AppTranslations.getAreaName(areaRaw, lang) : '';
            final linkedCandidateName = (!item.isCandidate && item.candidateId != null && item.candidateId!.isNotEmpty)
                ? repo.getCandidateName(item.candidateId!)
                : '';

            return SizedBox(
              width: cardWidth,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => OppositionDetailScreen(member: item)),
                  ).then((_) => _fetchMembers());
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: item.isCandidate ? const Color(0xFFBAE6FD) : const Color(0xFFE2E8F0)),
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
                              child: AppTranslatedText(
                                item.partyFullLabelFor(lang),
                                targetLanguage: lang,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0369A1)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: item.isCandidate ? const Color(0xFFE0F2FE) : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(100),
                            ),
                            child: Text(
                              item.typeLabel(lang),
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: item.isCandidate ? const Color(0xFF0369A1) : const Color(0xFF64748B)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Name
                      AppTranslatedText(
                        item.name,
                        isName: true,
                        targetLanguage: lang,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                      ),
                      const SizedBox(height: 4),

                      // Role & Area
                      Row(
                        children: [
                          Flexible(
                            child: AppTranslatedText(
                              roleText,
                              targetLanguage: lang,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                            ),
                          ),
                          if (hasArea) ...[
                            const Text(' · ', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                            Flexible(
                              child: AppTranslatedText(
                                areaLabel,
                                targetLanguage: lang,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                              ),
                            ),
                          ],
                        ],
                      ),

                      if (item.isCandidate &&
                          ((item.constituency != null && item.constituency!.trim().isNotEmpty) ||
                              (item.candidacyStatus != null && item.candidacyStatus!.trim().isNotEmpty))) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if (item.candidacyStatus != null && item.candidacyStatus!.trim().isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  item.candidacyStatusLabel(lang),
                                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                                ),
                              ),
                            if (item.constituency != null && item.constituency!.trim().isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF0F9FF),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: AppTranslatedText(
                                  item.constituency!.trim(),
                                  targetLanguage: lang,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF0369A1)),
                                ),
                              ),
                          ],
                        ),
                      ] else if (linkedCandidateName.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Icon(Icons.link_rounded, size: 13, color: Color(0xFF0284C7)),
                            const SizedBox(width: 4),
                            Expanded(
                              child: AppTranslatedText(
                                linkedCandidateName,
                                isName: true,
                                targetLanguage: lang,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF0369A1)),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 10),

                      // Strongholds
                      if (item.strongholds.isNotEmpty) ...[
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: item.strongholds.take(3).map((s) {
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(4), border: Border.all(color: const Color(0xFFE2E8F0))),
                              child: AppTranslatedText(
                                s,
                                targetLanguage: lang,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 10, color: Color(0xFF475569)),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 10),
                      ],

                      if (item.activities.isNotEmpty || item.negativeStories.isNotEmpty) ...[
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            if (item.activities.isNotEmpty)
                              Text(
                                '${AppTranslations.formatDigits('${item.activities.length}', lang)} ${AppTranslations.pick(lang, en: 'Activities', mr: 'उपक्रम', hi: 'गतिविधियाँ')}',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                              ),
                            if (item.negativeStories.isNotEmpty)
                              Text(
                                '${AppTranslations.formatDigits('${item.negativeStories.length}', lang)} ${AppTranslations.pick(lang, en: 'Controversies', mr: 'वादग्रस्त प्रकरणे', hi: 'विवाद')}',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                      ],

                      // Bottom Action Buttons
                      Container(
                        padding: const EdgeInsets.only(top: 8),
                        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFF1F5F9)))),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            if (item.mobile != null && item.mobile!.isNotEmpty)
                              Row(
                                children: [
                                  const Icon(Icons.phone_outlined, size: 12, color: Color(0xFF64748B)),
                                  const SizedBox(width: 4),
                                  Text(
                                    AppTranslations.formatDigits(item.mobile!, lang),
                                    style: const TextStyle(fontSize: 11, color: Color(0xFF475569)),
                                  ),
                                ],
                              )
                            else
                              const SizedBox(),
                            Row(
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined, size: 16),
                                  tooltip: AppTranslations.pick(lang, en: 'Edit', mr: 'संपादित करा', hi: 'संपादित करें'),
                                  onPressed: () => _showAddMemberModal(item: item),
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
        final crossAxisCount = DesktopResponsive.adaptiveGridColumns(
          constraints.maxWidth,
          targetCardWidth: 285,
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
            mainAxisExtent: 240,
          ),
          itemBuilder: (_, __) => Container(
            decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(20)),
          ),
        );
      },
    );
  }
}
