import 'package:flutter/material.dart';
import 'package:nagarsevak_mobile/core/services/form_draft_service.dart';
import 'package:nagarsevak_mobile/presentation/widgets/draft_status_banner.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../data/models/visitor_model.dart';
import '../../../data/models/voter_model.dart';
import '../../../data/repositories/visitors_repository.dart';
import '../../../data/repositories/voters_repository.dart';
import '../../navigation/app_drawer.dart';
import '../../widgets/app_date_picker.dart';
import '../../widgets/app_modal_sheet.dart';
import '../../widgets/app_required_fields_dialog.dart';
import '../../widgets/app_pdf_button.dart';
import '../../widgets/app_load_more_footer.dart';
import '../../widgets/app_shimmer_card.dart';
import 'visitor_detail_screen.dart';
import 'visitor_report_generator.dart';
import 'visitor_thanksgiving_letter.dart';
import '../../widgets/app_dropdown.dart';
import '../../../core/localization/app_translations.dart';
import '../../../core/services/realtime_sync_service.dart';
import '../../../core/services/translation_service.dart';
import '../../../core/services/ward_setup_service.dart';
import '../../providers/language_provider.dart';
import '../../providers/tenant_provider.dart';

class VisitorsScreen extends ConsumerStatefulWidget {
  const VisitorsScreen({super.key});

  @override
  ConsumerState<VisitorsScreen> createState() => _VisitorsScreenState();
}

