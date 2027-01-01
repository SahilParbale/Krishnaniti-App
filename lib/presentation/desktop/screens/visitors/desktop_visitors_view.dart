import 'package:flutter/material.dart';
import 'package:nagarsevak_mobile/core/services/form_draft_service.dart';
import 'package:nagarsevak_mobile/presentation/widgets/draft_status_banner.dart';
import '../../../../core/services/realtime_sync_service.dart';
import '../../../../core/services/ward_setup_service.dart';
import '../../common/desktop_overview_card.dart';
import '../../common/desktop_responsive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:nagarsevak_mobile/data/models/visitor_model.dart';
import 'package:nagarsevak_mobile/data/repositories/visitors_repository.dart';
import 'package:nagarsevak_mobile/presentation/desktop/common/desktop_modal_dialog.dart';
import 'package:nagarsevak_mobile/presentation/screens/visitors/visitor_report_generator.dart';
import 'package:nagarsevak_mobile/presentation/screens/visitors/visitor_thanksgiving_letter.dart';
import 'package:nagarsevak_mobile/presentation/providers/tenant_provider.dart';
import 'package:nagarsevak_mobile/presentation/widgets/app_dropdown.dart';
import 'package:nagarsevak_mobile/presentation/widgets/app_load_more_footer.dart';
import 'package:nagarsevak_mobile/presentation/widgets/app_required_fields_dialog.dart';
import 'package:nagarsevak_mobile/core/localization/app_translations.dart';
import 'package:nagarsevak_mobile/core/services/translation_service.dart';
import 'package:nagarsevak_mobile/presentation/providers/language_provider.dart';

/// Desktop Visitor Log View
/// - Full-width layout matching other desktop views
/// - Sticky Header: Title + Subtitle + [Download Report] + [Log Visitor] buttons
/// - Modal Dialog for Check-in / Registration & Edit
/// - Filters: Search bar, Area dropdown, Purpose pills
/// - Switchable Grid / Table views with card actions
class DesktopVisitorsView extends ConsumerStatefulWidget {
  const DesktopVisitorsView({super.key});

  @override
  ConsumerState<DesktopVisitorsView> createState() => _DesktopVisitorsViewState();
}

