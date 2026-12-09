import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../data/models/visitor_model.dart';
import '../../../data/models/voter_model.dart';
import '../../../data/repositories/visitors_repository.dart';
import '../../../data/repositories/voters_repository.dart';
import '../../navigation/app_drawer.dart';
import '../../widgets/app_modal_sheet.dart';
import '../../widgets/app_pdf_button.dart';
import '../../widgets/app_load_more_footer.dart';
import '../../widgets/app_shimmer_card.dart';
import '../../widgets/mobile_overview_card.dart';
import 'visitor_detail_screen.dart';
import 'visitor_report_generator.dart';
import '../../widgets/app_dropdown.dart';
import '../../../core/localization/app_translations.dart';
import '../../../core/services/translation_service.dart';
import '../../providers/language_provider.dart';

class VisitorsScreen extends ConsumerStatefulWidget {
  const VisitorsScreen({super.key});

  @override
  ConsumerState<VisitorsScreen> createState() => _VisitorsScreenState();
}

class _VisitorsScreenState extends ConsumerState<VisitorsScreen> {
  // Primary Tabs matching Complaints & Requests pattern:
  // 'today', 'all', 'complaints_help'
  String _activeTab = 'today';

  String _selectedPurpose = 'All';
  String _selectedArea = 'All';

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