class _VisitorsScreenState extends ConsumerState<VisitorsScreen>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['visitors'];

  @override
  void onRealtimeSync() => _fetchVisitors(showLoading: false);
  // Primary Tabs matching Complaints & Requests pattern:
  // 'today', 'all', 'complaints_help'
  String _activeTab = 'today';

  String _selectedPurpose = 'All';
  String _areaQuery = '';
  String _dateQuery = '';

  final TextEditingController _searchCtrl = TextEditingController();
  bool _isLoading = true;

  int _displayedLimit = 20;

  List<VisitorModel> _allVisitors = [];

  @override
  void initState() {
    super.initState();
    _fetchVisitors();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchVisitors({bool showLoading = true}) async {
    if (showLoading) setState(() => _isLoading = true);
    try {
      final repo = ref.read(visitorsRepoProvider);
      final list = await repo.getVisitors();
      setState(() {
        _allVisitors = list;
        _isLoading = false;
      });
    } catch (_) {
      setState(() => _isLoading = false);
    }
  }

  List<String> get _uniqueAreas {
    final set = <String>{};
    for (final v in _allVisitors) {
      if (v.area != null && v.area!.trim().isNotEmpty) {
        set.add(v.area!.trim());
      }
    }
    final list = set.toList();
    list.sort();
    return list;
  }

  List<String> get _uniqueDates {
    final seen = <String, DateTime>{};
    for (final v in _allVisitors) {
      final d = v.visitDate;
      final key = DateFormat('MMM d, yyyy').format(d);
      seen.putIfAbsent(key, () => DateTime(d.year, d.month, d.day));
    }
    final list = seen.keys.toList();
    list.sort((a, b) {
      final da = seen[a] ?? DateTime(1970);
      final db = seen[b] ?? DateTime(1970);
      return db.compareTo(da);
    });
    return list;
  }

  bool get _hasActiveFilters =>
      _searchCtrl.text.trim().isNotEmpty ||
      _areaQuery.trim().isNotEmpty ||
      _dateQuery.trim().isNotEmpty ||
      _selectedPurpose != 'All';

  void _clearAllFilters() {
    _searchCtrl.clear();
    setState(() {
      _areaQuery = '';
      _dateQuery = '';
      _selectedPurpose = 'All';
      _displayedLimit = 20;
    });
  }

  String _formatDateSearchDisplay(String rawDate, String lang) {
    final parsed = DateFormat('MMM d, yyyy').tryParse(rawDate);
    if (parsed != null) {
      return AppTranslations.formatDate(parsed, lang, pattern: 'MMM d, yyyy');
    }
    return AppTranslations.formatDigits(rawDate, lang);
  }

  List<VisitorModel> get _filteredVisitors {
    final lang = ref.read(appLanguageProvider);
    final query = AppTranslations.normalizeAsciiDigits(_searchCtrl.text.trim()).toLowerCase();

    return _allVisitors.where((v) {
      // Primary Tab
      if (_activeTab == 'today') {
        if (!v.isToday) return false;
      } else if (_activeTab == 'complaints_help') {
        final p = v.purpose.toLowerCase();
        if (p != 'complaint' && p != 'help' && p != 'donation') return false;
      }

      // Search Query (name, mobile, area, reference, notes)
      if (query.isNotEmpty) {
        final nameLocalized = DynamicTranslationService.getCachedTranslation(
          v.name,
          lang,
          isName: true,
        );
        final nameMatch = AppTranslations.normalizeAsciiDigits(v.name).toLowerCase().contains(query) ||
            (nameLocalized != null &&
                AppTranslations.normalizeAsciiDigits(nameLocalized).toLowerCase().contains(query));
        final mobileMatch = AppTranslations.normalizeAsciiDigits(v.mobile).contains(query);
        final areaMatch = v.area != null &&
            AppTranslations.normalizeAsciiDigits(v.area!).toLowerCase().contains(query);
        final refMatch = v.reference != null &&
            AppTranslations.normalizeAsciiDigits(v.reference!).toLowerCase().contains(query);
        final remarksMatch = v.remarks != null &&
            AppTranslations.normalizeAsciiDigits(v.remarks!).toLowerCase().contains(query);
        if (!nameMatch && !mobileMatch && !areaMatch && !refMatch && !remarksMatch) return false;
      }

      // Purpose Filter
      if (_selectedPurpose != 'All') {
        final pLower = v.purpose.toLowerCase();
        if (_selectedPurpose == 'Greeting' || _selectedPurpose == 'Invitation') {
          if (pLower != 'greeting' && pLower != 'invitation') return false;
        } else if (pLower != _selectedPurpose.toLowerCase()) {
          return false;
        }
      }

      // Area Filter (matching Web VisitorLog.tsx areaSearch)
      if (_areaQuery.trim().isNotEmpty) {
        final aq = AppTranslations.normalizeAsciiDigits(_areaQuery.trim()).toLowerCase();
        final rawArea = v.area != null
            ? AppTranslations.normalizeAsciiDigits(v.area!).toLowerCase()
            : '';
        final locArea = v.area != null
            ? AppTranslations.normalizeAsciiDigits(AppTranslations.getAreaName(v.area!, lang)).toLowerCase()
            : '';
        if (v.area == null || (!rawArea.contains(aq) && !locArea.contains(aq))) {
          return false;
        }
      }

      // Date Filter (matching Web VisitorLog.tsx dateSearch)
      if (_dateQuery.trim().isNotEmpty) {
        final d = v.visitDate;
        final dq = AppTranslations.normalizeAsciiDigits(_dateQuery.trim()).toLowerCase();
        final candidates = [
          DateFormat('MMM d, yyyy').format(d),
          DateFormat('dd MMM yyyy').format(d),
          DateFormat('dd/MM/yyyy').format(d),
          DateFormat('yyyy-MM-dd').format(d),
          AppTranslations.formatDate(d, lang, pattern: 'MMM d, yyyy'),
          AppTranslations.formatDate(d, lang, pattern: 'dd MMM yyyy'),
          AppTranslations.formatDate(d, lang, pattern: 'dd/MM/yyyy'),
        ];
        final matchesDate = candidates.any(
          (c) => AppTranslations.normalizeAsciiDigits(c).toLowerCase().contains(dq),
        );
        if (!matchesDate) return false;
      }

      return true;
    }).toList()
      ..sort((a, b) => b.visitDate.compareTo(a.visitDate));
  }

  List<VisitorModel> get _visibleVisitors =>
      _filteredVisitors.take(_displayedLimit).toList();

  Future<void> _makePhoneCall(String number) async {
    final uri = Uri.parse('tel:$number');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _openWhatsApp(String number) async {
    final clean = number.replaceAll(RegExp(r'\D'), '');
    final fullNumber = clean.length == 10 ? '91$clean' : clean;
    final uri = Uri.parse('https://wa.me/$fullNumber');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  String _localizedPurpose(String purpose, String lang) {
    return VisitorThanksgivingLetterHelper.localizePurpose(purpose, lang);
  }

  void _openAddVisitorModal() {
    final lang = ref.read(appLanguageProvider);
    final nameCtrl = TextEditingController();
    final mobileCtrl = TextEditingController();
    final areaCtrl = TextEditingController();
    final refCtrl = TextEditingController();
    final remarksCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final eventDateCtrl = TextEditingController();
    final eventTimeCtrl = TextEditingController();
    final eventTitleCtrl = TextEditingController();
    final customInvitationTypeCtrl = TextEditingController();

    String selectedPurpose = 'Meeting';
    String selectedInvitationType = 'Marriage';

    final initialPurpose = selectedPurpose;
    final initialInvType = selectedInvitationType;
    final draft = FormDraftBinding(
      draftKey: 'visitor_form',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'name': nameCtrl,
        'mobile': mobileCtrl,
        'area': areaCtrl,
        'reference': refCtrl,
        'remarks': remarksCtrl,
        'amount': amountCtrl,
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
          selectedInvitationType != initialInvType,
      resetExtra: () {
        selectedPurpose = initialPurpose;
        selectedInvitationType = initialInvType;
      },
    );
    draft.attachAndRestore();
    var modalAlive = true;

    InputDecoration inputDec({String? hint, String? prefixText, Widget? prefixIcon}) {
      return InputDecoration(
        hintText: hint,
        prefixText: prefixText,
        prefixIcon: prefixIcon,
        hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
        prefixStyle: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.bold),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        filled: true,
        fillColor: Colors.white,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.0),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFF0284C7), width: 1.5),
        ),
      );
    }

    Widget fieldLabel(String text, {bool isRequired = false}) {
      return AppFieldLabel(label: text, isRequired: isRequired);
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          draft.onChanged = () {
            if (modalAlive && ctx.mounted) setModalState(() {});
          };
          final isGreeting = selectedPurpose == 'Greeting' || selectedPurpose == 'Invitation';
          final isDonation = selectedPurpose == 'Donation' || selectedPurpose == 'Help';

          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.90,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 20,
                  offset: Offset(0, -4),
                ),
              ],
            ),
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 1. FIXED HEADER
                AppModalHeader(
                  icon: Icons.people_alt_outlined,
                  title: AppTranslations.pick(
                    lang,
                    en: 'Log New Visitor',
                    mr: 'नवीन अभ्यागत नोंद',
                    hi: 'नया आगंतुक दर्ज करें',
                  ),
                  subtitle: AppTranslations.pick(
                    lang,
                    en: 'Check in office visitors, invitations and citizen grievances',
                    mr: 'कार्यालयामध्ये आलेल्या नागरिकांची भेट व चर्चा नोंदवा',
                    hi: 'कार्यालय में आने वाले नागरिकों की भेंट व चर्चा दर्ज करें',
                  ),
                  onClose: () => Navigator.pop(ctx),
                ),

                // Form
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DraftStatusBanner(
                          visible: draft.hasDraft,
                          lang: lang,
                          onClear: () => draft.clearDraft(),
                        ),
                        // Name & Voter Lookup
                        fieldLabel(
                          AppTranslations.pick(
                            lang,
                            en: 'Visitor Full Name',
                            mr: 'अभ्यागताचे पूर्ण नाव',
                            hi: 'आगंतुक का पूरा नाम',
                          ),
                          isRequired: true,
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: nameCtrl,
                                decoration: inputDec(
                                  hint: AppTranslations.pick(
                                    lang,
                                    en: 'Enter citizen / visitor name',
                                    mr: 'नागरिकाचे नाव प्रविष्ट करा',
                                    hi: 'नागरिक / आगंतुक का नाम दर्ज करें',
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            InkWell(
                              onTap: () {
                                _openVoterLookup((voter) {
                                  nameCtrl.text = voter.displayName;
                                  if (voter.mobile != null && voter.mobile!.isNotEmpty) {
                                    mobileCtrl.text = voter.mobile!;
                                  }
                                  if (voter.address.isNotEmpty) {
                                    areaCtrl.text = voter.address;
                                  }
                                  setModalState(() {});
                                  draft.notifyChanged();
                                });
                              },
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF0F9FF),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: const Color(0xFFBAE6FD)),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.how_to_reg_outlined, size: 18, color: Color(0xFF0284C7)),
                                    const SizedBox(width: 4),
                                    Text(
                                      AppTranslations.pick(lang, en: 'Voters', mr: 'मतदार', hi: 'मतदाता'),
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 14),

                        // Side-by-side: Contact Mobile & Purpose Dropdown
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 5,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                    fieldLabel(
                                      AppTranslations.formatDigits(
                                        AppTranslations.pick(lang, en: 'Mobile (+91)', mr: 'मोबाईल (+91)', hi: 'मोबाइल (+91)'),
                                        lang,
                                      ),
                                    ),
                                    TextField(
                                      controller: mobileCtrl,
                                      keyboardType: TextInputType.phone,
                                      decoration: inputDec(
                                        prefixText: '${AppTranslations.formatDigits('+91', lang)} ',
                                        hint: AppTranslations.formatDigits('9876543210', lang),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 6,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppDropdownFormField<String>(
                                    label: AppTranslations.pick(
                                      lang,
                                      en: 'Visit Purpose',
                                      mr: 'भेटीचे कारण / स्वरूप',
                                      hi: 'भेंट का उद्देश्य',
                                    ),
                                    isRequired: true,
                                    value: selectedPurpose,
                                    items: [
                                      for (final code in {
                                        'Complaint',
                                        'Meeting',
                                        'Invitation',
                                        'Greeting',
                                        'Help',
                                        'Donation',
                                        ...ref.watch(wardSetupProvider).visitPurposes,
                                        'Other',
                                        selectedPurpose,
                                      }.where((e) => e.trim().isNotEmpty))
                                        DropdownMenuItem(value: code, child: Text(_localizedPurpose(code, lang))),
                                    ],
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

                        const SizedBox(height: 14),

                        // Side-by-side: Area / Locality (or Venue) & Reference / Leader
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  fieldLabel(
                                    isGreeting
                                        ? AppTranslations.pick(
                                            lang,
                                            en: 'Event Venue / Address',
                                            mr: 'कार्यक्रमाचे ठिकाण / पत्ता',
                                            hi: 'कार्यक्रम स्थल / पता',
                                          )
                                        : AppTranslations.pick(
                                            lang,
                                            en: 'Area / Locality',
                                            mr: 'क्षेत्र / परिसर',
                                            hi: 'क्षेत्र / इलाका',
                                          ),
                                  ),
                                  TextField(
                                    controller: areaCtrl,
                                    decoration: inputDec(
                                      hint: isGreeting
                                          ? AppTranslations.pick(
                                              lang,
                                              en: 'e.g. Shivaji Chowk Hall',
                                              mr: 'उदा. शिवाजी चौक सभागृह',
                                              hi: 'उदा. शिवाजी चौक हॉल',
                                            )
                                          : AppTranslations.formatDigits(
                                              AppTranslations.pick(
                                                lang,
                                                en: 'e.g. Lane 4, Ward 12',
                                                mr: 'उदा. गल्ली क्र. 4, प्रभाग 12',
                                                hi: 'उदा. गली नं. 4, वार्ड 12',
                                              ),
                                              lang,
                                            ),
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
                                  fieldLabel(
                                    AppTranslations.pick(
                                      lang,
                                      en: 'Reference / Leader',
                                      mr: 'संदर्भ / नेता (ऐच्छिक)',
                                      hi: 'संदर्भ / नेता (वैकल्पिक)',
                                    ),
                                  ),
                                  TextField(
                                    controller: refCtrl,
                                    decoration: inputDec(
                                      hint: AppTranslations.pick(
                                        lang,
                                        en: 'e.g. Sunil Shinde / Self',
                                        mr: 'उदा. सुनील शिंदे / स्वतः',
                                        hi: 'उदा. सुनील शिंदे / स्वयं',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        if (isGreeting)
                          InvitationFieldsSection(
                            lang: lang,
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

                        if (isDonation) ...[
                          const SizedBox(height: 14),
                          fieldLabel(
                            AppTranslations.pick(
                              lang,
                              en: 'Requested Amount (₹)',
                              mr: 'अपेक्षित मदत / देणगी रक्कम (₹)',
                              hi: 'अनुरोधित सहायता / दान राशि (₹)',
                            ),
                          ),
                          TextField(
                            controller: amountCtrl,
                            keyboardType: TextInputType.number,
                            decoration: inputDec(
                              prefixText: '₹ ',
                              hint: AppTranslations.formatDigits('5000', lang),
                            ),
                          ),
                        ],

                        const SizedBox(height: 14),

                        // Discussion Remarks
                        fieldLabel(
                          AppTranslations.pick(
                            lang,
                            en: 'Discussion Notes & Remarks',
                            mr: 'चर्चा नोंदी व शेरा',
                            hi: 'चर्चा नोट्स और टिप्पणी',
                          ),
                        ),
                        TextField(
                          controller: remarksCtrl,
                          maxLines: 3,
                          decoration: inputDec(
                            hint: AppTranslations.pick(
                              lang,
                              en: 'Brief summary of problem, petition, or conversation...',
                              mr: 'समस्या किंवा संभाषणाचा संक्षिप्त गोषवारा...',
                              hi: 'समस्या, आवेदन या बातचीत का संक्षिप्त सारांश...',
                            ),
                          ),
                        ),

                        const SizedBox(height: 24),

                        // Save Button (Existing button - wired directly)
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton(
                            onPressed: () async {
                              final name = nameCtrl.text.trim();
                              final ok = await validateAndShowRequiredPopup(
                                ctx,
                                lang: lang,
                                fields: [
                                  RequiredFieldCheck(
                                    AppTranslations.pick(lang, en: 'Visitor Name', mr: 'अभ्यागताचे नाव', hi: 'आगंतुक का नाम'),
                                    name.isEmpty,
                                  ),
                                ],
                              );
                              if (!ok) return;

                              await draft.markSubmitted();
                              Navigator.pop(ctx);
                              final resolvedInvType = isGreeting
                                  ? (selectedInvitationType == 'Other' &&
                                          customInvitationTypeCtrl.text.trim().isNotEmpty
                                      ? customInvitationTypeCtrl.text.trim()
                                      : selectedInvitationType)
                                  : null;
                              final newVisitor = VisitorModel(
                                id: 'VIS-${DateTime.now().millisecondsSinceEpoch % 10000}',
                                name: name,
                                mobile: mobileCtrl.text.trim(),
                                purpose: selectedPurpose,
                                area: areaCtrl.text.trim(),
                                reference: refCtrl.text.trim(),
                                remarks: remarksCtrl.text.trim(),
                                invitationType: resolvedInvType,
                                eventTitle: isGreeting ? eventTitleCtrl.text.trim() : null,
                                eventVenue: isGreeting ? areaCtrl.text.trim() : null,
                                eventDate: eventDateCtrl.text.trim(),
                                eventTime: eventTimeCtrl.text.trim(),
                                amount: amountCtrl.text.trim(),
                                visitDate: DateTime.now(),
                              );

                              setState(() {
                                _allVisitors.insert(0, newVisitor);
                              });

                              try {
                                final repo = ref.read(visitorsRepoProvider);
                                final saved = await repo.addVisitor(newVisitor);
                                final effectiveVisitor = saved ?? newVisitor;
                                if (saved != null && mounted) {
                                  setState(() {
                                    final idx = _allVisitors.indexWhere((v) => v.id == newVisitor.id);
                                    if (idx >= 0) _allVisitors[idx] = saved;
                                  });
                                }
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        AppTranslations.pick(
                                          lang,
                                          en: 'Visitor checked in successfully!',
                                          mr: 'अभ्यागत नोंद यशस्वीरित्या जतन केली!',
                                          hi: 'आगंतुक पंजीकरण सफलतापूर्वक सहेजा गया!',
                                        ),
                                      ),
                                      backgroundColor: const Color(0xFF0284C7),
                                    ),
                                  );
                                  if (effectiveVisitor.isInvitation) {
                                    await VisitorThanksgivingLetterHelper.showThanksgivingLetterModal(
                                      context,
                                      effectiveVisitor,
                                      initialLang: lang,
                                      tenant: ref.read(tenantProvider).tenant,
                                      activeTier: ref.read(activeTierProvider),
                                      isAmdar: ref.read(isAmdarProvider),
                                    );
                                  }
                                }
                              } catch (_) {}
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0284C7),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.check_circle_outline_rounded, size: 18),
                                const SizedBox(width: 8),
                                Text(
                                  AppTranslations.pick(
                                    lang,
                                    en: 'Check-In Visitor',
                                    mr: 'अभ्यागत नोंद जतन करा',
                                    hi: 'आगंतुक दर्ज करें',
                                  ),
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ).whenComplete(() {
      modalAlive = false;
      draft.dispose();
    });
  }

  void _openVoterLookup(Function(VoterModel voter) onSelected) {
    final lang = ref.read(appLanguageProvider);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final voterSearchCtrl = TextEditingController();
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.85,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 20,
                    offset: Offset(0, -4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppModalHeader(
                    icon: Icons.how_to_reg_outlined,
                    title: AppTranslations.pick(
                      lang,
                      en: 'Select Voter from Ward Register',
                      mr: 'प्रभाग मतदार यादीतून निवडा',
                      hi: 'वार्ड मतदाता सूची से चुनें',
                    ),
                    subtitle: AppTranslations.pick(
                      lang,
                      en: 'Search by name, mobile or voter ID',
                      mr: 'नाव, मोबाईल किंवा ओळखपत्र क्रमांकाने शोधा',
                      hi: 'नाम, मोबाइल या मतदाता पहचान पत्र से खोजें',
                    ),
                    onClose: () => Navigator.pop(ctx),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                      child: Column(
                        children: [
                          TextField(
                    controller: voterSearchCtrl,
                    decoration: InputDecoration(
                      hintText: AppTranslations.pick(
                        lang,
                        en: 'Type voter name or EPIC ID...',
                        mr: 'मतदाराचे नाव किंवा EPIC क्रमांक शोधा...',
                        hi: 'मतदाता का नाम या EPIC नंबर खोजें...',
                      ),
                      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                      prefixIcon: const Icon(Icons.search, color: Color(0xFF64748B)),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.0),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFF0284C7), width: 1.5),
                      ),
                    ),
                    onChanged: (_) {
                      setSheetState(() {});
                    },
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: FutureBuilder<List<VoterModel>>(
                      future: ref.read(votersRepoProvider).searchVoters(
                            query: voterSearchCtrl.text.trim().isNotEmpty ? voterSearchCtrl.text.trim() : null,
                            pageSize: 40,
                          ),
                      builder: (bCtx, snapshot) {
                        if (snapshot.connectionState == ConnectionState.waiting) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        final voters = snapshot.data ?? [];
                        if (voters.isEmpty) {
                          return Center(
                            child: Text(
                              lang == 'mr'
                                  ? 'मतदार सापडले नाहीत'
                                  : (lang == 'hi' ? 'मतदाता नहीं मिले' : 'No voters found in database'),
                              style: const TextStyle(color: Color(0xFF64748B)),
                            ),
                          );
                        }
                        return ListView.separated(
                          itemCount: voters.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (lCtx, idx) {
                            final v = voters[idx];
                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFFF0F9FF),
                                child: Text(
                                  v.displayName.isNotEmpty ? v.displayName[0] : 'V',
                                  style: const TextStyle(color: Color(0xFF0284C7), fontWeight: FontWeight.bold),
                                ),
                              ),
                              title: AppTranslatedText(
                                v.displayName,
                                isName: true,
                                targetLanguage: lang,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              subtitle: Row(
                                children: [
                                  if (v.epicNo.isNotEmpty)
                                    Text('EPIC: ${v.epicNo} | ', style: const TextStyle(fontSize: 12)),
                                  Expanded(
                                    child: AppTranslatedText(
                                      v.address,
                                      targetLanguage: lang,
                                      style: const TextStyle(fontSize: 12),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFF0284C7)),
                              onTap: () {
                                Navigator.pop(ctx);
                                onSelected(v);
                              },
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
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

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final filtered = _filteredVisitors;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0xFF0284C7),
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: const Color(0xFFF8FAFC),
        drawer: const NagarsevakAppDrawer(
          currentTabIndex: 0,
        ),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0284C7),
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: Builder(
            builder: (ctx) => IconButton(
              icon: const Icon(Icons.menu_rounded, color: Colors.white, size: 24),
              tooltip: AppTranslations.pick(lang, en: 'Open Menu Drawer', mr: 'मेनू उघडा', hi: 'मेनू खोलें'),
              onPressed: () {
                HapticFeedback.lightImpact();
                Scaffold.of(ctx).openDrawer();
              },
            ),
          ),
          titleSpacing: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                lang == 'mr' ? 'कार्यालय अभ्यागत नोंद' : (lang == 'hi' ? 'कार्यालय आगंतुक लॉग' : 'Visitor Log'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: -0.2,
                ),
              ),
              Text(
                lang == 'mr'
                    ? 'दैनिक नागरिक भेट व वेळ नोंदवही'
                    : (lang == 'hi'
                        ? 'दैनिक नागरिक बैठक रजिस्टर और समय लॉग'
                        : 'Daily constituent office meeting register and time log'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w400,
                  color: Color(0xFFE0F2FE),
                ),
              ),
            ],
          ),
          actions: const [],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _openAddVisitorModal,
          backgroundColor: const Color(0xFF0284C7),
          icon: const Icon(Icons.person_add_rounded, color: Colors.white),
          label: Text(
            lang == 'mr' ? 'नवीन अभ्यागत' : (lang == 'hi' ? 'नया आगंतुक' : 'Log Visitor'),
            style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
          ),
        ),
        body: Column(
          children: [
            // 1. Primary Navigation Tabs (matching Complaints & Requests format)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    // Today Tab
                    Expanded(
                      child: _buildPrimaryTab(
                        label: AppTranslations.pick(lang, en: 'Today', mr: 'आजच्या भेटी', hi: 'आज की भेंट'),
                        isActive: _activeTab == 'today',
                        icon: Icons.today_rounded,
                        onTap: () => setState(() {
                          _activeTab = 'today';
                          _displayedLimit = 20;
                        }),
                      ),
                    ),
                    const SizedBox(width: 4),
                    // All Visitors Tab
                    Expanded(
                      child: _buildPrimaryTab(
                        label: lang == 'mr'
                            ? 'सर्व नोंदी'
                            : (lang == 'hi' ? 'सभी आगंतुक' : 'All Visitors'),
                        isActive: _activeTab == 'all',
                        icon: Icons.people_alt_rounded,
                        onTap: () => setState(() {
                          _activeTab = 'all';
                          _displayedLimit = 20;
                        }),
                      ),
                    ),
                    const SizedBox(width: 4),
                    // Complaints & Help Tab
                    Expanded(
                      child: _buildPrimaryTab(
                        label: lang == 'mr'
                            ? 'तक्रारी / मदत'
                            : (lang == 'hi' ? 'शिकायतें / सहायता' : 'Grievances'),
                        isActive: _activeTab == 'complaints_help',
                        icon: Icons.volunteer_activism_rounded,
                        onTap: () => setState(() {
                          _activeTab = 'complaints_help';
                          _displayedLimit = 20;
                        }),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 2. Search, Area, Date & Purpose Filter Bar (matching Web VisitorLog.tsx)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 40,
                          child: TextField(
                            controller: _searchCtrl,
                            onChanged: (_) => setState(() => _displayedLimit = 20),
                            style: const TextStyle(fontSize: 13),
                            decoration: InputDecoration(
                              hintText: AppTranslations.pick(
                                lang,
                                en: 'Search by name, mobile, notes...',
                                mr: 'नाव, मोबाईल किंवा नोंदी शोधा...',
                                hi: 'नाम, मोबाइल या नोट्स से खोजें...',
                              ),
                              hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                              prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF94A3B8)),
                              suffixIcon: _searchCtrl.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.close_rounded, size: 16, color: Color(0xFF64748B)),
                                      padding: EdgeInsets.zero,
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        setState(() => _displayedLimit = 20);
                                      },
                                    )
                                  : null,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              filled: true,
                              fillColor: const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(color: Color(0xFF0284C7)),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      AppPdfButton.icon(
                        tooltip: lang == 'mr' ? 'अहवाल डाउनलोड करा' : (lang == 'hi' ? 'रिपोर्ट डाउनलोड करें' : 'Download Report'),
                        onPressed: () {
                          VisitorReportGenerator.generateAndPrintListReport(
                            visitors: filtered,
                            filterTitle: 'Tab: $_activeTab | Purpose: $_selectedPurpose',
                            lang: lang,
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _VisitorCompactFilterButton(
                          icon: Icons.location_on_outlined,
                          label: _areaQuery.isNotEmpty
                              ? AppTranslations.getAreaName(_areaQuery, lang)
                              : AppTranslations.pick(lang, en: 'Filter by Area', mr: 'भाग निवडा', hi: 'क्षेत्र चुनें'),
                          isActive: _areaQuery.isNotEmpty,
                          onTap: () => _openAreaFilterSheet(context, lang),
                          onClear: _areaQuery.isNotEmpty
                              ? () => setState(() {
                                    _areaQuery = '';
                                    _displayedLimit = 20;
                                  })
                              : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _VisitorCompactFilterButton(
                          icon: Icons.calendar_today_outlined,
                          label: _dateQuery.isNotEmpty
                              ? _formatDateSearchDisplay(_dateQuery, lang)
                              : AppTranslations.pick(lang, en: 'Filter by Date', mr: 'दिनांक निवडा', hi: 'तिथि चुनें'),
                          isActive: _dateQuery.isNotEmpty,
                          onTap: () => _openDateFilterSheet(context, lang),
                          onClear: _dateQuery.isNotEmpty
                              ? () => setState(() {
                                    _dateQuery = '';
                                    _displayedLimit = 20;
                                  })
                              : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final code in {
                          'All',
                          'Complaint',
                          'Meeting',
                          'Invitation',
                          'Donation',
                          'Help',
                          ...ref.watch(wardSetupProvider).visitPurposes,
                          'Other',
                        }.where((e) => e.trim().isNotEmpty)) ...[
                          if (code != 'All') const SizedBox(width: 6),
                          _VisitorPurposeChip(
                            label: code == 'All'
                                ? AppTranslations.t('common.all', lang: lang)
                                : _localizedPurpose(code, lang),
                            isSelected: _selectedPurpose == code,
                            onTap: () => setState(() {
                              _selectedPurpose = code;
                              _displayedLimit = 20;
                            }),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (_areaQuery.isNotEmpty || _dateQuery.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          if (_areaQuery.isNotEmpty)
                            _buildActiveFilterChip(
                              label: '${AppTranslations.pick(lang, en: 'Area: ', mr: 'भाग: ', hi: 'क्षेत्र: ')}${AppTranslations.getAreaName(_areaQuery, lang)}',
                              onDelete: () => setState(() {
                                _areaQuery = '';
                                _displayedLimit = 20;
                              }),
                            ),
                          if (_dateQuery.isNotEmpty) ...[
                            if (_areaQuery.isNotEmpty) const SizedBox(width: 6),
                            _buildActiveFilterChip(
                              label: '${AppTranslations.pick(lang, en: 'Date: ', mr: 'तारीख: ', hi: 'तिथि: ')}${_formatDateSearchDisplay(_dateQuery, lang)}',
                              onDelete: () => setState(() {
                                _dateQuery = '';
                                _displayedLimit = 20;
                              }),
                            ),
                          ],
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: _clearAllFilters,
                            child: Text(
                              AppTranslations.pick(lang, en: 'Clear all', mr: 'सर्व साफ करा', hi: 'सभी साफ़ करें'),
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0284C7),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const Divider(height: 1, thickness: 1, color: Color(0xFFE2E8F0)),

            // 3. Visitor List
            Expanded(
              child: _isLoading
                  ? const AppShimmerList(count: 6)
                  : filtered.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.people_outline_rounded, size: 52, color: Color(0xFFCBD5E1)),
                                const SizedBox(height: 12),
                                Text(
                                  lang == 'mr'
                                      ? 'कोणत्याही भेटींच्या नोंदी आढळल्या नाहीत'
                                      : (lang == 'hi' ? 'कोई आगंतुक रिकॉर्ड नहीं मिला' : 'No visitor records found'),
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  lang == 'mr'
                                      ? 'कार्यालयात येणाऱ्या नागरिकाची नोंद करण्यासाठी खालील "+ नवीन नोंद" वर टॅप करा.'
                                      : (lang == 'hi'
                                          ? 'कार्यालय में आने वाले नागरिक को दर्ज करने के लिए नीचे "+ नया आगंतुक" पर टैप करें।'
                                          : 'Tap "+ Log Visitor" below to register a citizen visit or appointment.'),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                                ),
                                if (_hasActiveFilters) ...[
                                  const SizedBox(height: 12),
                                  OutlinedButton.icon(
                                    onPressed: _clearAllFilters,
                                    icon: const Icon(Icons.filter_alt_off_rounded, size: 16),
                                    label: Text(
                                      AppTranslations.pick(
                                        lang,
                                        en: 'Clear Filters',
                                        mr: 'फिल्टर साफ करा',
                                        hi: 'फ़िल्टर साफ़ करें',
                                      ),
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: const Color(0xFF0284C7),
                                      side: const BorderSide(color: Color(0xFF0284C7)),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _fetchVisitors,
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                            itemCount: _visibleVisitors.length +
                                (filtered.isNotEmpty ? 1 : 0),
                            itemBuilder: (ctx, index) {
                              if (index == _visibleVisitors.length) {
                                return AppLoadMoreFooter(
                                  currentCount: _visibleVisitors.length,
                                  totalCount: filtered.length,
                                  pageSize: 20,
                                  onLoadMore: () {
                                    setState(() => _displayedLimit += 20);
                                  },
                                  label: AppTranslations.pick(lang, en: 'visitors', mr: 'भेटी', hi: 'आगंतुक'),
                                  isMarathi: lang == 'mr',
                                );
                              }
                              final visitor = _visibleVisitors[index];
                              return _buildVisitorCard(visitor, lang);
                            },
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveFilterChip({
    required String label,
    required VoidCallback onDelete,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 3, 4, 3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onDelete,
            child: const Icon(Icons.cancel_rounded, size: 14, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }

  void _openAreaFilterSheet(BuildContext context, String lang) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (ctx) => _VisitorSearchFilterSheet(
        lang: lang,
        icon: Icons.location_on_rounded,
        itemIcon: Icons.location_on_outlined,
        title: AppTranslations.pick(lang, en: 'Filter by Area', mr: 'भाग निवडा', hi: 'क्षेत्र चुनें'),
        hintText: AppTranslations.pick(lang, en: 'Search area...', mr: 'भाग शोधा...', hi: 'क्षेत्र खोजें...'),
        allLabel: AppTranslations.getAllAreas(lang),
        emptyLabel: AppTranslations.pick(
          lang,
          en: 'No areas found',
          mr: 'कोणतेही क्षेत्र सापडले नाही',
          hi: 'कोई क्षेत्र नहीं मिला',
        ),
        initialValue: _areaQuery,
        options: _uniqueAreas,
        optionDisplay: (area) => AppTranslations.getAreaName(area, lang),
        optionMatcher: (area, q) {
          final raw = AppTranslations.normalizeAsciiDigits(area).toLowerCase();
          final loc = AppTranslations.normalizeAsciiDigits(
            AppTranslations.getAreaName(area, lang),
          ).toLowerCase();
          return raw.contains(q) || loc.contains(q);
        },
        onSelect: (selected) {
          Navigator.pop(ctx);
          setState(() {
            _areaQuery = selected ?? '';
            _displayedLimit = 20;
          });
        },
      ),
    );
  }

  Future<void> _pickCustomFilterDate(BuildContext context) async {
    final picked = await showThemedDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      setState(() {
        _dateQuery = DateFormat('MMM d, yyyy').format(picked);
        _displayedLimit = 20;
      });
    }
  }

  void _openDateFilterSheet(BuildContext context, String lang) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (ctx) => _VisitorSearchFilterSheet(
        lang: lang,
        icon: Icons.calendar_today_rounded,
        itemIcon: Icons.calendar_today_outlined,
        title: AppTranslations.pick(lang, en: 'Filter by Date', mr: 'दिनांक निवडा', hi: 'तिथि के अनुसार फ़िल्टर करें'),
        hintText: AppTranslations.pick(lang, en: 'Search date (e.g. Dec 2026)...', mr: 'तारीख शोधा...', hi: 'तिथि खोजें...'),
        allLabel: AppTranslations.pick(
          lang,
          en: 'All Dates (Clear Date Filter)',
          mr: 'सर्व तारखा (फिल्टर काढा)',
          hi: 'सभी तिथियां (फ़िल्टर हटाएं)',
        ),
        emptyLabel: AppTranslations.pick(
          lang,
          en: 'No dates found',
          mr: 'कोणतीही तारीख सापडली नाही',
          hi: 'कोई तिथि नहीं मिली',
        ),
        initialValue: _dateQuery,
        options: _uniqueDates,
        optionDisplay: (key) => _formatDateSearchDisplay(key, lang),
        optionMatcher: (key, q) {
          if (AppTranslations.normalizeAsciiDigits(key).toLowerCase().contains(q)) {
            return true;
          }
          final parsed = DateFormat('MMM d, yyyy').tryParse(key);
          if (parsed != null) {
            final loc1 = AppTranslations.normalizeAsciiDigits(
              AppTranslations.formatDate(parsed, lang, pattern: 'MMM d, yyyy'),
            ).toLowerCase();
            final loc2 = AppTranslations.normalizeAsciiDigits(
              AppTranslations.formatDate(parsed, lang, pattern: 'dd MMM yyyy'),
            ).toLowerCase();
            return loc1.contains(q) || loc2.contains(q);
          }
          return false;
        },
        onPickCalendar: () async {
          Navigator.pop(ctx);
          await _pickCustomFilterDate(context);
        },
        onSelect: (selected) {
          Navigator.pop(ctx);
          setState(() {
            _dateQuery = selected ?? '';
            _displayedLimit = 20;
          });
        },
      ),
    );
  }

  Widget _buildPrimaryTab({
    required String label,
    required bool isActive,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: isActive
              ? const [BoxShadow(color: Color(0x0A000000), blurRadius: 4, offset: Offset(0, 1))]
              : null,
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: isActive ? const Color(0xFF0284C7) : const Color(0xFF64748B),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
                  color: isActive ? const Color(0xFF0284C7) : const Color(0xFF64748B),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVisitorCard(VisitorModel visitor, String lang) {
    final dateStr = AppTranslations.formatDate(visitor.visitDate, lang, pattern: 'dd MMM yyyy');
    final timeStr = AppTranslations.formatTime(visitor.visitDate, lang);
    final refPrefix = AppTranslations.pick(lang, en: 'Ref:', mr: 'संदर्भ:', hi: 'संदर्भ:');
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(color: Color(0x06000000), blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => VisitorDetailScreen(
                visitor: visitor,
                onVisitorUpdated: () => _fetchVisitors(showLoading: false),
              ),
            ),
          );
        },
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Row: Avatar, Name, Mobile, Purpose Pill
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: visitor.purposeBgColor,
                    child: Text(
                      visitor.name.isNotEmpty ? visitor.name[0].toUpperCase() : 'V',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: visitor.purposeColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppTranslatedText(
                          visitor.name,
                          isName: true,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        if (visitor.mobile.isNotEmpty)
                          Text(
                            '+91 ${AppTranslations.formatDigits(visitor.mobile, lang)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: visitor.purposeBgColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: visitor.purposeColor.withValues(alpha: 0.3)),
                    ),
                    child: AppTranslatedText(
                      _localizedPurpose(visitor.purpose, lang),
                      targetLanguage: lang,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: visitor.purposeColor,
                      ),
                    ),
                  ),
                ],
              ),

              if (visitor.remarks != null && visitor.remarks!.isNotEmpty) ...[
                const SizedBox(height: 8),
                AppTranslatedText(
                  visitor.remarks!,
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569), height: 1.3),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],

              const SizedBox(height: 10),

              // Badges Row: Time, Location, Amount, Reference
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _buildTag(
                    Icons.access_time_rounded,
                    '$dateStr, $timeStr',
                    const Color(0xFF0284C7),
                    const Color(0xFFF0F9FF),
                  ),
                  if (visitor.area != null && visitor.area!.isNotEmpty)
                    _buildTranslatedTag(
                      Icons.location_on_outlined,
                      AppTranslations.getAreaName(visitor.area!, lang),
                      const Color(0xFF475569),
                      const Color(0xFFF8FAFC),
                      lang: lang,
                    ),
                  if (visitor.amount != null && visitor.amount!.isNotEmpty)
                    _buildTag(
                      Icons.currency_rupee_rounded,
                      AppTranslations.formatCurrency(visitor.amount!, lang),
                      const Color(0xFF0284C7),
                      const Color(0xFFF0F9FF),
                    ),
                  if (visitor.isInvitation &&
                      visitor.invitationType != null &&
                      visitor.invitationType!.isNotEmpty)
                    _buildTag(
                      Icons.celebration_rounded,
                      VisitorThanksgivingLetterHelper.localizeInvitationType(
                        visitor.invitationType,
                        lang,
                      ),
                      const Color(0xFF0284C7),
                      const Color(0xFFF0F9FF),
                    ),
                  if (visitor.reference != null && visitor.reference!.isNotEmpty)
                    _buildTranslatedTag(
                      Icons.person_pin_circle_outlined,
                      visitor.reference!,
                      const Color(0xFF0369A1),
                      const Color(0xFFF0F9FF),
                      prefix: '$refPrefix ',
                      isName: true,
                      lang: lang,
                    ),
                ],
              ),

              const SizedBox(height: 10),

              // Footer Quick Actions (Call, WhatsApp, Details)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (visitor.mobile.isNotEmpty)
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          InkWell(
                            onTap: () => _makePhoneCall(visitor.mobile),
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0F9FF),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: const Color(0xFFBAE6FD)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.phone_outlined, size: 13, color: Color(0xFF0284C7)),
                                  const SizedBox(width: 4),
                                  Text(
                                    AppTranslations.pick(lang, en: 'Call', mr: 'कॉल', hi: 'कॉल'),
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () => _openWhatsApp(visitor.mobile),
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0F9FF),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: const Color(0xFFBAE6FD)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.chat_bubble_outline_rounded, size: 13, color: Color(0xFF0284C7)),
                                  const SizedBox(width: 4),
                                  Text(
                                    AppTranslations.pick(lang, en: 'WhatsApp', mr: 'व्हॉट्सॲप', hi: 'व्हाट्सऐप'),
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (visitor.isInvitation)
                            InkWell(
                              onTap: () => VisitorThanksgivingLetterHelper.showThanksgivingLetterModal(
                                context,
                                visitor,
                                initialLang: lang,
                                tenant: ref.read(tenantProvider).tenant,
                                activeTier: ref.read(activeTierProvider),
                                isAmdar: ref.read(isAmdarProvider),
                              ),
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF0F9FF),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: const Color(0xFFBAE6FD)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.mark_email_read_outlined, size: 13, color: Color(0xFF0284C7)),
                                    const SizedBox(width: 4),
                                    Text(
                                      AppTranslations.pick(lang, en: 'Letter', mr: 'आभार पत्र', hi: 'धन्यवाद पत्र'),
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    )
                  else
                    const SizedBox.shrink(),
                  const SizedBox(width: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        AppTranslations.pick(lang, en: 'Details', mr: 'तपशील', hi: 'विवरण'),
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                      ),
                      const Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFF0284C7)),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTag(IconData icon, String label, Color textColor, Color bgColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: textColor.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: textColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: textColor),
          ),
        ],
      ),
    );
  }

  Widget _buildTranslatedTag(
    IconData icon,
    String text,
    Color textColor,
    Color bgColor, {
    required String lang,
    String prefix = '',
    bool isName = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: textColor.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: textColor),
          const SizedBox(width: 4),
          if (prefix.isNotEmpty)
            Text(
              prefix,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: textColor),
            ),
          Flexible(
            child: AppTranslatedText(
              text,
              isName: isName,
              targetLanguage: lang,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: textColor),
            ),
          ),
        ],
      ),
    );
  }
}