class _DesktopVisitorsViewState extends ConsumerState<DesktopVisitorsView>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['visitors'];

  @override
  void onRealtimeSync() => _loadVisitors(showLoading: false);
  String _viewMode = 'grid'; // 'grid' | 'table'
  String _searchQuery = '';
  String _selectedArea = 'All';
  String _selectedDate = 'All';
  String _purposeFilter = 'All';
  int _displayedLimit = 20;

  bool _loading = true;
  List<VisitorModel> _visitors = [];

  List<VisitorModel> get _visibleVisitors =>
      _filteredVisitors.take(_displayedLimit).toList();

  @override
  void initState() {
    super.initState();
    _loadVisitors();
  }

  Future<void> _loadVisitors({bool showLoading = true}) async {
    if (showLoading) setState(() => _loading = true);
    try {
      final repo = ref.read(visitorsRepoProvider);
      final list = await repo.getVisitors();
      if (mounted) {
        setState(() {
          _visitors = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<String> get _uniqueAreas {
    final areas = <String>{};
    for (final v in _visitors) {
      if (v.area != null && v.area!.trim().isNotEmpty) {
        areas.add(v.area!.trim());
      }
    }
    final sorted = areas.toList()..sort();
    return ['All', ...sorted];
  }

  List<String> get _uniqueDates {
    final dates = <String>{};
    for (final v in _visitors) {
      dates.add(DateFormat('yyyy-MM-dd').format(v.visitDate));
    }
    final sorted = dates.toList()..sort((a, b) => b.compareTo(a));
    return ['All', ...sorted];
  }

  List<VisitorModel> get _filteredVisitors {
    return _visitors.where((v) {
      if (_selectedArea != 'All' && v.area != _selectedArea) {
        return false;
      }
      if (_selectedDate != 'All' && DateFormat('yyyy-MM-dd').format(v.visitDate) != _selectedDate) {
        return false;
      }
      if (_purposeFilter != 'All') {
        final pLower = v.purpose.toLowerCase();
        if (_purposeFilter == 'Invitation' || _purposeFilter == 'Greeting') {
          if (pLower != 'invitation' && pLower != 'greeting') return false;
        } else if (pLower != _purposeFilter.toLowerCase()) {
          return false;
        }
      }
      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.toLowerCase().trim();
        final matchName = v.name.toLowerCase().contains(q);
        final matchPhone = v.mobile.contains(q);
        final matchRemarks = (v.remarks ?? '').toLowerCase().contains(q);
        if (!matchName && !matchPhone && !matchRemarks) return false;
      }
      return true;
    }).toList();
  }

  void _showVisitorModal({VisitorModel? item}) {
    final nameCtrl = TextEditingController(text: item?.name ?? '');
    final mobileCtrl = TextEditingController(text: item?.mobile ?? '');
    final areaCtrl = TextEditingController(text: item?.area ?? '');
    final referenceCtrl = TextEditingController(text: item?.reference ?? '');
    final remarksCtrl = TextEditingController(text: item?.remarks ?? '');
    final eventDateCtrl = TextEditingController(text: item?.eventDate ?? '');
    final eventTimeCtrl = TextEditingController(text: item?.eventTime ?? '');
    final eventTitleCtrl = TextEditingController(text: item?.eventTitle ?? '');
    final initialInvType = (item?.invitationType ?? '').trim();
    final isKnownInvType = VisitorModel.invitationTypes.contains(initialInvType);
    String selectedInvitationType =
        initialInvType.isEmpty ? 'Marriage' : (isKnownInvType ? initialInvType : 'Other');
    final customInvitationTypeCtrl = TextEditingController(
      text: (initialInvType.isNotEmpty && !isKnownInvType) ? initialInvType : '',
    );
    String selectedPurpose = item?.purpose ?? 'Complaint';
    bool saving = false;

    final initialPurpose = selectedPurpose;
    final initialInvTypeSelect = selectedInvitationType;
    final draft = FormDraftBinding(
      draftKey: item == null ? 'visitor_form' : 'visitor_edit_${item.id}',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'name': nameCtrl,
        'mobile': mobileCtrl,
        'area': areaCtrl,
        'reference': referenceCtrl,
        'remarks': remarksCtrl,
        'eventDate': eventDateCtrl,
        'eventTime': eventTimeCtrl,
        'eventTitle': eventTitleCtrl,
        'customInvType': customInvitationTypeCtrl,
      },
      extraValues: () => {
        'purpose': selectedPurpose,
        'invitationType': selectedInvitationType,
      },
      restoreExtra: (extra) {
        if (extra['purpose'] is String && extra['purpose'].toString().isNotEmpty) {
          selectedPurpose = extra['purpose'].toString();
        }
        if (extra['invitationType'] is String &&
            extra['invitationType'].toString().isNotEmpty) {
          selectedInvitationType = extra['invitationType'].toString();
        }
      },
      hasExtraChanges: () =>
          selectedPurpose != initialPurpose ||
          selectedInvitationType != initialInvTypeSelect,
      resetExtra: () {
        selectedPurpose = initialPurpose;
        selectedInvitationType = initialInvTypeSelect;
      },
    );
    draft.attachAndRestore();
    var modalAlive = true;

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => ValueListenableBuilder<String>(
        valueListenable: appLanguageValueNotifier,
        builder: (ctx, activeLang, _) => StatefulBuilder(
          builder: (ctx, setModalState) {
            draft.onChanged = () {
              if (modalAlive && ctx.mounted) setModalState(() {});
            };
            final isInvitation = selectedPurpose.toLowerCase() == 'invitation' ||
                selectedPurpose.toLowerCase() == 'greeting';
            final purposeItems = {
              'Complaint',
              'Meeting',
              'Invitation',
              'Greeting',
              'Donation',
              'Help',
              'Other',
              ...ref.watch(wardSetupProvider).visitPurposes,
              selectedPurpose,
            };
            return DesktopModalDialog(
              title: item == null
                  ? AppTranslations.pick(
                      activeLang,
                      en: 'Log Visitor',
                      mr: 'नवीन अभ्यागत नोंद',
                      hi: 'नया आगंतुक दर्ज करें',
                    )
                  : AppTranslations.pick(
                      activeLang,
                      en: 'Edit Visitor Details',
                      mr: 'अभ्यागत तपशील संपादित करा',
                      hi: 'आगंतुक विवरण संपादित करें',
                    ),
              subtitle: item == null
                  ? AppTranslations.pick(
                      activeLang,
                      en: 'Register a new visitor at the office',
                      mr: 'कार्यालयात आलेल्या नवीन अभ्यागताची नोंद करा',
                      hi: 'कार्यालय में नए आगंतुक का पंजीकरण करें',
                    )
                  : AppTranslations.pick(
                      activeLang,
                      en: 'Update visitor visit information and notes',
                      mr: 'अभ्यागताची भेट माहिती व नोंदी अद्यतनित करा',
                      hi: 'आगंतुक भेंट जानकारी और नोट्स अपडेट करें',
                    ),
              icon: Icons.people_alt_rounded,
              width: 600,
              onClose: () => Navigator.pop(ctx),
              actions: [
                DesktopModalDialog.cancelButton(ctx),
                const SizedBox(width: 12),
                DesktopModalDialog.primaryButton(
                  text: item == null
                      ? AppTranslations.pick(
                          activeLang,
                          en: 'Log Visitor',
                          mr: 'अभ्यागत नोंदवा',
                          hi: 'आगंतुक दर्ज करें',
                        )
                      : AppTranslations.pick(
                          activeLang,
                          en: 'Save Changes',
                          mr: 'बदल जतन करा',
                          hi: 'बदलाव सहेजें',
                        ),
                  icon: Icons.check_rounded,
                  isLoading: saving,
                  onPressed: () async {
                    final ok = await validateAndShowRequiredPopup(
                      ctx,
                      lang: activeLang,
                      fields: [
                        RequiredFieldCheck(
                          AppTranslations.pick(activeLang, en: 'Full Name', mr: 'पूर्ण नाव', hi: 'पूरा नाम'),
                          nameCtrl.text.trim().isEmpty,
                        ),
                      ],
                    );
                    if (!ok) return;
                    setModalState(() => saving = true);
                    final repo = ref.read(visitorsRepoProvider);

                    final resolvedInvType = isInvitation
                        ? (selectedInvitationType == 'Other' &&
                                customInvitationTypeCtrl.text.trim().isNotEmpty
                            ? customInvitationTypeCtrl.text.trim()
                            : selectedInvitationType)
                        : null;
                    final resolvedTitle = isInvitation ? eventTitleCtrl.text.trim() : '';
                    final resolvedVenue = isInvitation ? areaCtrl.text.trim() : '';

                    VisitorModel? loggedInvitationVisitor;

                    if (item != null) {
                      await repo.updateVisitor(item.id, {
                        'name': nameCtrl.text.trim(),
                        'mobile': mobileCtrl.text.trim(),
                        'area': areaCtrl.text.trim(),
                        'purpose': selectedPurpose,
                        'reference': referenceCtrl.text.trim(),
                        'remarks': remarksCtrl.text.trim(),
                        'metadata': {
                          if (resolvedInvType != null && resolvedInvType.isNotEmpty)
                            'invitation_type': resolvedInvType,
                          if (resolvedTitle.isNotEmpty) 'event_title': resolvedTitle,
                          if (resolvedVenue.isNotEmpty) 'event_venue': resolvedVenue,
                          if (eventDateCtrl.text.trim().isNotEmpty)
                            'event_date': eventDateCtrl.text.trim(),
                          if (eventTimeCtrl.text.trim().isNotEmpty)
                            'event_time': eventTimeCtrl.text.trim(),
                          if (item.amount != null && item.amount!.isNotEmpty) 'amount': item.amount,
                        },
                      });
                    } else {
                      final newVisitor = VisitorModel(
                        id: '',
                        name: nameCtrl.text.trim(),
                        mobile: mobileCtrl.text.trim(),
                        purpose: selectedPurpose,
                        area: areaCtrl.text.trim(),
                        reference: referenceCtrl.text.trim(),
                        remarks: remarksCtrl.text.trim(),
                        invitationType: resolvedInvType,
                        eventTitle: resolvedTitle,
                        eventVenue: resolvedVenue,
                        eventDate: eventDateCtrl.text.trim(),
                        eventTime: eventTimeCtrl.text.trim(),
                        visitDate: DateTime.now(),
                      );
                      final saved = await repo.addVisitor(newVisitor);
                      final effective = saved ?? newVisitor;
                      if (effective.isInvitation) {
                        loggedInvitationVisitor = effective;
                      }
                    }

                    await draft.markSubmitted();
                    if (ctx.mounted) Navigator.pop(ctx);
                    await _loadVisitors();

                    if (loggedInvitationVisitor != null && mounted) {
                      await VisitorThanksgivingLetterHelper.showThanksgivingLetterModal(
                        context,
                        loggedInvitationVisitor,
                        initialLang: activeLang,
                        tenant: ref.read(tenantProvider).tenant,
                        activeTier: ref.read(activeTierProvider),
                        isAmdar: ref.read(isAmdarProvider),
                      );
                    }
                  },
                ),
              ],
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DraftStatusBanner(
                      visible: draft.hasDraft,
                      lang: activeLang,
                      onClear: () => draft.clearDraft(),
                    ),
                    // 1. Full Name
                    Text(
                      AppTranslations.pick(
                        activeLang,
                        en: 'Full Name *',
                        mr: 'पूर्ण नाव *',
                        hi: 'पूरा नाम *',
                      ),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        hintText: AppTranslations.pick(
                          activeLang,
                          en: 'Citizen full name',
                          mr: 'नागरिकाचे पूर्ण नाव प्रविष्ट करा',
                          hi: 'नागरिक का पूरा नाम दर्ज करें',
                        ),
                        hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                        focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10)), borderSide: BorderSide(color: Color(0xFF0284C7), width: 1.5)),
                        fillColor: const Color(0xFFF8FAFC),
                        filled: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // 2. Mobile & Purpose in a Row
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Mobile
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppTranslations.pick(
                                  activeLang,
                                  en: 'Mobile Number',
                                  mr: 'मोबाईल क्रमांक',
                                  hi: 'मोबाइल नंबर',
                                ),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: mobileCtrl,
                                keyboardType: TextInputType.phone,
                                decoration: InputDecoration(
                                  prefixText: '+91 ',
                                  hintText: AppTranslations.pick(
                                    activeLang,
                                    en: '10 digits mobile',
                                    mr: '१० अंकी मोबाईल क्रमांक',
                                    hi: '१० अंकों का मोबाइल नंबर',
                                  ),
                                  hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                                  focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10)), borderSide: BorderSide(color: Color(0xFF0284C7), width: 1.5)),
                                  fillColor: const Color(0xFFF8FAFC),
                                  filled: true,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        // Purpose Dropdown
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppTranslations.pick(
                                  activeLang,
                                  en: 'Purpose',
                                  mr: 'भेटीचे कारण',
                                  hi: 'भेंट का उद्देश्य',
                                ),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              AppDropdown<String>(
                                value: selectedPurpose,
                                height: 44,
                                backgroundColor: const Color(0xFFF8FAFC),
                                borderColor: const Color(0xFFE2E8F0),
                                items: purposeItems
                                    .map(
                                      (p) => DropdownMenuItem(
                                        value: p,
                                        child: AppTranslatedText(
                                          VisitorThanksgivingLetterHelper.localizePurpose(p, activeLang),
                                          targetLanguage: activeLang,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (val) {
                                  if (val != null) {
                                    setModalState(() => selectedPurpose = val);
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

                    // 3. Area & Reference in a Row
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Area
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isInvitation
                                    ? AppTranslations.pick(
                                        activeLang,
                                        en: 'Event Venue / Address',
                                        mr: 'कार्यक्रमाचे ठिकाण / पत्ता',
                                        hi: 'कार्यक्रम स्थल / पता',
                                      )
                                    : AppTranslations.pick(
                                        activeLang,
                                        en: 'Area / Address',
                                        mr: 'भाग / पत्ता',
                                        hi: 'क्षेत्र / पता',
                                      ),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: areaCtrl,
                                decoration: InputDecoration(
                                  hintText: isInvitation
                                      ? AppTranslations.pick(
                                          activeLang,
                                          en: 'e.g. Shivaji Chowk Hall',
                                          mr: 'उदा. शिवाजी चौक सभागृह',
                                          hi: 'उदा. शिवाजी चौक हॉल',
                                        )
                                      : AppTranslations.pick(
                                          activeLang,
                                          en: 'Area or venue',
                                          mr: 'परिसर किंवा कार्यक्रमाचे ठिकाण',
                                          hi: 'क्षेत्र या कार्यक्रम स्थल',
                                        ),
                                  hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                                  focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10)), borderSide: BorderSide(color: Color(0xFF0284C7), width: 1.5)),
                                  fillColor: const Color(0xFFF8FAFC),
                                  filled: true,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        // Reference
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppTranslations.pick(
                                  activeLang,
                                  en: 'Reference (Optional)',
                                  mr: 'संदर्भ (ऐच्छिक)',
                                  hi: 'संदर्भ (वैकल्पिक)',
                                ),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: referenceCtrl,
                                decoration: InputDecoration(
                                  hintText: AppTranslations.pick(
                                    activeLang,
                                    en: 'Referred by',
                                    mr: 'संदर्भ / कोणाचा संदर्भ',
                                    hi: 'संदर्भ / किसके द्वारा',
                                  ),
                                  hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                                  focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10)), borderSide: BorderSide(color: Color(0xFF0284C7), width: 1.5)),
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

                    if (isInvitation)
                      InvitationFieldsSection(
                        lang: activeLang,
                        selectedInvitationType: selectedInvitationType,
                        onInvitationTypeChanged: (val) {
                          setModalState(() => selectedInvitationType = val);
                          draft.notifyChanged();
                        },
                        customTypeController: customInvitationTypeCtrl,
                        eventTitleController: eventTitleCtrl,
                        eventDateController: eventDateCtrl,
                        eventTimeController: eventTimeCtrl,
                      ),

                    if (isInvitation) const SizedBox(height: 16),

                    // 4. Remarks
                    Text(
                      AppTranslations.pick(
                        activeLang,
                        en: 'Notes / Remarks',
                        mr: 'नोंदी / शेरा',
                        hi: 'नोट्स / टिप्पणी',
                      ),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: remarksCtrl,
                      maxLines: 3,
                      decoration: InputDecoration(
                        hintText: AppTranslations.pick(
                          activeLang,
                          en: 'Enter visit details or notes...',
                          mr: 'भेटीचा तपशील किंवा नोंदी लिहा...',
                          hi: 'भेंट का विवरण या नोट्स लिखें...',
                        ),
                        hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                        focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10)), borderSide: BorderSide(color: Color(0xFF0284C7), width: 1.5)),
                        fillColor: const Color(0xFFF8FAFC),
                        filled: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                  ],
                ),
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

  void _startEdit(VisitorModel visitor) {
    _showVisitorModal(item: visitor);
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final items = _filteredVisitors;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(DesktopResponsive.of(context).contentPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Sticky Header
            _buildHeader(lang),

            const SizedBox(height: 24),

            // 2. Full-Width Visitors Log Container
            _buildLogContainer(items, lang),
          ],
        ),
      ),
    );
  }

  // --- Header ---
  Widget _buildHeader(String lang) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.people_alt_rounded, size: 26, color: Color(0xFF0369A1)),
                const SizedBox(width: 10),
                Text(
                  AppTranslations.t('office.visitor_log', lang: lang),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              AppTranslations.t('office.visitor_subtitle', lang: lang),
              style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
            ),
          ],
        ),

        // Actions: Download Report + Log Visitor
        Row(
          children: [
            // Download Report
            OutlinedButton.icon(
              onPressed: () {
                VisitorReportGenerator.generateAndPrintListReport(
                  context: context,
                  visitors: _filteredVisitors,
                  lang: lang,
                );
              },
              icon: const Icon(Icons.download_rounded, size: 16, color: Color(0xFF0284C7)),
              label: Text(
                AppTranslations.getDownloadReport(lang),
                style: const TextStyle(
                  color: Color(0xFF0284C7),
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: const Color(0xFFF0F9FF),
                side: const BorderSide(color: Color(0xFFBAE6FD)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(width: 8),

            // Log Visitor Button
            ElevatedButton(
              onPressed: () => _showVisitorModal(),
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
                    lang == 'mr' ? 'नवीन भेट नोंद' : (lang == 'hi' ? 'नई आगंतुक प्रविष्टि' : 'Log Visitor'),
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

  // --- Full-Width Log Container ---
  Widget _buildLogContainer(List<VisitorModel> items, String lang) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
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
          // Header Bar of Log: Title + Found count + View Mode Toggles
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(
                    lang == 'mr' ? 'कार्यालय भेट आढावा' : (lang == 'hi' ? 'कार्यालय आगंतुक अवलोकन' : 'Visitors Overview'),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F9FF),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFBAE6FD)),
                    ),
                    child: Text(
                      AppTranslations.formatFound(items.length, lang),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF0369A1)),
                    ),
                  ),
                ],
              ),
              // View mode toggles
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
                      label: lang == 'mr' ? 'ग्रिड' : (lang == 'hi' ? 'ग्रिड' : 'Grid'),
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

          const SizedBox(height: 16),

          // Filters: Search, Area dropdown, Date dropdown
          Row(
            children: [
              Expanded(
                flex: 6,
                child: TextField(
                  onChanged: (v) => setState(() {
                    _searchQuery = v;
                    _displayedLimit = 20;
                  }),
                  decoration: InputDecoration(
                    hintText: lang == 'mr'
                        ? 'नाव, मोबाईल, टिप्पणी द्वारे अभ्यागत शोधा...'
                        : (lang == 'hi' ? 'नाम, मोबाइल, टिप्पणी द्वारा आगंतुक खोजें...' : 'Search visitors by name, mobile, notes...'),
                    prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF94A3B8)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: AppDropdown<String>(
                  value: _selectedArea,
                  height: 42,
                  prefixIcon: const Icon(Icons.location_on_outlined, size: 18, color: Color(0xFF94A3B8)),
                  backgroundColor: const Color(0xFFF8FAFC),
                  borderColor: const Color(0xFFE2E8F0),
                  items: {
                    ..._uniqueAreas,
                    ...ref.watch(wardSetupProvider).wardNumbers,
                    ...ref.watch(wardSetupProvider).wardAreas,
                  }.map((a) {
                    return DropdownMenuItem(
                      value: a,
                      child: Text(
                        a == 'All'
                            ? (lang == 'mr' ? 'सर्व भाग' : (lang == 'hi' ? 'सभी क्षेत्र' : 'All Areas'))
                            : AppTranslations.getAreaName(a, lang),
                        overflow: TextOverflow.ellipsis,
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
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: AppDropdown<String>(
                  value: _selectedDate,
                  height: 42,
                  prefixIcon: const Icon(Icons.calendar_today_outlined, size: 18, color: Color(0xFF94A3B8)),
                  backgroundColor: const Color(0xFFF8FAFC),
                  borderColor: const Color(0xFFE2E8F0),
                  items: _uniqueDates.map((d) {
                    String label;
                    if (d == 'All') {
                      label = AppTranslations.pick(lang, en: 'All Dates', mr: 'सर्व तारखा', hi: 'सभी तिथियां');
                    } else {
                      final parsed = DateTime.tryParse(d);
                      label = parsed != null
                          ? AppTranslations.formatDate(parsed, lang, pattern: 'dd MMM yyyy')
                          : AppTranslations.formatDigits(d, lang);
                    }
                    return DropdownMenuItem(
                      value: d,
                      child: Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedDate = val;
                        _displayedLimit = 20;
                      });
                    }
                  },
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Purpose Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: {
                'All',
                'Complaint',
                'Meeting',
                'Invitation',
                'Donation',
                'Help',
                ...ref.watch(wardSetupProvider).visitPurposes,
                'Other',
              }.map((purpose) {
                final isSel = _purposeFilter == purpose;
                String label = purpose;
                if (purpose == 'All') label = AppTranslations.t('common.all', lang: lang);
                else if (purpose == 'Complaint') label = lang == 'mr' ? 'तक्रार' : (lang == 'hi' ? 'शिकायत' : 'Complaint');
                else if (purpose == 'Meeting') label = lang == 'mr' ? 'भेट / चर्चा' : (lang == 'hi' ? 'बैठक / चर्चा' : 'Meeting');
                else if (purpose == 'Invitation' || purpose == 'Greeting') label = lang == 'mr' ? 'निमंत्रण / सत्कार' : (lang == 'hi' ? 'निमंत्रण / स्वागत' : 'Invitation');
                else if (purpose == 'Donation') label = lang == 'mr' ? 'देणगी / निधी' : (lang == 'hi' ? 'दान / निधि' : 'Donation');
                else if (purpose == 'Help') label = lang == 'mr' ? 'मदत' : (lang == 'hi' ? 'सहायता' : 'Help');
                else if (purpose == 'Other') label = lang == 'mr' ? 'इतर' : (lang == 'hi' ? 'अन्य' : 'Other');
                else label = VisitorThanksgivingLetterHelper.localizePurpose(purpose, lang);

                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    selected: isSel,
                    showCheckmark: false,
                    label: Text(label),
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                      color: isSel ? const Color(0xFF0284C7) : const Color(0xFF64748B),
                    ),
                    backgroundColor: Colors.white,
                    selectedColor: const Color(0xFFF0F9FF),
                    side: BorderSide(
                      color: isSel ? const Color(0xFF0284C7) : const Color(0xFFE2E8F0),
                    ),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    onSelected: (_) {
                      setState(() {
                        _purposeFilter = purpose;
                        _displayedLimit = 20;
                      });
                    },
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 20),

          // Content
          if (_loading)
            const Center(child: Padding(padding: EdgeInsets.symmetric(vertical: 40), child: CircularProgressIndicator(strokeWidth: 2)))
          else if (items.isEmpty)
            _buildEmptyState(lang)
          else if (_viewMode == 'grid')
            _buildVisitorGrid(_visibleVisitors, lang)
          else
            _buildVisitorTable(_visibleVisitors, lang),

          if (!_loading && items.isNotEmpty)
            AppLoadMoreFooter(
              currentCount: _visibleVisitors.length,
              totalCount: items.length,
              pageSize: 20,
              onLoadMore: () {
                setState(() => _displayedLimit += 20);
              },
              label: lang == 'mr' ? 'अभ्यागत' : (lang == 'hi' ? 'आगंतुक' : 'visitors'),
              isMarathi: lang == 'mr',
            ),
        ],
      ),
    );
  }

  // --- Grid View (adaptive across screen widths) ---
  Widget _buildVisitorGrid(List<VisitorModel> items, String lang) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = DesktopResponsive.adaptiveGridColumns(
          constraints.maxWidth,
          targetCardWidth: 280,
          spacing: 14,
          minColumns: 2,
          maxColumns: 7,
        );
        final cardHeight = DesktopResponsive.adaptiveCardExtent(
          constraints.maxWidth,
          columns: crossAxisCount,
          spacing: 14,
          targetAspectRatio: 1.38,
          minHeight: 210,
          maxHeight: 255,
        );

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            mainAxisExtent: cardHeight,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final visitor = items[index];
            return _buildVisitorCard(visitor, lang);
          },
        );
      },
    );
  }

  Widget _buildLocalizedAreaText(
    String raw,
    String lang, {
    TextStyle? style,
    TextOverflow? overflow,
  }) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == '-') {
      return Text(raw, style: style, overflow: overflow);
    }
    final mapped = AppTranslations.getAreaName(trimmed, lang);
    final changed = mapped.trim().toLowerCase() != trimmed.toLowerCase() &&
        mapped != AppTranslations.formatDigits(trimmed, lang);
    if (changed || (lang == 'en' && !DynamicTranslationService.containsDevanagari(trimmed))) {
      return Text(mapped, style: style, overflow: overflow);
    }
    return AppTranslatedText(
      trimmed,
      targetLanguage: lang,
      style: style,
      overflow: overflow,
    );
  }

  Future<void> _confirmDeleteVisitor(VisitorModel visitor) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => ValueListenableBuilder<String>(
        valueListenable: appLanguageValueNotifier,
        builder: (ctx, dlgLang, _) => AlertDialog(
          title: Text(AppTranslations.pick(dlgLang, en: 'Delete Visitor', mr: 'अभ्यागत हटवा', hi: 'आगंतुक हटाएं')),
          content: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                AppTranslations.pick(
                  dlgLang,
                  en: 'Are you sure you want to delete ',
                  mr: 'तुम्ही नक्की यांची नोंद हटवू इच्छिता का: ',
                  hi: 'क्या आप वाकई इनकी प्रविष्टि हटाना चाहते हैं: ',
                ),
              ),
              AppTranslatedText(
                visitor.name,
                isName: true,
                targetLanguage: dlgLang,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const Text('?'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(AppTranslations.pick(dlgLang, en: 'Cancel', mr: 'रद्द करा', hi: 'रद्द करें')),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                AppTranslations.pick(dlgLang, en: 'Delete', mr: 'हटवा', hi: 'हटाएं'),
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
    if (confirm == true) {
      await ref.read(visitorsRepoProvider).deleteVisitor(visitor.id);
      _loadVisitors();
    }
  }

  Widget _buildVisitorCard(VisitorModel visitor, String lang) {
    final dateTimeLabel =
        '${AppTranslations.formatDate(visitor.visitDate, lang, pattern: 'dd MMM yyyy')} • ${AppTranslations.formatTime(visitor.visitDate, lang)}';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: AppTranslatedText(
                  visitor.name,
                  isName: true,
                  targetLanguage: lang,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              _buildPurposeBadge(visitor.purpose, lang),
            ],
          ),
          const SizedBox(height: 6),
          if (visitor.mobile.isNotEmpty) ...[
            Row(
              children: [
                const Icon(Icons.phone_outlined, size: 13, color: Color(0xFF64748B)),
                const SizedBox(width: 4),
                Text(
                  AppTranslations.formatDigits('+91 ${visitor.mobile}', lang),
                  style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                ),
              ],
            ),
            const SizedBox(height: 4),
          ],
          if (visitor.area != null && visitor.area!.isNotEmpty) ...[
            Row(
              children: [
                const Icon(Icons.location_on_outlined, size: 13, color: Color(0xFF64748B)),
                const SizedBox(width: 4),
                Expanded(
                  child: _buildLocalizedAreaText(
                    visitor.area!,
                    lang,
                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
          ],
          if (visitor.remarks != null && visitor.remarks!.isNotEmpty) ...[
            Expanded(
              child: AppTranslatedText(
                visitor.remarks!,
                targetLanguage: lang,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
              ),
            ),
          ] else ...[
            const Spacer(),
          ],
          Container(
            padding: const EdgeInsets.only(top: 8),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Color(0xFFF1F5F9))),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  dateTimeLabel,
                  style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                ),
                Row(
                  children: [
                    if (visitor.isInvitation) ...[
                      IconButton(
                        icon: const Icon(Icons.mark_email_read_outlined, size: 16, color: Color(0xFF0284C7)),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        tooltip: AppTranslations.pick(
                          lang,
                          en: 'Generate Letter / WhatsApp',
                          mr: 'आभार पत्र / WhatsApp',
                          hi: 'धन्यवाद पत्र / WhatsApp',
                        ),
                        onPressed: () => VisitorThanksgivingLetterHelper.showThanksgivingLetterModal(
                          context,
                          visitor,
                          initialLang: lang,
                          tenant: ref.read(tenantProvider).tenant,
                          activeTier: ref.read(activeTierProvider),
                          isAmdar: ref.read(isAmdarProvider),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 16, color: Color(0xFF64748B)),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      tooltip: AppTranslations.pick(lang, en: 'Edit Visitor', mr: 'अभ्यागत संपादित करा', hi: 'आगंतुक संपादित करें'),
                      onPressed: () => _startEdit(visitor),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Color(0xFFEF4444)),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      tooltip: AppTranslations.pick(lang, en: 'Delete Visitor', mr: 'अभ्यागत हटवा', hi: 'आगंतुक हटाएं'),
                      onPressed: () => _confirmDeleteVisitor(visitor),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPurposeBadge(String purpose, [String lang = 'en']) {
    Color bg = const Color(0xFFF1F5F9);
    Color fg = const Color(0xFF475569);
    final pLower = purpose.toLowerCase();
    String label = purpose;
    if (pLower == 'complaint') {
      bg = const Color(0xFFF1F5F9);
        fg = const Color(0xFF334155);
      label = lang == 'mr' ? 'तक्रार' : (lang == 'hi' ? 'शिकायत' : 'Complaint');
    } else if (pLower == 'meeting') {
      bg = const Color(0xFFE0F2FE);
      fg = const Color(0xFF0369A1);
      label = lang == 'mr' ? 'भेट / चर्चा' : (lang == 'hi' ? 'बैठक / चर्चा' : 'Meeting');
    } else if (pLower == 'greeting' || pLower == 'invitation') {
      bg = const Color(0xFFE0F2FE);
      fg = const Color(0xFF0369A1);
      label = pLower == 'invitation'
          ? (lang == 'mr' ? 'निमंत्रण' : (lang == 'hi' ? 'निमंत्रण' : 'Invitation'))
          : (lang == 'mr' ? 'निमंत्रण' : (lang == 'hi' ? 'निमंत्रण' : 'Greeting'));
    } else if (pLower == 'donation' || pLower == 'help') {
      bg = const Color(0xFFE0F2FE);
      fg = const Color(0xFF0284C7);
      label = pLower == 'donation'
          ? (lang == 'mr' ? 'देणगी' : (lang == 'hi' ? 'दान' : 'Donation'))
          : (lang == 'mr' ? 'मदत' : (lang == 'hi' ? 'सहायता' : 'Help'));
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
      child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: fg)),
    );
  }

  Widget _buildVisitorTable(List<VisitorModel> items, String lang) {
    return DesktopFullWidthTable(
      child: DataTable(
        columns: [
          DataColumn(label: Text(AppTranslations.getReportColumn('name', lang), style: const TextStyle(fontWeight: FontWeight.w700))),
          DataColumn(label: Text(AppTranslations.getReportColumn('contact', lang), style: const TextStyle(fontWeight: FontWeight.w700))),
          DataColumn(label: Text(lang == 'mr' ? 'भेटीचे कारण' : (lang == 'hi' ? 'भेंट का उद्देश्य' : 'Purpose'), style: const TextStyle(fontWeight: FontWeight.w700))),
          DataColumn(label: Text(AppTranslations.getReportColumn('area', lang), style: const TextStyle(fontWeight: FontWeight.w700))),
          DataColumn(label: Text(AppTranslations.getReportColumn('date', lang), style: const TextStyle(fontWeight: FontWeight.w700))),
          DataColumn(label: Text(lang == 'mr' ? 'कृती' : (lang == 'hi' ? 'कार्रवाई' : 'Actions'), style: const TextStyle(fontWeight: FontWeight.w700))),
        ],
        rows: items.map((v) {
          final dateTimeLabel =
              '${AppTranslations.formatDate(v.visitDate, lang, pattern: 'dd MMM yyyy')} • ${AppTranslations.formatTime(v.visitDate, lang)}';
          return DataRow(
            cells: [
              DataCell(
                AppTranslatedText(
                  v.name,
                  isName: true,
                  targetLanguage: lang,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              DataCell(Text(AppTranslations.formatDigits('+91 ${v.mobile}', lang))),
              DataCell(_buildPurposeBadge(v.purpose, lang)),
              DataCell(_buildLocalizedAreaText(v.area ?? '-', lang)),
              DataCell(Text(dateTimeLabel)),
              DataCell(
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (v.isInvitation) ...[
                      IconButton(
                        icon: const Icon(Icons.mark_email_read_outlined, size: 16, color: Color(0xFF0284C7)),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        tooltip: AppTranslations.pick(
                          lang,
                          en: 'Generate Letter / WhatsApp',
                          mr: 'आभार पत्र / WhatsApp',
                          hi: 'धन्यवाद पत्र / WhatsApp',
                        ),
                        onPressed: () => VisitorThanksgivingLetterHelper.showThanksgivingLetterModal(
                          context,
                          v,
                          initialLang: lang,
                          tenant: ref.read(tenantProvider).tenant,
                          activeTier: ref.read(activeTierProvider),
                          isAmdar: ref.read(isAmdarProvider),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 16, color: Color(0xFF64748B)),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      tooltip: AppTranslations.pick(lang, en: 'Edit', mr: 'संपादित करा', hi: 'संपादित करें'),
                      onPressed: () => _startEdit(v),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Color(0xFFEF4444)),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      tooltip: AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'हटाएं'),
                      onPressed: () => _confirmDeleteVisitor(v),
                    ),
                  ],
                ),
              ),
            ],
          );
        }).toList(),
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

  Widget _buildEmptyState(String lang) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40),
      alignment: Alignment.center,
      child: Column(
        children: [
          const Icon(Icons.inbox_outlined, size: 40, color: Color(0xFF94A3B8)),
          const SizedBox(height: 10),
          Text(
            AppTranslations.pick(
              lang,
              en: 'No visitors recorded yet',
              mr: 'अद्याप कोणतेही अभ्यागत नोंदवलेले नाहीत',
              hi: 'अभी तक कोई आगंतुक दर्ज नहीं किया गया है',
            ),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
          ),
        ],
      ),
    );
  }
}
