import '../../../../core/theme/app_colors.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/realtime_sync_service.dart';
import '../../../../core/services/translation_service.dart';
import '../../../../core/services/ward_setup_service.dart';
import '../../../providers/language_provider.dart';
import '../../common/desktop_modal_dialog.dart';
import '../../common/desktop_responsive.dart';
import 'package:flutter/material.dart';
import 'package:nagarsevak_mobile/core/services/form_draft_service.dart';
import 'package:nagarsevak_mobile/presentation/providers/tenant_provider.dart';
import 'package:nagarsevak_mobile/presentation/widgets/draft_status_banner.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../data/models/voter_application_model.dart';
import '../../../../data/models/voter_model.dart';
import '../../../../data/repositories/voter_applications_repository.dart';
import '../../../screens/voter_forms/voter_forms_report_generator.dart';
import '../../../widgets/app_dropdown.dart';
import '../../../widgets/app_load_more_footer.dart';
import '../../../widgets/app_required_fields_dialog.dart';

class DesktopVoterFormsView extends ConsumerStatefulWidget {
  const DesktopVoterFormsView({super.key});

  @override
  ConsumerState<DesktopVoterFormsView> createState() => _DesktopVoterFormsViewState();
}

class _DesktopVoterFormsViewState extends ConsumerState<DesktopVoterFormsView>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['voter_applications'];

  @override
  void onRealtimeSync() => _fetchApplications(showLoading: false);
  String _activeTab = 'forms'; // 'forms' | 'applications' matching VoterForms.tsx
  bool _loading = true;
  List<VoterApplicationModel> _applications = [];
  String _searchTerm = '';
  String _selectedStatus = 'All';
  String _selectedFormType = 'All';
  int _displayedLimit = 20;

  List<VoterApplicationModel> get _visibleApplications =>
      _applications.take(_displayedLimit).toList();

  @override
  void initState() {
    super.initState();
    _fetchApplications();
  }

  Future<void> _fetchApplications({bool showLoading = true}) async {
    if (showLoading) setState(() => _loading = true);
    try {
      final repo = ref.read(voterApplicationsRepoProvider);
      final list = await repo.getApplications(
        searchQuery: AppTranslations.normalizeAsciiDigits(_searchTerm),
        statusFilter: _selectedStatus,
        formTypeFilter: _selectedFormType,
      );
      if (mounted) {
        setState(() {
          _applications = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _applications = [];
          _loading = false;
        });
      }
    }
  }

  Future<void> _launchExternalUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _showAddModal({VoterApplicationModel? item}) {
    final nameController = TextEditingController(text: item?.applicantName ?? '');
    final mobileController = TextEditingController(text: item?.applicantMobile ?? '');
    final notesController = TextEditingController(text: item?.notes ?? '');
    final voterSearchCtrl = TextEditingController();
    String formType = VoterApplicationsRepository.normalizeFormType(item?.formType ?? 'Form 6');
    String status = VoterApplicationsRepository.normalizeStatus(item?.status ?? 'Submitted');
    String? linkedVoterId = (item?.voterId != null && item!.voterId!.trim().isNotEmpty)
        ? item.voterId!.trim()
        : null;
    bool isSearchMode = false;
    bool isSearchingVoter = false;
    List<VoterModel> voterSuggestions = [];
    bool isSaving = false;
    String? formError;

    final initialFormType = formType;
    final initialStatus = status;
    final initialVoterId = linkedVoterId;
    final draft = FormDraftBinding(
      draftKey: item == null ? 'voter_application_form' : 'voter_application_edit_${item.id}',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'name': nameController,
        'mobile': mobileController,
        'notes': notesController,
      },
      extraValues: () => {
        'formType': formType,
        'status': status,
        'linkedVoterId': linkedVoterId,
      },
      restoreExtra: (extra) {
        if (extra['formType'] is String && extra['formType'].toString().isNotEmpty) {
          formType = extra['formType'].toString();
        }
        if (extra['status'] is String && extra['status'].toString().isNotEmpty) {
          status = extra['status'].toString();
        }
        if (extra['linkedVoterId'] is String) {
          linkedVoterId = extra['linkedVoterId'].toString();
        }
      },
      hasExtraChanges: () =>
          formType != initialFormType ||
          status != initialStatus ||
          linkedVoterId != initialVoterId,
      resetExtra: () {
        formType = initialFormType;
        status = initialStatus;
        linkedVoterId = initialVoterId;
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
                        en: 'New Voter Registration Form',
                        mr: 'नवीन मतदार नोंदणी अर्ज',
                        hi: 'नया मतदाता पंजीकरण फॉर्म',
                      )
                    : AppTranslations.pick(
                        lang,
                        en: 'Edit Form Details',
                        mr: 'अर्ज तपशील संपादित करा',
                        hi: 'फॉर्म विवरण संपादित करें',
                      ),
                subtitle: AppTranslations.pick(
                  lang,
                  en: 'Election Commission Forms 6, 7, 8 tracking and submission',
                  mr: 'निवडणूक आयोग फॉर्म ६, ७, ८ ट्रॅकिंग आणि नोंदणी',
                  hi: 'चुनाव आयोग फॉर्म ६, ७, ८ ट्रैकिंग और सबमिशन',
                ),
                icon: Icons.description_rounded,
                width: 620,
                onClose: isSaving ? null : () => Navigator.pop(ctx),
                actions: [
                  DesktopModalDialog.cancelButton(
                    ctx,
                    onPressed: isSaving ? () {} : () => Navigator.pop(ctx),
                  ),
                  const SizedBox(width: 12),
                  DesktopModalDialog.primaryButton(
                    isLoading: isSaving,
                    text: item == null
                        ? AppTranslations.pick(
                            lang,
                            en: 'Save Form',
                            mr: 'अर्ज जतन करा',
                            hi: 'फॉर्म सहेजें',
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
                            AppTranslations.pick(lang, en: 'Applicant Name', mr: 'अर्जदाराचे नाव', hi: 'आवेदक का नाम'),
                            nameController.text.trim().isEmpty,
                          ),
                        ],
                      );
                      if (!ok) return;
                      final cleanMobile = AppTranslations.normalizeAsciiDigits(
                        mobileController.text.trim(),
                      ).replaceAll(RegExp(r'\D'), '');

                      final newApp = VoterApplicationModel(
                        id: item?.id ?? '',
                        voterId: linkedVoterId,
                        applicantName: nameController.text.trim(),
                        applicantMobile: cleanMobile.isNotEmpty ? cleanMobile : null,
                        formType: formType,
                        status: status,
                        notes: notesController.text.trim().isNotEmpty ? notesController.text.trim() : null,
                        createdAt: item?.createdAt ?? DateTime.now(),
                      );

                      setModalState(() {
                        formError = null;
                        isSaving = true;
                      });

                      final messenger = ScaffoldMessenger.of(context);
                      final repo = ref.read(voterApplicationsRepoProvider);
                      try {
                        if (item == null) {
                          await repo.addApplication(newApp);
                        } else {
                          await repo.updateApplication(newApp);
                        }
                        await draft.markSubmitted();
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (!mounted) return;
                        _fetchApplications();
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              item == null
                                  ? AppTranslations.pick(
                                      lang,
                                      en: 'Application logged successfully!',
                                      mr: 'अर्ज यशस्वीरित्या नोंदवला गेला!',
                                      hi: 'आवेदन सफलतापूर्वक दर्ज किया गया!',
                                    )
                                  : AppTranslations.pick(
                                      lang,
                                      en: 'Application details updated!',
                                      mr: 'अर्जाचे तपशील अद्यतनित केले!',
                                      hi: 'आवेदन विवरण अपडेट किया गया!',
                                    ),
                            ),
                            backgroundColor: const Color(0xFF0284C7),
                          ),
                        );
                      } catch (e) {
                        if (ctx.mounted) {
                          setModalState(() {
                            isSaving = false;
                            formError = e.toString().replaceFirst('Exception: ', '');
                          });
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
                    // Link Voter Toggle Card (matching Web VoterForms.tsx)
                    if (!isSearchMode && item == null && linkedVoterId == null) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0F9FF),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFBAE6FD)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: const BoxDecoration(
                                color: Color(0xFFE0F2FE),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.person_search_rounded, color: Color(0xFF0284C7), size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    AppTranslations.pick(
                                      lang,
                                      en: 'Link Voter from Roll',
                                      mr: 'मतदार यादीतून लिंक करा',
                                      hi: 'मतदाता सूची से लिंक करें',
                                    ),
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    AppTranslations.pick(
                                      lang,
                                      en: 'Search voter roll to auto-fill applicant name & mobile',
                                      mr: 'अर्जदाराचे नाव व मोबाईल स्वयंचलित भरण्यासाठी मतदार यादी शोधा',
                                      hi: 'आवेदक का नाम और मोबाइल स्वतः भरने के लिए मतदाता सूची खोजें',
                                    ),
                                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            OutlinedButton.icon(
                              onPressed: () => setModalState(() => isSearchMode = true),
                              icon: const Icon(Icons.search, size: 16),
                              label: Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'Search Voter List',
                                  mr: 'मतदार यादी शोधा',
                                  hi: 'मतदाता सूची खोजें',
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF0284C7),
                                backgroundColor: Colors.white,
                                side: const BorderSide(color: Color(0xFFBAE6FD)),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Dedicated Voter Search Panel
                    if (isSearchMode) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                TextButton.icon(
                                  onPressed: () => setModalState(() => isSearchMode = false),
                                  icon: const Icon(Icons.arrow_back, size: 16),
                                  label: Text(
                                    AppTranslations.pick(
                                      lang,
                                      en: 'Back to form',
                                      mr: 'अर्जाकडे परत जा',
                                      hi: 'फॉर्म पर वापस जाएं',
                                    ),
                                  ),
                                ),
                                Text(
                                  AppTranslations.pick(
                                    lang,
                                    en: 'Search Voter',
                                    mr: 'मतदार शोधा',
                                    hi: 'मतदाता खोजें',
                                  ),
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: voterSearchCtrl,
                              autofocus: true,
                              decoration: InputDecoration(
                                hintText: AppTranslations.pick(
                                  lang,
                                  en: 'Search by name, mobile or EPIC...',
                                  mr: 'नाव, मोबाईल किंवा ओळखपत्र (EPIC) नंबर...',
                                  hi: 'नाम, मोबाइल या EPIC नंबर से खोजें...',
                                ),
                                hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                                prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF64748B)),
                                suffixIcon: isSearchingVoter
                                    ? const Padding(
                                        padding: EdgeInsets.all(12),
                                        child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                                      )
                                    : null,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                                focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10)), borderSide: BorderSide(color: AppColors.brand600, width: 1.5)),
                                fillColor: Colors.white,
                                filled: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              ),
                              onChanged: (val) async {
                                final cleanQ = AppTranslations.normalizeAsciiDigits(val);
                                if (cleanQ.trim().length >= 2) {
                                  setModalState(() => isSearchingVoter = true);
                                  final results = await ref.read(voterApplicationsRepoProvider).searchVoters(cleanQ);
                                  if (ctx.mounted) {
                                    setModalState(() {
                                      voterSuggestions = results;
                                      isSearchingVoter = false;
                                    });
                                  }
                                } else {
                                  setModalState(() {
                                    voterSuggestions = [];
                                    isSearchingVoter = false;
                                  });
                                }
                              },
                            ),
                            if (voterSuggestions.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Container(
                                constraints: const BoxConstraints(maxHeight: 180),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                ),
                                child: ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: voterSuggestions.length,
                                  separatorBuilder: (_, _) => const Divider(height: 1),
                                  itemBuilder: (_, idx) {
                                    final v = voterSuggestions[idx];
                                    return ListTile(
                                      dense: true,
                                      title: AppTranslatedText(
                                        v.displayNameFor(lang),
                                        targetLanguage: lang,
                                        isName: true,
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                      ),
                                      subtitle: Text(
                                        '${AppTranslations.formatDigits(v.age, lang)}${AppTranslations.pick(lang, en: "Y", mr: "व", hi: "व")} • ${v.genderLabel(lang)} • EPIC: ${AppTranslations.formatDigits(v.epicNo, lang)}',
                                        style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                                      ),
                                      trailing: const Icon(Icons.add_circle_outline_rounded, color: Color(0xFF0284C7), size: 20),
                                      onTap: () {
                                        setModalState(() {
                                          nameController.text = v.displayNameFor(lang);
                                          if (v.mobile != null && v.mobile!.isNotEmpty) {
                                            mobileController.text = v.mobile!;
                                          }
                                          linkedVoterId = v.id;
                                          isSearchMode = false;
                                          voterSuggestions = [];
                                          voterSearchCtrl.clear();
                                        });
                                      },
                                    );
                                  },
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Linked Voter Display
                    if (linkedVoterId != null && linkedVoterId!.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE0F2FE),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFBAE6FD)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.check_circle_rounded, size: 16, color: Color(0xFF0284C7)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${AppTranslations.pick(lang, en: "Linked to Voter ID", mr: "मतदार ओळखपत्र क्र. शी लिंक केले", hi: "मतदाता पहचान पत्र क्र. से लिंक किया गया")}: ${AppTranslations.formatDigits(linkedVoterId, lang)}',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF0369A1)),
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                setModalState(() => linkedVoterId = null);
                                draft.notifyChanged();
                              },
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                AppTranslations.pick(lang, en: 'Remove', mr: 'काढून टाका', hi: 'हटाएं'),
                                style: const TextStyle(fontSize: 12, color: Color(0xFF475569), decoration: TextDecoration.underline),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Applicant Name
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Applicant Name *',
                        mr: 'अर्जदाराचे नाव *',
                        hi: 'आवेदक का नाम *',
                      ),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: nameController,
                      decoration: InputDecoration(
                        hintText: AppTranslations.pick(
                          lang,
                          en: 'e.g. Sagar R. Shinde...',
                          mr: 'उदा. सागर रा. शिंदे...',
                          hi: 'जैसे सागर आर. शिंदे...',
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

                    // Mobile & Form Type
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'Mobile Number',
                                  mr: 'मोबाईल नंबर',
                                  hi: 'मोबाइल नंबर',
                                ),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: mobileController,
                                keyboardType: TextInputType.phone,
                                decoration: InputDecoration(
                                  hintText: AppTranslations.formatDigits('98XXXXXXXX', lang),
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
                                  en: 'Form Type *',
                                  mr: 'अर्जाचा प्रकार *',
                                  hi: 'फॉर्म का प्रकार *',
                                ),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              AppDropdown<String>(
                                value: formType,
                                height: 44,
                                backgroundColor: const Color(0xFFF8FAFC),
                                borderColor: const Color(0xFFE2E8F0),
                                items: {
                                  ...VoterApplicationsRepository.canonicalFormTypes,
                                  ...ref.watch(wardSetupProvider).voterFormTypes.where((e) => e.trim().isNotEmpty),
                                  formType,
                                }.map((f) {
                                  final isCanonical = VoterApplicationsRepository.canonicalFormTypes.contains(f);
                                  final label = isCanonical
                                      ? VoterApplicationModel(
                                          id: '',
                                          applicantName: '',
                                          formType: f,
                                          createdAt: DateTime.now(),
                                        ).formTypeLabel(lang)
                                      : f;
                                  return DropdownMenuItem(value: f, child: Text(label));
                                }).toList(),
                                onChanged: (val) {
                                  if (val != null) {
                                    setModalState(() => formType = val);
                                    draft.notifyChanged();
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Status
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Application Status',
                        mr: 'अर्जाची स्थिती',
                        hi: 'आवेदन की स्थिति',
                      ),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    AppDropdown<String>(
                      value: status,
                      height: 44,
                      backgroundColor: const Color(0xFFF8FAFC),
                      borderColor: const Color(0xFFE2E8F0),
                      items: [
                        DropdownMenuItem(
                          value: 'Submitted',
                          child: Text(AppTranslations.pick(lang, en: 'Submitted', mr: 'दाखल केला', hi: 'जमा किया गया')),
                        ),
                        DropdownMenuItem(
                          value: 'Pending',
                          child: Text(AppTranslations.pick(lang, en: 'Pending', mr: 'प्रलंबित', hi: 'लंबित')),
                        ),
                        DropdownMenuItem(
                          value: 'Approved',
                          child: Text(AppTranslations.pick(lang, en: 'Approved', mr: 'मंजूर', hi: 'स्वीकृत')),
                        ),
                        DropdownMenuItem(
                          value: 'Rejected',
                          child: Text(AppTranslations.pick(lang, en: 'Rejected', mr: 'नाकारला', hi: 'अस्वीकृत')),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() => status = val);
                          draft.notifyChanged();
                        }
                      },
                    ),
                    const SizedBox(height: 16),

                    // Notes
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Reference No. & Notes',
                        mr: 'संदर्भ क्रमांक आणि नोंदी',
                        hi: 'संदर्भ संख्या और नोट्स',
                      ),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: notesController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: AppTranslations.pick(
                          lang,
                          en: 'ECI application reference no. or notes...',
                          mr: 'निवडणूक आयोग संदर्भ क्र. किंवा नोंदी...',
                          hi: 'ईसीआई आवेदन संदर्भ सं. या नोट्स...',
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

                    if (formError != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline, size: 18, color: Color(0xFFDC2626)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                formError!,
                                style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 13, fontWeight: FontWeight.w500),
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
          );
        },
      ),
    ).whenComplete(() {
      modalAlive = false;
      draft.dispose();
    });
  }

  void _showDeleteConfirm(VoterApplicationModel item) {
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
              en: 'Delete Application',
              mr: 'अर्ज हटवा',
              hi: 'आवेदन हटाएं',
            ),
          ),
          content: AppTranslatedText(
            item.applicantName,
            isName: true,
            targetLanguage: lang,
            builder: (context, translatedName) => Text(
              AppTranslations.pick(
                lang,
                en: 'Are you sure you want to delete application for "$translatedName"?',
                mr: '"$translatedName" यांचा अर्ज हटवायचा आहे का?',
                hi: 'क्या आप वाकई "$translatedName" का आवेदन हटाना चाहते हैं?',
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
                final messenger = ScaffoldMessenger.of(context);
                final repo = ref.read(voterApplicationsRepoProvider);
                try {
                  await repo.deleteApplication(item.id);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (!mounted) return;
                  _fetchApplications();
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        AppTranslations.pick(
                          lang,
                          en: 'Application deleted successfully',
                          mr: 'अर्ज यशस्वीरित्या हटवला',
                          hi: 'आवेदन सफलतापूर्वक हटा दिया गया',
                        ),
                      ),
                    ),
                  );
                } catch (e) {
                  if (ctx.mounted) Navigator.pop(ctx);
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(e.toString().replaceFirst('Exception: ', '')),
                      backgroundColor: const Color(0xFFDC2626),
                    ),
                  );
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
    final pad = DesktopResponsive.of(context).contentPadding;

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: pad, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header + Two Division Underline Tabs matching VoterForms.tsx
          _buildHeader(_applications.length, lang),
          const SizedBox(height: 18),
          _buildTabBar(lang),
          const SizedBox(height: 24),

          if (_activeTab == 'forms')
            _buildFormsDivision(lang)
          else
            _buildApplicationsHistoryDivision(lang),
        ],
      ),
    );
  }

  Widget _buildHeader(int count, String lang) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.description_outlined, size: 26, color: Color(0xFF0369A1)),
                  const SizedBox(width: 10),
                  Text(
                    AppTranslations.pick(
                      lang,
                      en: 'Voter Forms',
                      mr: 'मतदार अर्ज',
                      hi: 'मतदाता फॉर्म',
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
                  en: 'Official ECI Form 6, Form 7, Form 8 & application tracker',
                  mr: 'अधिकृत निवडणूक आयोग फॉर्म ६, ७, ८ आणि अर्ज ट्रॅकर',
                  hi: 'आधिकारिक चुनाव आयोग फॉर्म ६, ७, ८ और आवेदन ट्रैकर',
                ),
                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),

        // Actions Row matching VoterForms.tsx: Download PDF (when on applications tab) + Log Application
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (_activeTab == 'applications')
              OutlinedButton.icon(
                onPressed: () {
                  VoterFormsReportGenerator.generateAndPrintReport(
                    context: context,
                    applications: _applications,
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
                  style: const TextStyle(color: Color(0xFF0369A1), fontWeight: FontWeight.w600, fontSize: 13.5),
                ),
                style: OutlinedButton.styleFrom(
                  backgroundColor: const Color(0xFFF0F9FF),
                  side: const BorderSide(color: Color(0xFFBAE6FD)),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ElevatedButton.icon(
              onPressed: () => _showAddModal(),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(
                AppTranslations.pick(
                  lang,
                  en: 'Log Application',
                  mr: 'अर्ज नोंदवा',
                  hi: 'आवेदन दर्ज करें',
                ),
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTabBar(String lang) {
    final countStr = AppTranslations.formatDigits(_applications.length, lang);
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1)),
      ),
      child: Row(
        children: [
          _buildDivisionTab(
            id: 'forms',
            label: AppTranslations.pick(
              lang,
              en: 'Voter Forms',
              mr: 'मतदार अर्ज',
              hi: 'मतदाता फॉर्म',
            ),
          ),
          const SizedBox(width: 24),
          _buildDivisionTab(
            id: 'applications',
            label: AppTranslations.pick(
              lang,
              en: 'Applications History ($countStr)',
              mr: 'अर्जांचा इतिहास ($countStr)',
              hi: 'आवेदन इतिहास ($countStr)',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDivisionTab({required String id, required String label}) {
    final isActive = _activeTab == id;
    return InkWell(
      onTap: () => setState(() => _activeTab = id),
      hoverColor: Colors.transparent,
      splashColor: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.only(bottom: 10, left: 2, right: 2),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isActive ? const Color(0xFF0284C7) : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
            color: isActive ? const Color(0xFF0284C7) : const Color(0xFF64748B),
          ),
        ),
      ),
    );
  }

  Widget _buildFormsDivision(String lang) {
    final forms = [
      _WebEciFormCardData(
        id: 'search',
        icon: Icons.search_rounded,
        bg: const Color(0xFFF8FAFC),
        border: const Color(0xFFF1F5F9),
        iconBorder: const Color(0xFFCBD5E1),
        accentColor: const Color(0xFF0284C7),
        title: AppTranslations.pick(
          lang,
          en: 'Search in Electoral Roll',
          mr: 'मतदार यादीत नाव शोधा',
          hi: 'मतदाता सूची में खोजें',
        ),
        description: AppTranslations.pick(
          lang,
          en: 'Search your name in the voter list and download your Voter Information Slip.',
          mr: 'मतदार यादीत तुमचे नाव शोधा आणि तुमची मतदार माहिती चिठ्ठी डाउनलोड करा.',
          hi: 'मतदाता सूची में अपना नाम खोजें और अपनी मतदाता सूचना पर्ची डाउनलोड करें।',
        ),
        requirements: [
          AppTranslations.pick(
            lang,
            en: 'Search by Details (Name, Age, Gender, District)',
            mr: 'वैयक्तिक माहितीद्वारे शोध (नाव, वय, लिंग, जिल्हा)',
            hi: 'व्यक्तिगत विवरण से खोजें (नाम, आयु, लिंग, जिला)',
          ),
          AppTranslations.pick(
            lang,
            en: 'Search by EPIC Number',
            mr: 'ओळखपत्र (EPIC) क्रमांकाद्वारे शोध',
            hi: 'EPIC नंबर से खोजें',
          ),
          AppTranslations.pick(
            lang,
            en: 'Search by Mobile Number',
            mr: 'मोबाईल क्रमांकाद्वारे शोध',
            hi: 'मोबाइल नंबर से खोजें',
          ),
        ],
        url: 'https://electoralsearch.eci.gov.in',
      ),
      _WebEciFormCardData(
        id: 'form6',
        icon: Icons.person_add_alt_1_rounded,
        bg: const Color(0xFFEFF6FF),
        border: const Color(0xFFDBEAFE),
        iconBorder: const Color(0xFFBFDBFE),
        accentColor: const Color(0xFF2563EB),
        title: AppTranslations.pick(
          lang,
          en: 'Form 6: New Voter Registration',
          mr: 'फॉर्म ६: नवीन मतदार नोंदणी',
          hi: 'फॉर्म ६: नया मतदाता पंजीकरण',
        ),
        description: AppTranslations.pick(
          lang,
          en: 'For registering as a new voter (18+ years) or shifting from one constituency to another.',
          mr: 'नवीन मतदार (१८+ वर्षे) म्हणून नोंदणी करण्यासाठी किंवा एका मतदारसंघातून दुसऱ्या मतदारसंघात स्थलांतरासाठी.',
          hi: 'नए मतदाता (18+ वर्ष) के रूप में पंजीकरण करने या एक निर्वाचन क्षेत्र से दूसरे में स्थानांतरित होने के लिए।',
        ),
        requirements: [
          AppTranslations.pick(
            lang,
            en: 'Passport size photograph',
            mr: 'पासपोर्ट आकाराचे छायाचित्र',
            hi: 'पासपोर्ट साइज फोटो',
          ),
          AppTranslations.pick(
            lang,
            en: 'Age Proof (Birth Certificate / Aadhar / PAN / Marksheet)',
            mr: 'वयाचा पुरावा (जन्म दाखला / आधार / पॅन / गुणपत्रिका)',
            hi: 'आयु प्रमाण (जन्म प्रमाण पत्र / आधार / पैन / अंकसूची)',
          ),
          AppTranslations.pick(
            lang,
            en: 'Address Proof (Utility Bill / Aadhar / Ration Card / Passport)',
            mr: 'पत्त्याचा पुरावा (वीज बिल / आधार / रेशन कार्ड / पासपोर्ट)',
            hi: 'पता प्रमाण (बिजली बिल / आधार / राशन कार्ड / पासपोर्ट)',
          ),
          AppTranslations.pick(
            lang,
            en: 'Declaration of Date of Birth (for 21+ yrs)',
            mr: 'जन्मतारखेचे घोषणापत्र (२१+ वर्षांसाठी)',
            hi: 'जन्म तिथि की घोषणा (21+ वर्ष के लिए)',
          ),
        ],
        url: 'https://voters.eci.gov.in/form6',
      ),
      _WebEciFormCardData(
        id: 'form7',
        icon: Icons.person_remove_alt_1_rounded,
        bg: const Color(0xFFF8FAFC),
        border: const Color(0xFFE2E8F0),
        iconBorder: const Color(0xFFCBD5E1),
        accentColor: const Color(0xFF334155),
        title: AppTranslations.pick(
          lang,
          en: 'Form 7: Objection / Deletion',
          mr: 'फॉर्म ७: हरकत / नाव वगळणे',
          hi: 'फॉर्म ७: आपत्ति / नाम विलोपन',
        ),
        description: AppTranslations.pick(
          lang,
          en: 'For objecting to inclusion or requesting deletion of name due to death or shifting.',
          mr: 'नावाच्या समावेशावर हरकत घेण्यासाठी किंवा मृत्यू/स्थलांतरामुळे नाव वगळण्याची विनंती करण्यासाठी.',
          hi: 'नाम शामिल करने पर आपत्ति या मृत्यु/स्थानांतरण के कारण नाम हटाने के अनुरोध के लिए।',
        ),
        requirements: [
          AppTranslations.pick(
            lang,
            en: 'EPIC Number of self and objector',
            mr: 'स्वतःचा आणि हरकत घेणाऱ्याचा EPIC क्रमांक',
            hi: 'स्वयं और आपत्तिकर्ता का EPIC नंबर',
          ),
          AppTranslations.pick(
            lang,
            en: 'Death Certificate / Shifting proof (for deletion)',
            mr: 'मृत्यू दाखला / स्थलांतर पुरावा (नाव वगळण्यासाठी)',
            hi: 'मृत्यु प्रमाण पत्र / स्थानांतरण प्रमाण (हटाने के लिए)',
          ),
        ],
        url: 'https://voters.eci.gov.in/form7',
      ),
      _WebEciFormCardData(
        id: 'form8',
        icon: Icons.how_to_reg_rounded,
        bg: const Color(0xFFF0F9FF),
        border: const Color(0xFFE0F2FE),
        iconBorder: const Color(0xFFBAE6FD),
        accentColor: const Color(0xFF0284C7),
        title: AppTranslations.pick(
          lang,
          en: 'Form 8: Correction of Entries',
          mr: 'फॉर्म ८: नोंदींमध्ये दुरुस्ती',
          hi: 'फॉर्म ८: प्रविष्टियों में सुधार',
        ),
        description: AppTranslations.pick(
          lang,
          en: 'For shifting of residence, correction of entries in electoral roll, or replacement of EPIC.',
          mr: 'निवासस्थान बदल, मतदार यादीतील नोंदी दुरुस्ती किंवा नवीन ओळखपत्रासाठी (EPIC).',
          hi: 'निवास स्थानांतरण, मतदाता सूची प्रविष्टि में सुधार या डुप्लिकेट EPIC के लिए।',
        ),
        requirements: [
          AppTranslations.pick(
            lang,
            en: 'Existing EPIC Number',
            mr: 'विद्यमान ओळखपत्र (EPIC) क्रमांक',
            hi: 'मौजूदा EPIC नंबर',
          ),
          AppTranslations.pick(
            lang,
            en: 'Identity Proof',
            mr: 'ओळखीचा पुरावा',
            hi: 'पहचान प्रमाण',
          ),
          AppTranslations.pick(
            lang,
            en: 'New Address Proof (for shifting)',
            mr: 'नवीन पत्त्याचा पुरावा (स्थलांतरासाठी)',
            hi: 'नया पता प्रमाण (स्थानांतरण के लिए)',
          ),
          AppTranslations.pick(
            lang,
            en: 'Copy of FIR (if EPIC is lost)',
            mr: 'FIR ची प्रत (EPIC हरवले असल्यास)',
            hi: 'FIR की प्रति (यदि EPIC खो गया है)',
          ),
        ],
        url: 'https://voters.eci.gov.in/form8',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = DesktopResponsive.adaptiveGridColumns(
          constraints.maxWidth,
          targetCardWidth: 320,
          spacing: 24,
          minColumns: 1,
          maxColumns: 4,
        );
        final rows = <List<_WebEciFormCardData>>[];
        for (int i = 0; i < forms.length; i += cols) {
          rows.add(forms.sublist(i, (i + cols).clamp(0, forms.length)));
        }

        return Column(
          children: [
            for (int r = 0; r < rows.length; r++) ...[
              if (r > 0) const SizedBox(height: 24),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (int c = 0; c < cols; c++) ...[
                      if (c > 0) const SizedBox(width: 24),
                      if (c < rows[r].length)
                        Expanded(child: _buildWebEciFormCard(rows[r][c], lang))
                      else
                        const Expanded(child: SizedBox()),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildWebEciFormCard(_WebEciFormCardData form, String lang) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [BoxShadow(color: Color(0x05000000), blurRadius: 4, offset: Offset(0, 1))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Card Header Band matching VoterForms.tsx
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: form.bg,
                border: Border(bottom: BorderSide(color: form.border)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: form.iconBorder),
                      boxShadow: const [BoxShadow(color: Color(0x08000000), blurRadius: 2, offset: Offset(0, 1))],
                    ),
                    child: Icon(form.icon, size: 28, color: form.accentColor),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      form.title,
                      style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                    ),
                  ),
                ],
              ),
            ),

            // Body + Required Documents + Apply Now button at bottom
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      form.description,
                      style: const TextStyle(fontSize: 13.5, color: Color(0xFF475569), height: 1.5),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        const Icon(Icons.assignment_outlined, size: 17, color: Color(0xFF94A3B8)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Required Documents',
                              mr: 'आवश्यक कागदपत्रे',
                              hi: 'आवश्यक दस्तावेज़',
                            ),
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (final req in form.requirements) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 2),
                              child: Icon(Icons.check_circle_outline_rounded, size: 15, color: Color(0xFF0284C7)),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                req,
                                style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569), height: 1.35),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const Spacer(),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () => _launchExternalUrl(form.url),
                        icon: Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Apply Now',
                            mr: 'अर्ज करा',
                            hi: 'अभी आवेदन करें',
                          ),
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                        ),
                        label: const Icon(Icons.open_in_new_rounded, size: 16),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: form.accentColor,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildApplicationsHistoryDivision(String lang) {
    final totalStr = AppTranslations.formatDigits(_applications.length, lang);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [BoxShadow(color: Color(0x05000000), blurRadius: 4, offset: Offset(0, 1))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Card Header matching VoterForms.tsx lines 495-508
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
              decoration: const BoxDecoration(
                color: Color(0xFFF8FAFC),
                border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE0F2FE),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.history_rounded, size: 20, color: Color(0xFF0369A1)),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Applications History',
                              mr: 'अर्जांचा इतिहास',
                              hi: 'आवेदन इतिहास',
                            ),
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Track all voter form applications',
                              mr: 'सर्व मतदार अर्जांचा मागोवा घ्या',
                              hi: 'सभी मतदाता फ़ॉर्म आवेदनों को ट्रैक करें',
                            ),
                            style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Total: $totalStr',
                        mr: 'एकूण: $totalStr',
                        hi: 'कुल: $totalStr',
                      ),
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                    ),
                  ),
                ],
              ),
            ),

            // Filters & Search Bar matching VoterForms.tsx lines 510-536
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: _buildFilterRow(lang),
            ),

            // Table / Empty State / Loading State
            if (_loading)
              _buildLoadingState()
            else if (_visibleApplications.isEmpty)
              _buildEmptyApplicationsState(lang)
            else
              _buildApplicationsTable(_visibleApplications, lang),

            if (!_loading && _applications.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: AppLoadMoreFooter(
                  currentCount: _visibleApplications.length,
                  totalCount: _applications.length,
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
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyApplicationsState(String lang) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 52, horizontal: 24),
      alignment: Alignment.center,
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: const BoxDecoration(
              color: Color(0xFFF1F5F9),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.description_outlined, size: 30, color: Color(0xFF94A3B8)),
          ),
          const SizedBox(height: 14),
          Text(
            AppTranslations.pick(
              lang,
              en: 'No applications logged yet',
              mr: 'अद्याप कोणतेही अर्ज नोंदवलेले नाहीत',
              hi: 'अभी तक कोई आवेदन दर्ज नहीं किया गया है',
            ),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
          ),
          const SizedBox(height: 4),
          Text(
            AppTranslations.pick(
              lang,
              en: 'Start by logging a new application.',
              mr: 'नवीन अर्ज नोंदवून सुरुवात करा.',
              hi: 'नया आवेदन दर्ज करके शुरुआत करें।',
            ),
            style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: () => _showAddModal(),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(
              AppTranslations.pick(
                lang,
                en: 'Log Application',
                mr: 'अर्ज नोंदवा',
                hi: 'आवेदन दर्ज करें',
              ),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0284C7),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterRow(String lang) {
    final statuses = [
      ('All', AppTranslations.pick(lang, en: 'All', mr: 'सर्व', hi: 'सभी')),
      ('Pending', AppTranslations.pick(lang, en: 'Pending', mr: 'प्रलंबित', hi: 'लंबित')),
      ('Submitted', AppTranslations.pick(lang, en: 'Submitted', mr: 'दाखल केला', hi: 'जमा किया गया')),
      ('Approved', AppTranslations.pick(lang, en: 'Approved', mr: 'मंजूर', hi: 'स्वीकृत')),
      ('Rejected', AppTranslations.pick(lang, en: 'Rejected', mr: 'नाकारला', hi: 'अस्वीकृत')),
    ];

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 320,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: TextField(
              onChanged: (val) {
                _displayedLimit = 20;
                _searchTerm = val;
                _fetchApplications();
              },
              decoration: InputDecoration(
                hintText: AppTranslations.pick(
                  lang,
                  en: 'Search applications...',
                  mr: 'अर्ज शोधा...',
                  hi: 'आवेदन खोजें...',
                ),
                hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                prefixIcon: const Icon(Icons.search, size: 17, color: Color(0xFF94A3B8)),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final s in statuses)
              InkWell(
                onTap: () {
                  setState(() {
                    _displayedLimit = 20;
                    _selectedStatus = s.$1;
                  });
                  _fetchApplications();
                },
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: _selectedStatus == s.$1 ? const Color(0xFF0F172A) : Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _selectedStatus == s.$1 ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Text(
                    s.$2,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: _selectedStatus == s.$1 ? Colors.white : const Color(0xFF475569),
                    ),
                  ),
                ),
              ),
            AppDropdown<String>(
              value: _selectedFormType,
              height: 36,
              width: 165,
              prefixIcon: const Icon(Icons.description_outlined, size: 15, color: Color(0xFF94A3B8)),
              backgroundColor: Colors.white,
              borderColor: const Color(0xFFE2E8F0),
              items: [
                DropdownMenuItem(
                  value: 'All',
                  child: Text(AppTranslations.pick(lang, en: 'All Forms', mr: 'सर्व अर्ज', hi: 'सभी फॉर्म'), style: const TextStyle(fontSize: 12.5)),
                ),
                ...VoterApplicationsRepository.canonicalFormTypes.map((f) {
                  final label = VoterApplicationModel(
                    id: '',
                    applicantName: '',
                    formType: f,
                    createdAt: DateTime.now(),
                  ).formTypeLabel(lang);
                  return DropdownMenuItem(value: f, child: Text(label, style: const TextStyle(fontSize: 12.5)));
                }),
              ],
              onChanged: (val) {
                if (val != null) {
                  setState(() {
                    _displayedLimit = 20;
                    _selectedFormType = val;
                  });
                  _fetchApplications();
                }
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildApplicationsTable(List<VoterApplicationModel> items, String lang) {
    final noNotesText = AppTranslations.pick(lang, en: 'No notes', mr: 'नोंद नाही', hi: 'कोई टिप्पणी नहीं');
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: constraints.maxWidth),
          child: DataTable(
            headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
            dataRowMinHeight: 58,
            dataRowMaxHeight: double.infinity,
            columnSpacing: 24,
            horizontalMargin: 24,
            columns: [
              DataColumn(
                label: Text(
                  AppTranslations.pick(lang, en: 'Applicant Name', mr: 'अर्जदाराचे नाव', hi: 'आवेदक का नाम'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF64748B)),
                ),
              ),
              DataColumn(
                label: Text(
                  AppTranslations.pick(lang, en: 'Form Type', mr: 'अर्जाचा प्रकार', hi: 'फॉर्म का प्रकार'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF64748B)),
                ),
              ),
              DataColumn(
                label: Text(
                  AppTranslations.pick(lang, en: 'Status', mr: 'स्थिती', hi: 'स्थिति'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF64748B)),
                ),
              ),
              DataColumn(
                label: Text(
                  AppTranslations.pick(lang, en: 'Date', mr: 'दिनांक', hi: 'दिनांक'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF64748B)),
                ),
              ),
              DataColumn(
                label: Text(
                  AppTranslations.pick(lang, en: 'Notes', mr: 'नोंदी', hi: 'टिप्पणी'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF64748B)),
                ),
              ),
              DataColumn(
                label: Text(
                  AppTranslations.pick(lang, en: 'Actions', mr: 'कृती', hi: 'कार्रवाई'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF64748B)),
                ),
              ),
            ],
            rows: items.map((app) {
              final formattedDate = AppTranslations.formatDate(app.createdAt, lang, pattern: 'dd MMM yyyy');
              final hasMobile = app.applicantMobile != null && app.applicantMobile!.trim().isNotEmpty;
              final mobileStr = hasMobile ? AppTranslations.formatDigits(app.applicantMobile!, lang) : '';
              final hasNotes = app.notes != null && app.notes!.trim().isNotEmpty;

              return DataRow(
                cells: [
                  DataCell(
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppTranslatedText(
                            app.applicantName,
                            isName: true,
                            targetLanguage: lang,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: Color(0xFF0F172A)),
                          ),
                          if (hasMobile) ...[
                            const SizedBox(height: 2),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.phone_outlined, size: 11.5, color: Color(0xFF64748B)),
                                const SizedBox(width: 4),
                                Text(mobileStr, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  DataCell(
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Text(
                        app.formTypeLabel(lang),
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                      ),
                    ),
                  ),
                  DataCell(
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: app.statusBgColor,
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(color: app.statusBorderColor),
                      ),
                      child: Text(
                        app.statusLabel(lang),
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: app.statusColor),
                      ),
                    ),
                  ),
                  DataCell(Text(formattedDate, style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)))),
                  DataCell(
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 260),
                      child: hasNotes
                          ? AppTranslatedText(
                              app.notes!,
                              targetLanguage: lang,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
                            )
                          : Text(
                              noNotesText,
                              style: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8), fontStyle: FontStyle.italic),
                            ),
                    ),
                  ),
                  DataCell(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 17, color: Color(0xFF64748B)),
                          tooltip: AppTranslations.pick(lang, en: 'Edit', mr: 'संपादित करा', hi: 'संपादित करें'),
                          onPressed: () => _showAddModal(item: app),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline_rounded, size: 17, color: Color(0xFFDC2626)),
                          tooltip: AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'हटाएं'),
                          onPressed: () => _showDeleteConfirm(app),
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
    );
  }

  Widget _buildLoadingState() {
    return Container(height: 240, alignment: Alignment.center, child: const CircularProgressIndicator(strokeWidth: 2.5));
  }
}

class _WebEciFormCardData {
  final String id;
  final IconData icon;
  final Color bg;
  final Color border;
  final Color iconBorder;
  final Color accentColor;
  final String title;
  final String description;
  final List<String> requirements;
  final String url;

  const _WebEciFormCardData({
    required this.id,
    required this.icon,
    required this.bg,
    required this.border,
    required this.iconBorder,
    required this.accentColor,
    required this.title,
    required this.description,
    required this.requirements,
    required this.url,
  });
}