  Future<void> _fetchVisitors() async {
    setState(() => _isLoading = true);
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

  List<VisitorModel> get _filteredVisitors {
    final query = AppTranslations.normalizeAsciiDigits(_searchCtrl.text.trim()).toLowerCase();

    return _allVisitors.where((v) {
      // Primary Tab
      if (_activeTab == 'today') {
        if (!v.isToday) return false;
      } else if (_activeTab == 'complaints_help') {
        final p = v.purpose.toLowerCase();
        if (p != 'complaint' && p != 'help' && p != 'donation') return false;
      }

      // Search Query (name or mobile)
      if (query.isNotEmpty) {
        final nameMatch = v.name.toLowerCase().contains(query);
        final mobileMatch = v.mobile.contains(query);
        final areaMatch = v.area?.toLowerCase().contains(query) ?? false;
        final refMatch = v.reference?.toLowerCase().contains(query) ?? false;
        if (!nameMatch && !mobileMatch && !areaMatch && !refMatch) return false;
      }

      // Purpose Filter
      if (_selectedPurpose != 'All' && v.purpose.toLowerCase() != _selectedPurpose.toLowerCase()) {
        return false;
      }

      // Area Filter
      if (_selectedArea != 'All') {
        final a = v.area ?? '';
        if (!a.toLowerCase().contains(_selectedArea.toLowerCase())) return false;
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
    switch (purpose) {
      case 'Complaint':
        return AppTranslations.pick(lang, en: 'Complaint', mr: 'तक्रार (Complaint)', hi: 'शिकायत');
      case 'Meeting':
        return AppTranslations.pick(lang, en: 'Meeting', mr: 'भेट / चर्चा (Meeting)', hi: 'बैठक / चर्चा');
      case 'Greeting':
      case 'Invitation':
        return AppTranslations.pick(lang, en: 'Greeting / Invite', mr: 'निमंत्रण / सत्कार', hi: 'निमंत्रण / सम्मान');
      case 'Help':
        return AppTranslations.pick(lang, en: 'Help / Relief', mr: 'वैयक्तिक मदत (Help)', hi: 'व्यक्तिगत सहायता');
      case 'Donation':
        return AppTranslations.pick(lang, en: 'Donation', mr: 'देणगी / निधी (Donation)', hi: 'दान / निधि');
      case 'Other':
        return AppTranslations.pick(lang, en: 'Other', mr: 'इतर (Other)', hi: 'अन्य');
      default:
        return purpose;
    }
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

    String selectedPurpose = 'Meeting';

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
                                    AppTranslations.pick(lang, en: 'Mobile (+91)', mr: 'मोबाईल (+91)', hi: 'मोबाइल (+91)'),
                                  ),
                                  TextField(
                                    controller: mobileCtrl,
                                    keyboardType: TextInputType.phone,
                                    decoration: inputDec(
                                      prefixText: '+91 ',
                                      hint: '9876543210',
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
                                      for (final code in const ['Complaint', 'Meeting', 'Greeting', 'Help', 'Donation', 'Other'])
                                        DropdownMenuItem(value: code, child: Text(_localizedPurpose(code, lang))),
                                    ],
                                    onChanged: (val) {
                                      if (val != null) setModalState(() => selectedPurpose = val);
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

                        if (isGreeting) ...[
                          const SizedBox(height: 14),
                          // Side-by-side: Event Date & Event Time
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    fieldLabel(
                                      AppTranslations.pick(
                                        lang,
                                        en: 'Event Date',
                                        mr: 'कार्यक्रमाची तारीख',
                                        hi: 'कार्यक्रम की तिथि',
                                      ),
                                    ),
                                    TextField(
                                      controller: eventDateCtrl,
                                      decoration: inputDec(hint: 'YYYY-MM-DD'),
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
                                        en: 'Event Time',
                                        mr: 'कार्यक्रमाची वेळ',
                                        hi: 'कार्यक्रम का समय',
                                      ),
                                    ),
                                    TextField(
                                      controller: eventTimeCtrl,
                                      decoration: inputDec(
                                        hint: AppTranslations.pick(lang, en: 'e.g. 18:30', mr: 'उदा. 18:30', hi: 'उदा. 18:30'),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],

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
                              hint: '5000',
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
                              if (name.isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      AppTranslations.pick(
                                        lang,
                                        en: 'Please enter visitor name',
                                        mr: 'कृपया अभ्यागताचे नाव प्रविष्ट करा',
                                        hi: 'कृपया आगंतुक का नाम दर्ज करें',
                                      ),
                                    ),
                                  ),
                                );
                                return;
                              }

                              Navigator.pop(ctx);
                              final newVisitor = VisitorModel(
                                id: 'VIS-${DateTime.now().millisecondsSinceEpoch % 10000}',
                                name: name,
                                mobile: mobileCtrl.text.trim(),
                                purpose: selectedPurpose,
                                area: areaCtrl.text.trim(),
                                reference: refCtrl.text.trim(),
                                remarks: remarksCtrl.text.trim(),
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
                                await repo.addVisitor(newVisitor);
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
                                      backgroundColor: const Color(0xFF0F766E),
                                    ),
                                  );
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
    );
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

    final todayCount = _allVisitors.where((v) => v.isToday).length;
    final allCount = _allVisitors.length;
    final complaintHelpCount = _allVisitors.where((v) {
      final p = v.purpose.toLowerCase();
      return p == 'complaint' || p == 'help' || p == 'donation';
    }).length;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0xFF0284C7),
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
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
        body: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: MobileOverviewCard(
            title: AppTranslations.pick(
              lang,
              en: 'Visitors Overview',
              mr: 'अभ्यागत आढावा',
              hi: 'आगंतुक अवलोकन',
            ),
            count: filtered.length,
            lang: lang,
            expandChild: true,
            trailing: AppPdfButton.icon(
              tooltip: lang == 'mr' ? 'अहवाल डाउनलोड करा' : (lang == 'hi' ? 'रिपोर्ट डाउनलोड करें' : 'Download Report'),
              onPressed: () {
                VisitorReportGenerator.generateAndPrintListReport(
                  visitors: filtered,
                  filterTitle: 'Tab: $_activeTab | Purpose: $_selectedPurpose',
                  lang: lang,
                );
              },
            ),
            child: Column(
              children: [
                // 1. Primary Navigation Tabs
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildPrimaryTab(
                          label: AppTranslations.pick(lang, en: 'Today', mr: 'आजच्या भेटी', hi: 'आज की भेंट'),
                          count: todayCount,
                          lang: lang,
                          isActive: _activeTab == 'today',
                          icon: Icons.today_rounded,
                          onTap: () => setState(() {
                            _activeTab = 'today';
                            _displayedLimit = 20;
                          }),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: _buildPrimaryTab(
                          label: lang == 'mr'
                              ? 'सर्व नोंदी'
                              : (lang == 'hi' ? 'सभी आगंतुक' : 'All Visitors'),
                          count: allCount,
                          lang: lang,
                          isActive: _activeTab == 'all',
                          icon: Icons.people_alt_rounded,
                          onTap: () => setState(() {
                            _activeTab = 'all';
                            _displayedLimit = 20;
                          }),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: _buildPrimaryTab(
                          label: lang == 'mr'
                              ? 'तक्रारी / मदत'
                              : (lang == 'hi' ? 'शिकायतें / सहायता' : 'Grievances'),
                          count: complaintHelpCount,
                          lang: lang,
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

                const SizedBox(height: 10),

                // 2. Search & Area Filter Bar
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => setState(() => _displayedLimit = 20),
                        decoration: InputDecoration(
                          hintText: AppTranslations.pick(
                            lang,
                            en: 'Search by name or mobile...',
                            mr: 'नाव किंवा मोबाईल नंबर शोधा...',
                            hi: 'नाम या मोबाइल नंबर से खोजें...',
                          ),
                          hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                          prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF94A3B8)),
                          suffixIcon: _searchCtrl.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 16),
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
                        ),
                      ),
                    ),
                    if (_uniqueAreas.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      AppDropdown<String>(
                        title: AppTranslations.pick(lang, en: 'Filter by Area', mr: 'भाग निवडा', hi: 'क्षेत्र चुनें'),
                        value: _selectedArea,
                        height: 42,
                        isExpanded: false,
                        backgroundColor: _selectedArea == 'All' ? const Color(0xFFF8FAFC) : const Color(0xFFE0F2FE),
                        borderColor: _selectedArea == 'All' ? const Color(0xFFCBD5E1) : const Color(0xFF0284C7),
                        prefixIcon: Icon(
                          Icons.location_on_outlined,
                          size: 17,
                          color: _selectedArea == 'All' ? const Color(0xFF64748B) : const Color(0xFF0284C7),
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'All',
                            child: Text(lang == 'mr' ? 'सर्व भाग' : (lang == 'hi' ? 'सभी क्षेत्र' : 'All Areas')),
                          ),
                          ..._uniqueAreas.map((a) => DropdownMenuItem(
                                value: a,
                                child: Text(AppTranslations.getAreaName(a, lang)),
                              )),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _selectedArea = val;
                              _displayedLimit = 20;
                            });
                          }
                        },
                      ),
                    ],
                  ],
                ),

                const SizedBox(height: 10),
                const Divider(height: 1, thickness: 1, color: Color(0xFFF1F5F9)),

                // 3. Visitor List
                Expanded(
                  child: _isLoading
                      ? const AppShimmerList(count: 6)
                      : filtered.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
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
                                  ],
                                ),
                              ),
                            )
                          : RefreshIndicator(
                              onRefresh: _fetchVisitors,
                              child: ListView.builder(
                                padding: const EdgeInsets.only(top: 10, bottom: 72),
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
        ),
      ),
    );
  }

  Widget _buildPrimaryTab({
    required String label,
    required int count,
    String lang = 'en',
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
                '$label (${AppTranslations.formatDigits(count, lang)})',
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
                onVisitorUpdated: _fetchVisitors,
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
                      const Color(0xFF16A34A),
                      const Color(0xFFF0FDF4),
                    ),
                  if (visitor.reference != null && visitor.reference!.isNotEmpty)
                    _buildTranslatedTag(
                      Icons.person_pin_circle_outlined,
                      visitor.reference!,
                      const Color(0xFF6B21A8),
                      const Color(0xFFFAF5FF),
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
                children: [
                  if (visitor.mobile.isNotEmpty)
                    Row(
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
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => _openWhatsApp(visitor.mobile),
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0FDF4),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFFBBF7D0)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.chat_bubble_outline_rounded, size: 13, color: Color(0xFF16A34A)),
                                const SizedBox(width: 4),
                                Text(
                                  AppTranslations.pick(lang, en: 'WhatsApp', mr: 'व्हॉट्सॲप', hi: 'व्हाट्सऐप'),
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF16A34A)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    const SizedBox.shrink(),

                  Row(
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