class _VisitorCompactFilterButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  const _VisitorCompactFilterButton({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: isActive ? const Color(0xFFE0F2FE) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isActive ? const Color(0xFF0284C7) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: const Color(0xFF0284C7)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                  color: isActive ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                ),
              ),
            ),
            if (onClear != null)
              GestureDetector(
                onTap: onClear,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 3),
                  child: Icon(Icons.close_rounded, size: 15, color: Color(0xFF64748B)),
                ),
              ),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: Color(0xFF0284C7)),
          ],
        ),
      ),
    );
  }
}

class _VisitorPurposeChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _VisitorPurposeChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF0284C7) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? const Color(0xFF0284C7) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
            color: isSelected ? Colors.white : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }
}

class _VisitorSearchFilterSheet extends StatefulWidget {
  final String lang;
  final IconData icon;
  final IconData itemIcon;
  final String title;
  final String hintText;
  final String allLabel;
  final String emptyLabel;
  final String initialValue;
  final List<String> options;
  final String Function(String option) optionDisplay;
  final bool Function(String option, String query) optionMatcher;
  final VoidCallback? onPickCalendar;
  final ValueChanged<String?> onSelect;

  const _VisitorSearchFilterSheet({
    required this.lang,
    required this.icon,
    required this.itemIcon,
    required this.title,
    required this.hintText,
    required this.allLabel,
    required this.emptyLabel,
    required this.initialValue,
    required this.options,
    required this.optionDisplay,
    required this.optionMatcher,
    this.onPickCalendar,
    required this.onSelect,
  });

  @override
  State<_VisitorSearchFilterSheet> createState() => _VisitorSearchFilterSheetState();
}

class _VisitorSearchFilterSheetState extends State<_VisitorSearchFilterSheet> {
  late final TextEditingController _searchCtrl = TextEditingController(text: widget.initialValue);

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    final q = AppTranslations.normalizeAsciiDigits(_searchCtrl.text.trim()).toLowerCase();
    final matches = q.isEmpty
        ? widget.options
        : widget.options.where((o) => widget.optionMatcher(o, q)).toList();

    return Material(
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.72),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 12, 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(widget.icon, color: const Color(0xFF0284C7), size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            if (widget.onPickCalendar != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: InkWell(
                  onTap: widget.onPickCalendar,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F9FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBAE6FD)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.calendar_month_rounded, size: 18, color: Color(0xFF0284C7)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Pick any date from calendar',
                              mr: 'कॅलेंडरमधून तारीख निवडा',
                              hi: 'कैलेंडर से कोई भी तिथि चुनें',
                            ),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0284C7),
                            ),
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, size: 20, color: Color(0xFF0284C7)),
                      ],
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (_) => setState(() {}),
                onSubmitted: (val) {
                  final clean = val.trim();
                  widget.onSelect(clean.isEmpty ? null : clean);
                },
                style: const TextStyle(fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: widget.hintText,
                  prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF94A3B8)),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 16),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() {});
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                  ),
                ),
              ),
            ),
            const Divider(height: 1, color: Color(0xFFE2E8F0)),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.fromLTRB(12, 8, 12, MediaQuery.of(context).viewInsets.bottom + 16),
                children: [
                  ListTile(
                    dense: true,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    leading: Icon(
                      Icons.all_inclusive_rounded,
                      size: 18,
                      color: widget.initialValue.isEmpty ? const Color(0xFF0284C7) : const Color(0xFF64748B),
                    ),
                    title: Text(
                      widget.allLabel,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: widget.initialValue.isEmpty ? FontWeight.w700 : FontWeight.w500,
                        color: widget.initialValue.isEmpty ? const Color(0xFF0284C7) : const Color(0xFF1E293B),
                      ),
                    ),
                    trailing: widget.initialValue.isEmpty
                        ? const Icon(Icons.check_rounded, color: Color(0xFF0284C7), size: 18)
                        : null,
                    onTap: () => widget.onSelect(null),
                  ),
                  if (_searchCtrl.text.trim().isNotEmpty)
                    ListTile(
                      dense: true,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      leading: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF0284C7)),
                      title: Text(
                        '${AppTranslations.pick(lang, en: 'Filter by:', mr: 'नुसार गाळा:', hi: 'फ़िल्टर करें:')} "${_searchCtrl.text.trim()}"',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0284C7),
                        ),
                      ),
                      onTap: () => widget.onSelect(_searchCtrl.text.trim()),
                    ),
                  const Divider(height: 8, thickness: 0.5, color: Color(0xFFE2E8F0)),
                  if (matches.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Center(
                        child: Text(
                          widget.emptyLabel,
                          style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                        ),
                      ),
                    )
                  else
                    ...matches.map((item) {
                      final isSelected = widget.initialValue == item;
                      return ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        leading: Icon(
                          widget.itemIcon,
                          size: 18,
                          color: isSelected ? const Color(0xFF0284C7) : const Color(0xFF64748B),
                        ),
                        title: Text(
                          widget.optionDisplay(item),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                            color: isSelected ? const Color(0xFF0284C7) : const Color(0xFF1E293B),
                          ),
                        ),
                        trailing: isSelected
                            ? const Icon(Icons.check_rounded, color: Color(0xFF0284C7), size: 18)
                            : null,
                        onTap: () => widget.onSelect(item),
                      );
                    }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

