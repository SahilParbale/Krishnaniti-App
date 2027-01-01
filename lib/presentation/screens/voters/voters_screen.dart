import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:nagarsevak_mobile/core/services/form_draft_service.dart';
import 'package:nagarsevak_mobile/presentation/widgets/draft_status_banner.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/localization/app_translations.dart';
import '../../../core/services/realtime_sync_service.dart';
import '../../../core/services/translation_service.dart';
import '../../../data/models/voter_model.dart';
import '../../../data/models/tenant_model.dart';
import '../../../data/repositories/voters_repository.dart';
import '../../providers/language_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../navigation/app_drawer.dart';
import '../../widgets/app_modal_sheet.dart';
import '../../widgets/app_required_fields_dialog.dart';
import '../../widgets/app_pdf_button.dart';
import '../../widgets/app_load_more_footer.dart';
import '../../widgets/app_shimmer_card.dart';
import 'voter_profile_screen.dart';
import 'voter_slip_generator.dart';
import '../../widgets/app_dropdown.dart';
import '../../widgets/app_filter_pickers.dart';

class VotersScreen extends ConsumerStatefulWidget {
  const VotersScreen({super.key});

  @override
  ConsumerState<VotersScreen> createState() => _VotersScreenState();
}

class _VotersScreenState extends ConsumerState<VotersScreen>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['voters'];

  @override
  void onRealtimeSync() => _loadVoters(showLoading: false);
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _addressFilterCtrl = TextEditingController();
  final TextEditingController _houseNoFilterCtrl = TextEditingController();
  final TextEditingController _casteFilterCtrl = TextEditingController();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  bool _isLoading = true;
  bool _isLoadingMore = false;
  List<VoterModel> _allVoters = [];
  Map<String, int> _voterStats = {};
  List<String> _boothsList = [];

  int _currentPage = 1;
  final int _pageSize = 25;
  int _totalItems = 0;

  String _selectedBooth = 'All';
  String _selectedFavour = 'All'; // 'All', 'Favourable', 'Neutral', 'Against', 'Swing'
  String _selectedGender = 'All'; // 'All', 'M', 'F', 'O'
  String _selectedAgeRange = 'All'; // 'All', '18-25', '26-40', '41-60', '60+'
  bool _friendsOnly = false;

  @override
  void initState() {
    super.initState();
    _loadVoters();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _addressFilterCtrl.dispose();
    _houseNoFilterCtrl.dispose();
    _casteFilterCtrl.dispose();
    super.dispose();
  }

  String? _trimmedOrNull(TextEditingController ctrl, {bool normalizeDigits = false}) {
    final raw = ctrl.text.trim();
    if (raw.isEmpty) return null;
    return normalizeDigits ? AppTranslations.normalizeAsciiDigits(raw) : raw;
  }

  Future<void> _loadVoters({bool showLoading = true}) async {
    if (showLoading) setState(() => _isLoading = true);
    final repo = ref.read(votersRepoProvider);

    final result = await repo.getPaginatedVoters(
      page: _currentPage,
      pageSize: _pageSize,
      query: AppTranslations.normalizeAsciiDigits(_searchCtrl.text.trim()),
      boothFilter: _selectedBooth != 'All' ? _selectedBooth : null,
      favourFilter: _selectedFavour != 'All' ? _selectedFavour : null,
      genderFilter: _selectedGender != 'All' ? _selectedGender : null,
      ageRangeFilter: _selectedAgeRange != 'All' ? _selectedAgeRange : null,
      addressFilter: _trimmedOrNull(_addressFilterCtrl),
      houseNoFilter: _trimmedOrNull(_houseNoFilterCtrl, normalizeDigits: true),
      casteFilter: _trimmedOrNull(_casteFilterCtrl),
      isFriendOnly: _friendsOnly,
    );
    final stats = await repo.getVotersStats();
    final booths = await repo.getBoothsList();

    if (mounted) {
      setState(() {
        _allVoters = result.items;
        _totalItems = result.totalCount;
        _voterStats = stats;
        _boothsList = booths;
        _isLoading = false;
      });
    }
  }

  Future<void> _loadMoreVoters() async {
    if (_isLoadingMore || _allVoters.length >= _totalItems) return;
    setState(() => _isLoadingMore = true);
    final repo = ref.read(votersRepoProvider);
    final nextPage = _currentPage + 1;

    final result = await repo.getPaginatedVoters(
      page: nextPage,
      pageSize: _pageSize,
      query: AppTranslations.normalizeAsciiDigits(_searchCtrl.text.trim()),
      boothFilter: _selectedBooth != 'All' ? _selectedBooth : null,
      favourFilter: _selectedFavour != 'All' ? _selectedFavour : null,
      genderFilter: _selectedGender != 'All' ? _selectedGender : null,
      ageRangeFilter: _selectedAgeRange != 'All' ? _selectedAgeRange : null,
      addressFilter: _trimmedOrNull(_addressFilterCtrl),
      houseNoFilter: _trimmedOrNull(_houseNoFilterCtrl, normalizeDigits: true),
      casteFilter: _trimmedOrNull(_casteFilterCtrl),
      isFriendOnly: _friendsOnly,
    );

    if (mounted) {
      setState(() {
        _currentPage = nextPage;
        _allVoters.addAll(result.items);
        _totalItems = result.totalCount;
        _isLoadingMore = false;
      });
    }
  }

  List<VoterModel> get _filteredVoters {
    final lang = ref.read(appLanguageProvider);
    var list = List<VoterModel>.from(_allVoters);
    final q = AppTranslations.normalizeAsciiDigits(_searchCtrl.text.trim().toLowerCase());
    if (q.isNotEmpty) {
      list = list.where((v) {
        final tName = (DynamicTranslationService.getCachedTranslation(
                  v.displayNameFor(lang),
                  lang,
                  isName: true,
                ) ??
                '')
            .toLowerCase();
        final tAddr = (DynamicTranslationService.getCachedTranslation(v.address, lang) ?? '').toLowerCase();
        return v.nameMarathi.toLowerCase().contains(q) ||
            v.nameEnglish.toLowerCase().contains(q) ||
            tName.contains(q) ||
            v.epicNo.toLowerCase().contains(q) ||
            v.address.toLowerCase().contains(q) ||
            tAddr.contains(q) ||
            (AppTranslations.normalizeAsciiDigits(v.mobile ?? '').contains(q)) ||
            (v.serialNo?.toString().contains(q) ?? false);
      }).toList();
    }
    return list;
  }

  bool get _hasMoreFilters =>
      _selectedGender != 'All' ||
      _selectedAgeRange != 'All' ||
      _friendsOnly ||
      _addressFilterCtrl.text.trim().isNotEmpty ||
      _houseNoFilterCtrl.text.trim().isNotEmpty ||
      _casteFilterCtrl.text.trim().isNotEmpty;

  bool get _hasAnyActiveFilter =>
      _selectedFavour != 'All' ||
      _selectedBooth != 'All' ||
      _searchCtrl.text.trim().isNotEmpty ||
      _hasMoreFilters;

  void _clearAllFilters() {
    _searchCtrl.clear();
    _addressFilterCtrl.clear();
    _houseNoFilterCtrl.clear();
    _casteFilterCtrl.clear();
    setState(() {
      _selectedBooth = 'All';
      _selectedFavour = 'All';
      _selectedGender = 'All';
      _selectedAgeRange = 'All';
      _friendsOnly = false;
      _currentPage = 1;
    });
    _loadVoters();
  }

  void _callVoter(String? mobile, String lang) async {
    if (mobile == null || mobile.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppTranslations.pick(
              lang,
              en: 'Mobile number not available for this voter',
              mr: 'या मतदाराचा मोबाईल नंबर उपलब्ध नाही',
              hi: 'इस मतदाता का मोबाइल नंबर उपलब्ध नहीं है',
            ),
          ),
        ),
      );
      return;
    }
    final clean = AppTranslations.normalizeAsciiDigits(mobile).replaceAll(RegExp(r'[^\d+]'), '');
    final url = Uri.parse('tel:+91$clean');
    try {
      await launchUrl(url);
    } catch (_) {}
  }

  void _shareSlipOnWhatsApp(VoterModel voter, String lang) async {
    final mobile = voter.mobile != null
        ? AppTranslations.normalizeAsciiDigits(voter.mobile!).replaceAll(RegExp(r'\D'), '')
        : '';
    final tName = await DynamicTranslationService.translateOrRaw(
      voter.displayNameFor(lang),
      lang,
      isName: true,
    );
    final tStation = await DynamicTranslationService.translateOrRaw(
      voter.displayPollingStationFor(lang),
      lang,
    );
    final tAddress = await DynamicTranslationService.translateOrRaw(voter.address, lang);
    final tBooth = await DynamicTranslationService.translateOrRaw(voter.booth, lang);
    final epicStr = AppTranslations.formatDigits(voter.epicNo, lang);
    final serialStr = AppTranslations.formatDigits(voter.serialNo?.toString() ?? '-', lang);
    final tenant = ref.read(tenantProvider).tenant ?? TenantModel.activeTenantSnapshot;
    final activeTier = ref.read(activeTierProvider);
    final wardBadge = tenant?.resolvedWardBadge(lang, activeTier: activeTier) ??
        AppTranslations.pick(lang, en: 'Ward Office', mr: 'प्रभाग कार्यालय', hi: 'वार्ड कार्यालय');
    final officeRep = tenant?.resolvedRepresentativeName(lang, activeTier: activeTier) ??
        AppTranslations.pick(lang, en: 'Office of Corporator', mr: 'नगरसेवक कार्यालय', hi: 'नगरसेवक कार्यालय');
    final officeFooter = '$officeRep, $wardBadge';
    final body = AppTranslations.pick(
      lang,
      en: 'Greetings $tName,\n\n'
          'Your official $wardBadge voter slip details:\n\n'
          '*Voter Name:* $tName\n'
          '*EPIC No:* $epicStr\n'
          '*Booth / Part No:* $tBooth\n'
          '*Serial No in Roll:* #$serialStr\n'
          '*Polling Station:* $tStation\n'
          '*Address:* $tAddress\n\n'
          'Please carry an identity card (EPIC or Aadhaar Card) on voting day.\n\n'
          '- $officeFooter',
      mr: 'नमस्कार $tName,\n\n'
          'आपली $wardBadge मधील अधिकृत मतदान पावती माहिती:\n\n'
          '*मतदाराचे नाव:* $tName\n'
          '*मतदार ओळखपत्र क्र. (EPIC):* $epicStr\n'
          '*बूथ / भाग क्र.:* $tBooth\n'
          '*यादीतील अनुक्रमांक:* #$serialStr\n'
          '*मतदान केंद्र:* $tStation\n'
          '*पत्ता:* $tAddress\n\n'
          'कृपया मतदानाच्या दिवशी ओळखपत्र (मतदार कार्ड किंवा आधार कार्ड) सोबत आणावे.\n\n'
          '- $officeFooter',
      hi: 'नमस्ते $tName,\n\n'
          '$wardBadge में आपकी आधिकारिक मतदाता पर्ची विवरण:\n\n'
          '*मतदाता का नाम:* $tName\n'
          '*पहचान पत्र क्र. (EPIC):* $epicStr\n'
          '*बूथ / भाग सं.:* $tBooth\n'
          '*सूची में क्रमांक:* #$serialStr\n'
          '*मतदान केंद्र:* $tStation\n'
          '*पता:* $tAddress\n\n'
          'कृपया मतदान के दिन एक पहचान पत्र (EPIC या आधार कार्ड) साथ लाएं।\n\n'
          '- $officeFooter',
    );
    final msg = Uri.encodeComponent(body);

    Uri url;
    if (mobile.isNotEmpty) {
      url = Uri.parse('https://wa.me/91$mobile?text=$msg');
    } else {
      url = Uri.parse('https://wa.me/?text=$msg');
    }

    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  void _showHelpGuide(String lang) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.only(bottom: 24),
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppModalHeader(
              icon: Icons.person_search_rounded,
              title: AppTranslations.pick(
                lang,
                en: 'Voter Search & Management',
                mr: 'मतदार शोध आणि व्यवस्थापन',
                hi: 'मतदाता खोज और प्रबंधन',
              ),
              subtitle: AppTranslations.pick(
                lang,
                en: '${ref.read(tenantProvider).tenant?.resolvedWardBadge(lang, activeTier: ref.read(activeTierProvider)) ?? AppTranslations.pick(lang, en: 'Ward Office', mr: 'प्रभाग कार्यालय', hi: 'वार्ड कार्यालय')} Digital Electoral Roll System',
                mr: '${ref.read(tenantProvider).tenant?.resolvedWardBadge(lang, activeTier: ref.read(activeTierProvider)) ?? AppTranslations.pick(lang, en: 'Ward Office', mr: 'प्रभाग कार्यालय', hi: 'वार्ड कार्यालय')} डिजिटल मतदार यादी प्रणाली',
                hi: '${ref.read(tenantProvider).tenant?.resolvedWardBadge(lang, activeTier: ref.read(activeTierProvider)) ?? AppTranslations.pick(lang, en: 'Ward Office', mr: 'प्रभाग कार्यालय', hi: 'वार्ड कार्यालय')} डिजिटल मतदाता सूची प्रणाली',
              ),
              onClose: () => Navigator.pop(ctx),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(
                children: [
                  _buildHelpPoint(
                    icon: Icons.search_rounded,
                    title: AppTranslations.pick(
                      lang,
                      en: 'Instant Multi-Search',
                      mr: 'त्वरित बहु-शोध सुविधा',
                      hi: 'त्वरित मल्टी-सर्च',
                    ),
                    desc: AppTranslations.pick(
                      lang,
                      en: 'Search instantly by name, EPIC number, address, mobile, or roll serial number.',
                      mr: 'नाव, EPIC क्रमांक, पत्ता, मोबाईल किंवा यादीतील अनुक्रमांकाद्वारे त्वरित शोधा.',
                      hi: 'नाम, EPIC नंबर, पता, मोबाइल या सूची क्रमांक से तुरंत खोजें।',
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildHelpPoint(
                    icon: Icons.badge_outlined,
                    title: AppTranslations.pick(
                      lang,
                      en: 'Official Voter Slip',
                      mr: 'अधिकृत मतदान पावती',
                      hi: 'आधिकारिक मतदाता पर्ची',
                    ),
                    desc: AppTranslations.pick(
                      lang,
                      en: 'Send official slip via WhatsApp in 1-tap or print PDF directly.',
                      mr: 'एका क्लिकवर व्हॉट्सअॅपवर अधिकृत पावती पाठवा किंवा थेट PDF प्रिंट करा.',
                      hi: 'एक टैप में व्हाट्सऐप पर आधिकारिक पर्ची भेजें या सीधे PDF प्रिंट करें।',
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildHelpPoint(
                    icon: Icons.family_restroom_rounded,
                    title: AppTranslations.pick(
                      lang,
                      en: 'Family Grouping',
                      mr: 'कुटुंबनिहाय गटवारी',
                      hi: 'परिवार समूह दृश्य',
                    ),
                    desc: AppTranslations.pick(
                      lang,
                      en: 'Group all voters by house number and view household relationships.',
                      mr: 'घर क्रमांकानुसार सर्व मतदारांचे गट पहा आणि कौटुंबिक नातेसंबंध तपासा.',
                      hi: 'मकान नंबर के अनुसार सभी मतदाताओं को समूहित करें और पारिवारिक संबंध देखें।',
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildHelpPoint(
                    icon: Icons.how_to_vote_outlined,
                    title: AppTranslations.pick(
                      lang,
                      en: 'Political Stance Tagging',
                      mr: 'राजकीय भूमिका नोंदणी',
                      hi: 'राजनीतिक रुझान टैगिंग',
                    ),
                    desc: AppTranslations.pick(
                      lang,
                      en: 'Tag voter stance as Favourable, Neutral, Against, or Undecided for ward strategy.',
                      mr: 'प्रभाग रणनीतीसाठी मतदाराची भूमिका अनुकूल, तटस्थ, प्रतिकूल किंवा अनिश्चित अशी नोंदवा.',
                      hi: 'वार्ड रणनीति के लिए मतदाता का रुझान अनुकूल, तटस्थ, प्रतिकूल या अनिश्चित के रूप में टैग करें।',
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0284C7),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(
                        AppTranslations.pick(lang, en: 'Got it', mr: 'समजले', hi: 'समझ गया'),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHelpPoint({required IconData icon, required String title, required String desc}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: const Color(0xFF0284C7)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 2),
              Text(desc, style: TextStyle(fontSize: 12, color: Colors.grey.shade700, height: 1.35)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _sheetFilterInput({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    required VoidCallback onClear,
  }) {
    return TextField(
      controller: controller,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
        prefixIcon: Icon(icon, size: 18, color: const Color(0xFF64748B)),
        suffixIcon: controller.text.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.clear, size: 16),
                onPressed: onClear,
              )
            : null,
        isDense: true,
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
      ),
    );
  }

  void _showFilterSheet(String lang) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.85,
            ),
            padding: EdgeInsets.fromLTRB(
              22,
              22,
              22,
              MediaQuery.of(ctx).viewInsets.bottom + 22,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Material(
              color: Colors.transparent,
              child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        AppTranslations.pick(lang, en: 'Filters', mr: 'फिल्टर', hi: 'फ़िल्टर'),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      TextButton(
                        onPressed: () {
                          _addressFilterCtrl.clear();
                          _houseNoFilterCtrl.clear();
                          _casteFilterCtrl.clear();
                          setState(() {
                            _selectedBooth = 'All';
                            _selectedFavour = 'All';
                            _selectedGender = 'All';
                            _selectedAgeRange = 'All';
                            _friendsOnly = false;
                            _currentPage = 1;
                          });
                          Navigator.pop(ctx);
                          _loadVoters();
                        },
                        child: Text(AppTranslations.pick(lang, en: 'Reset', mr: 'रीसेट करा', hi: 'रीसेट करें')),
                      ),
                    ],
                  ),
                  const Divider(),
                  const SizedBox(height: 8),

                  // Gender
                  Text(
                    AppTranslations.pick(lang, en: 'Gender', mr: 'लिंग', hi: 'लिंग'),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      {'key': 'All', 'label': AppTranslations.getAll(lang)},
                      {'key': 'M', 'label': AppTranslations.getGender('M', lang)},
                      {'key': 'F', 'label': AppTranslations.getGender('F', lang)},
                      {'key': 'O', 'label': AppTranslations.getGender('O', lang)},
                    ].map((g) {
                      final sel = _selectedGender == g['key'];
                      return ChoiceChip(
                        label: Text(g['label']!),
                        selected: sel,
                        onSelected: (_) {
                          setModalState(() => _selectedGender = g['key']!);
                          setState(() => _selectedGender = g['key']!);
                        },
                        selectedColor: const Color(0xFF0284C7),
                        labelStyle: TextStyle(color: sel ? Colors.white : Colors.black87, fontSize: 12),
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 14),

                  // Age Brackets
                  Text(
                    AppTranslations.pick(lang, en: 'Age Range', mr: 'वयोगट', hi: 'आयु वर्ग'),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      {'key': 'All', 'label': AppTranslations.getAll(lang)},
                      {
                        'key': '18-25',
                        'label': AppTranslations.pick(lang, en: '18-25 (Youth)', mr: '१८-२५ (युवा)', hi: '१८-२५ (युवा)'),
                      },
                      {
                        'key': '26-40',
                        'label': AppTranslations.formatDigits('26-40', lang),
                      },
                      {
                        'key': '41-60',
                        'label': AppTranslations.formatDigits('41-60', lang),
                      },
                      {
                        'key': '60+',
                        'label': AppTranslations.pick(lang, en: '60+ (Senior)', mr: '६०+ (ज्येष्ठ)', hi: '६०+ (वरिष्ठ)'),
                      },
                    ].map((a) {
                      final sel = _selectedAgeRange == a['key'];
                      return ChoiceChip(
                        label: Text(a['label']!),
                        selected: sel,
                        onSelected: (_) {
                          setModalState(() => _selectedAgeRange = a['key']!);
                          setState(() => _selectedAgeRange = a['key']!);
                        },
                        selectedColor: const Color(0xFF0284C7),
                        labelStyle: TextStyle(color: sel ? Colors.white : Colors.black87, fontSize: 12),
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 14),

                  // Address, House No & Caste Filters matching Web VoterList.tsx
                  Text(
                    AppTranslations.pick(lang, en: 'Address / Area', mr: 'पत्ता / परिसर', hi: 'पता / क्षेत्र'),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  _sheetFilterInput(
                    controller: _addressFilterCtrl,
                    hint: AppTranslations.pick(lang, en: 'Filter by address...', mr: 'पत्त्यानुसार शोधा...', hi: 'पते से खोजें...'),
                    icon: Icons.location_on_outlined,
                    onClear: () {
                      _addressFilterCtrl.clear();
                      setModalState(() {});
                    },
                  ),
                  const SizedBox(height: 12),

                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(lang, en: 'House No', mr: 'घर क्र.', hi: 'मकान नं.'),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 6),
                            _sheetFilterInput(
                              controller: _houseNoFilterCtrl,
                              hint: AppTranslations.pick(lang, en: 'House no...', mr: 'घर क्र...', hi: 'मकान नं...'),
                              icon: Icons.home_outlined,
                              onClear: () {
                                _houseNoFilterCtrl.clear();
                                setModalState(() {});
                              },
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
                              AppTranslations.pick(lang, en: 'Caste', mr: 'जात', hi: 'जाति'),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 6),
                            _sheetFilterInput(
                              controller: _casteFilterCtrl,
                              hint: AppTranslations.pick(lang, en: 'Filter caste...', mr: 'जात शोधा...', hi: 'जाति खोजें...'),
                              icon: Icons.filter_alt_outlined,
                              onClear: () {
                                _casteFilterCtrl.clear();
                                setModalState(() {});
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 14),

                  // Friends only toggle
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Only Friends & Relatives',
                        mr: 'फक्त मित्र आणि नातेवाईक',
                        hi: 'केवल मित्र और रिश्तेदार',
                      ),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                    value: _friendsOnly,
                    activeColor: const Color(0xFF0284C7),
                    onChanged: (val) {
                      setModalState(() => _friendsOnly = val);
                      setState(() => _friendsOnly = val);
                    },
                  ),

                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        setState(() => _currentPage = 1);
                        Navigator.pop(ctx);
                        _loadVoters();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0284C7),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: Text(
                        AppTranslations.pick(lang, en: 'Apply Filters', mr: 'फिल्टर लागू करा', hi: 'फ़िल्टर लागू करें'),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ),
          );
        },
      ),
    );
  }

  void _showAddVoterModal() {
    final lang = ref.read(appLanguageProvider);
    final epicNoCtrl = TextEditingController();
    final mobileCtrl = TextEditingController();
    final nameEnCtrl = TextEditingController();
    final nameMrCtrl = TextEditingController();
    final ageCtrl = TextEditingController();
    String gender = 'M';
    final casteCtrl = TextEditingController();
    final addressEnCtrl = TextEditingController();
    final addressMrCtrl = TextEditingController();
    final houseCtrl = TextEditingController();
    final wardCtrl = TextEditingController();
    final acCtrl = TextEditingController();
    final numericSelectedBooth = int.tryParse(
      AppTranslations.normalizeAsciiDigits(_selectedBooth.trim()),
    );
    final boothCtrl = TextEditingController(
      text: numericSelectedBooth != null ? numericSelectedBooth.toString() : '',
    );
    final serialCtrl = TextEditingController();
    bool isSaving = false;

    final initialBoothText = boothCtrl.text;
    final draft = FormDraftBinding(
      draftKey: 'voter_add_form',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'epic': epicNoCtrl,
        'mobile': mobileCtrl,
        'nameEn': nameEnCtrl,
        'nameMr': nameMrCtrl,
        'age': ageCtrl,
        'caste': casteCtrl,
        'addrEn': addressEnCtrl,
        'addrMr': addressMrCtrl,
        'house': houseCtrl,
        'ward': wardCtrl,
        'ac': acCtrl,
        'booth': boothCtrl,
        'serial': serialCtrl,
      },
      extraValues: () => {'gender': gender},
      restoreExtra: (extra) {
        if (extra['gender'] is String && extra['gender'].toString().isNotEmpty) {
          gender = extra['gender'].toString();
        }
      },
      hasExtraChanges: () => gender != 'M',
      resetExtra: () {
        gender = 'M';
        boothCtrl.text = initialBoothText;
      },
    );
    draft.attachAndRestore();
    var modalAlive = true;

    InputDecoration inputDec({String? hintText, Widget? prefixIcon, String? prefixText}) {
      return InputDecoration(
        hintText: hintText,
        prefixIcon: prefixIcon,
        prefixText: prefixText,
        hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
        prefixStyle: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.bold),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFF0284C7), width: 1.5),
        ),
      );
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          draft.onChanged = () {
            if (modalAlive && context.mounted) setModalState(() {});
          };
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
            child: Column(
              children: [
                AppModalHeader(
                  icon: Icons.person_add_rounded,
                  title: AppTranslations.pick(
                    lang,
                    en: 'Add New Voter',
                    mr: 'नवीन मतदार नोंदवा',
                    hi: 'नया मतदाता जोड़ें',
                  ),
                  subtitle: AppTranslations.pick(
                    lang,
                    en: '${ref.read(tenantProvider).tenant?.resolvedWardBadge(lang, activeTier: ref.read(activeTierProvider)) ?? AppTranslations.pick(lang, en: 'Ward Office', mr: 'प्रभाग कार्यालय', hi: 'वार्ड कार्यालय')} Voter Registration',
                    mr: '${ref.read(tenantProvider).tenant?.resolvedWardBadge(lang, activeTier: ref.read(activeTierProvider)) ?? AppTranslations.pick(lang, en: 'Ward Office', mr: 'प्रभाग कार्यालय', hi: 'वार्ड कार्यालय')} मतदार यादी नोंदणी',
                    hi: '${ref.read(tenantProvider).tenant?.resolvedWardBadge(lang, activeTier: ref.read(activeTierProvider)) ?? AppTranslations.pick(lang, en: 'Ward Office', mr: 'प्रभाग कार्यालय', hi: 'वार्ड कार्यालय')} मतदाता पंजीकरण',
                  ),
                  onClose: () => Navigator.pop(ctx),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      DraftStatusBanner(
                        visible: draft.hasDraft,
                        lang: lang,
                        onClear: () => draft.clearDraft(),
                      ),
                      // Section 1: Basic Information
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Basic Information',
                                mr: 'प्राथमिक माहिती',
                                hi: 'बुनियादी जानकारी',
                              ),
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 12),
                            // EPIC No & Mobile
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      AppFieldLabel(
                                        label: AppTranslations.pick(
                                          lang,
                                          en: 'EPIC No',
                                          mr: 'ओळखपत्र क्र. (EPIC No)',
                                          hi: 'पहचान पत्र क्र. (EPIC No)',
                                        ),
                                        isRequired: true,
                                      ),
                                      TextField(
                                        controller: epicNoCtrl,
                                        textCapitalization: TextCapitalization.characters,
                                        decoration: inputDec(hintText: 'MH/12/042/102941'),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      AppFieldLabel(
                                        label: AppTranslations.pick(
                                          lang,
                                          en: 'Mobile Number',
                                          mr: 'मोबाईल नंबर',
                                          hi: 'मोबाइल नंबर',
                                        ),
                                      ),
                                      TextField(
                                        controller: mobileCtrl,
                                        keyboardType: TextInputType.phone,
                                        maxLength: 10,
                                        buildCounter: (context, {required currentLength, required isFocused, maxLength}) => null,
                                        decoration: inputDec(
                                          prefixText: AppTranslations.formatDigits('+91 ', lang),
                                          hintText: AppTranslations.formatDigits('98220xxxxx', lang),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // Name English & Marathi
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      AppFieldLabel(
                                        label: AppTranslations.pick(
                                          lang,
                                          en: 'Full Name (English)',
                                          mr: 'पूर्ण नाव (इंग्रजी)',
                                          hi: 'पूरा नाम (अंग्रेज़ी)',
                                        ),
                                        isRequired: true,
                                      ),
                                      TextField(
                                        controller: nameEnCtrl,
                                        decoration: inputDec(hintText: 'e.g. Ramesh Kadam'),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      AppFieldLabel(
                                        label: AppTranslations.pick(
                                          lang,
                                          en: 'Full Name (Local)',
                                          mr: 'पूर्ण नाव (मराठी)',
                                          hi: 'पूरा नाम (हिंदी/मराठी)',
                                        ),
                                      ),
                                      TextField(
                                        controller: nameMrCtrl,
                                        decoration: inputDec(
                                          hintText: AppTranslations.pick(
                                            lang,
                                            en: 'e.g. रमेश कदम',
                                            mr: 'उदा. रमेश कदम',
                                            hi: 'उदा. रमेश कदम',
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // Age & Gender
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      AppFieldLabel(
                                        label: AppTranslations.pick(lang, en: 'Age', mr: 'वय', hi: 'उम्र'),
                                        isRequired: true,
                                      ),
                                      TextField(
                                        controller: ageCtrl,
                                        keyboardType: TextInputType.number,
                                        decoration: inputDec(
                                          hintText: AppTranslations.pick(lang, en: 'e.g. 35', mr: 'उदा. ३५', hi: 'उदा. ३५'),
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
                                      AppDropdownFormField<String>(
                                        label: AppTranslations.pick(lang, en: 'Gender', mr: 'लिंग', hi: 'लिंग'),
                                        isRequired: true,
                                        value: gender,
                                        items: [
                                          DropdownMenuItem(value: 'M', child: Text(AppTranslations.getGender('M', lang))),
                                          DropdownMenuItem(value: 'F', child: Text(AppTranslations.getGender('F', lang))),
                                          DropdownMenuItem(value: 'O', child: Text(AppTranslations.getGender('O', lang))),
                                        ],
                                        onChanged: (val) {
                                          if (val != null) {
                                            setModalState(() => gender = val);
                                            draft.notifyChanged();
                                          }
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // Caste
                            AppFieldLabel(
                              label: AppTranslations.pick(
                                lang,
                                en: 'Caste / Category',
                                mr: 'जात / प्रवर्ग',
                                hi: 'जाति / वर्ग',
                              ),
                            ),
                            TextField(
                              controller: casteCtrl,
                              decoration: inputDec(
                                hintText: AppTranslations.pick(
                                  lang,
                                  en: 'e.g. Open, OBC, SC, etc.',
                                  mr: 'उदा. मराठा, ब्राह्मण, ओबीसी, इ.',
                                  hi: 'उदा. सामान्य, ओबीसी, एससी आदि।',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Section 2: Address & Booth Details
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Address & Booth Details',
                                mr: 'पत्ता व मतदान केंद्र तपशील',
                                hi: 'पता और मतदान केंद्र विवरण',
                              ),
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 12),
                            AppFieldLabel(
                              label: AppTranslations.pick(
                                lang,
                                en: 'Address (English)',
                                mr: 'पत्ता (इंग्रजी)',
                                hi: 'पता (अंग्रेज़ी)',
                              ),
                            ),
                            TextField(
                              controller: addressEnCtrl,
                              maxLines: 2,
                              decoration: inputDec(hintText: 'e.g. Sadashiv Sadan, Shaniwar Peth, Pune'),
                            ),
                            const SizedBox(height: 12),
                            AppFieldLabel(
                              label: AppTranslations.pick(
                                lang,
                                en: 'Address (Local)',
                                mr: 'पत्ता (मराठी)',
                                hi: 'पता (हिंदी/मराठी)',
                              ),
                            ),
                            TextField(
                              controller: addressMrCtrl,
                              maxLines: 2,
                              decoration: inputDec(
                                hintText: AppTranslations.pick(
                                  lang,
                                  en: 'e.g. सदाशिव सदन, शनिवार पेठ, पुणे - ४११०३०',
                                  mr: 'उदा. सदाशिव सदन, शनिवार पेठ, पुणे - ४११०३०',
                                  hi: 'उदा. सदाशिव सदन, शनिवार पेठ, पुणे - ४११०३०',
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      AppFieldLabel(
                                        label: AppTranslations.pick(lang, en: 'House No', mr: 'घर क्र.', hi: 'मकान नं.'),
                                      ),
                                      TextField(
                                        controller: houseCtrl,
                                        decoration: inputDec(
                                          hintText: AppTranslations.pick(lang, en: 'e.g. 42', mr: 'उदा. ४२', hi: 'उदा. ४२'),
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
                                      AppFieldLabel(
                                        label: AppTranslations.pick(lang, en: 'Ward No', mr: 'प्रभाग क्र.', hi: 'वार्ड क्र.'),
                                      ),
                                      TextField(
                                        controller: wardCtrl,
                                        decoration: inputDec(
                                          hintText: AppTranslations.pick(lang, en: 'e.g. 12', mr: 'उदा. १२', hi: 'उदा. १२'),
                                        ),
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
                                      AppFieldLabel(
                                        label: AppTranslations.pick(lang, en: 'AC No', mr: 'विधानसभा क्र.', hi: 'विधानसभा क्र.'),
                                      ),
                                      TextField(
                                        controller: acCtrl,
                                        keyboardType: TextInputType.number,
                                        decoration: inputDec(hintText: AppTranslations.formatDigits('214', lang)),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      AppFieldLabel(
                                        label: AppTranslations.pick(
                                          lang,
                                          en: 'Part / Booth No',
                                          mr: 'यादी भाग / केंद्र',
                                          hi: 'भाग / बूथ नं.',
                                        ),
                                      ),
                                      TextField(
                                        controller: boothCtrl,
                                        keyboardType: TextInputType.number,
                                        decoration: inputDec(
                                          hintText: AppTranslations.formatDigits('28', lang),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            AppFieldLabel(
                              label: AppTranslations.pick(
                                lang,
                                en: 'Serial No in Electoral Roll',
                                mr: 'यादीतील अनुक्रमांक',
                                hi: 'मतदाता सूची क्रमांक',
                              ),
                            ),
                            TextField(
                              controller: serialCtrl,
                              keyboardType: TextInputType.number,
                              decoration: inputDec(
                                hintText: AppTranslations.pick(lang, en: 'e.g. 145', mr: 'उदा. १४५', hi: 'उदा. १४५'),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Submit & Cancel Buttons
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: () => Navigator.pop(ctx),
                              child: Text(
                                AppTranslations.pick(lang, en: 'Cancel', mr: 'रद्द करा', hi: 'रद्द करें'),
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0284C7),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                elevation: 0,
                              ),
                              icon: const Icon(Icons.check_circle_outline_rounded, size: 20),
                              label: Text(
                                isSaving
                                    ? AppTranslations.pick(lang, en: 'Saving...', mr: 'जतन होत आहे...', hi: 'सहेजा जा रहा है...')
                                    : AppTranslations.pick(lang, en: 'Save Voter', mr: 'मतदार जतन करा', hi: 'मतदाता सहेजें'),
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              onPressed: isSaving
                                  ? null
                                  : () async {
                                      final epic = AppTranslations.normalizeAsciiDigits(
                                        epicNoCtrl.text.trim(),
                                      ).toUpperCase();
                                      final nameEn = nameEnCtrl.text.trim();
                                      final ageInt = int.tryParse(
                                        AppTranslations.normalizeAsciiDigits(ageCtrl.text.trim()),
                                      );
                                      final ok = await validateAndShowRequiredPopup(
                                        ctx,
                                        lang: lang,
                                        fields: [
                                          RequiredFieldCheck(
                                            AppTranslations.pick(lang, en: 'EPIC No.', mr: 'मतदार ओळखपत्र क्र. (EPIC)', hi: 'मतदाता पहचान पत्र क्र. (EPIC)'),
                                            epic.isEmpty,
                                          ),
                                          RequiredFieldCheck(
                                            AppTranslations.pick(lang, en: 'Name (English)', mr: 'नाव (इंग्रजी)', hi: 'नाम (अंग्रेज़ी)'),
                                            nameEn.isEmpty,
                                          ),
                                          RequiredFieldCheck(
                                            AppTranslations.pick(lang, en: 'Age', mr: 'वय', hi: 'उम्र'),
                                            ageInt == null || ageInt <= 0,
                                          ),
                                        ],
                                      );
                                      if (!ok || ageInt == null) return;

                                      setModalState(() => isSaving = true);
                                      try {
                                        final acNo = int.tryParse(
                                          AppTranslations.normalizeAsciiDigits(acCtrl.text.trim()),
                                        );
                                        final partNo = int.tryParse(
                                          AppTranslations.normalizeAsciiDigits(boothCtrl.text.trim()),
                                        );

                                        final messenger = ScaffoldMessenger.of(context);
                                        await ref.read(votersRepoProvider).addVoterRecord(
                                              epicNo: epic,
                                              mobile: mobileCtrl.text.trim(),
                                              nameEnglish: nameEn,
                                              nameMarathi: nameMrCtrl.text.trim(),
                                              age: ageInt,
                                              gender: gender,
                                              caste: casteCtrl.text.trim(),
                                              addressEnglish: addressEnCtrl.text.trim(),
                                              addressMarathi: addressMrCtrl.text.trim(),
                                              houseNo: houseCtrl.text.trim(),
                                              wardNo: wardCtrl.text.trim(),
                                              acNo: acNo,
                                              partNo: partNo,
                                              serialNo: serialCtrl.text.trim(),
                                            );

                                        if (ctx.mounted) Navigator.pop(ctx);
                                        await draft.markSubmitted();
                                        if (!mounted) return;
                                        await _loadVoters(showLoading: false);

                                        messenger.showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              AppTranslations.pick(
                                                lang,
                                                en: 'Voter added successfully!',
                                                mr: 'नवीन मतदार यशस्वीरित्या जोडला गेला!',
                                                hi: 'नया मतदाता सफलतापूर्वक जोड़ा गया!',
                                              ),
                                            ),
                                            backgroundColor: const Color(0xFF0284C7),
                                          ),
                                        );
                                      } catch (e) {
                                        if (ctx.mounted) setModalState(() => isSaving = false);
                                        if (mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text('Failed to add voter: $e'),
                                              backgroundColor: const Color(0xFFDC2626),
                                            ),
                                          );
                                        }
                                      }
                                    },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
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

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final filtered = _filteredVoters;
    final totalRoll = _voterStats['total'] ?? 0;

    return Scaffold(
      key: _scaffoldKey,
      resizeToAvoidBottomInset: false,
      drawer: const NagarsevakAppDrawer(),
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0284C7),
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: Builder(
          builder: (ctx) => IconButton(
            icon: const Icon(Icons.menu_rounded, color: Colors.white, size: 24),
            tooltip: AppTranslations.pick(
              lang,
              en: 'Open Menu Drawer',
              mr: 'मेनू ड्रॉवर उघडा',
              hi: 'मेनू ड्रॉवर खोलें',
            ),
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
              AppTranslations.pick(
                lang,
                en: 'Voter Search',
                mr: 'मतदार शोध',
                hi: 'मतदाता खोज',
              ),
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
              AppTranslations.pick(
                lang,
                en: 'Voter directory & booth lookup',
                mr: 'मतदार यादी आणि बूथ तपशील',
                hi: 'मतदाता निर्देशिका और बूथ जानकारी',
              ),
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
        actions: [
          IconButton(
            icon: const Icon(Icons.help_outline_rounded, color: Colors.white),
            tooltip: AppTranslations.pick(
              lang,
              en: 'Voter Search Guide',
              mr: 'मतदार शोध मार्गदर्शक',
              hi: 'मतदाता खोज गाइड',
            ),
            onPressed: () => _showHelpGuide(lang),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          _buildPinnedFiltersHeader(
            filtered,
            _totalItems > 0 ? _totalItems : totalRoll,
            lang,
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadVoters,
              color: const Color(0xFF0284C7),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 80),
                children: [
                  if (_isLoading)
                    const AppShimmerList(count: 6)
                  else if (filtered.isEmpty)
                    _buildEmptyState(lang)
                  else
                    ...filtered.map((v) => _buildVoterCard(v, lang)),
                  if (!_isLoading && filtered.isNotEmpty)
                    AppLoadMoreFooter(
                      currentCount: _allVoters.length,
                      totalCount: _totalItems,
                      isLoading: _isLoadingMore,
                      pageSize: _pageSize,
                      onLoadMore: _loadMoreVoters,
                      label: AppTranslations.pick(
                        lang,
                        en: 'voters',
                        mr: 'मतदार',
                        hi: 'मतदाता',
                      ),
                      isMarathi: lang == 'mr',
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF0284C7),
        foregroundColor: Colors.white,
        elevation: 3,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: Text(
          AppTranslations.pick(
            lang,
            en: 'Add Voter',
            mr: 'मतदार जोडा',
            hi: 'मतदाता जोड़ें',
          ),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        onPressed: _showAddVoterModal,
      ),
    );
  }

  Widget _buildPinnedFiltersHeader(List<VoterModel> filtered, int totalRoll, String lang) {
    final stanceOptions = [
      ('All', AppTranslations.pick(lang, en: 'All Voters', mr: 'सर्व मतदार', hi: 'सभी मतदाता')),
      ('Favourable', AppTranslations.pick(lang, en: 'Favourable', mr: 'अनुकूल', hi: 'अनुकूल')),
      ('Neutral', AppTranslations.pick(lang, en: 'Neutral', mr: 'तटस्थ', hi: 'तटस्थ')),
      ('Against', AppTranslations.pick(lang, en: 'Against', mr: 'प्रतिकूल', hi: 'प्रतिकूल')),
      ('Swing', AppTranslations.pick(lang, en: 'Undecided', mr: 'अनिश्चित', hi: 'अनिश्चित')),
    ];
    final selectedStanceLabel = stanceOptions
        .firstWhere(
          (e) => e.$1.toLowerCase() == _selectedFavour.toLowerCase(),
          orElse: () => stanceOptions.first,
        )
        .$2;

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        children: [
          // Row 1: Search Input + More Filters + PDF Download Icon
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) {
                      setState(() => _currentPage = 1);
                      _loadVoters();
                    },
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: AppTranslations.pick(
                        lang,
                        en: 'Search name, EPIC, address, mobile or serial no...',
                        mr: 'नाव, EPIC, पत्ता, मोबाईल किंवा अनुक्रमांक शोधा...',
                        hi: 'नाम, EPIC, पता, मोबाइल या क्रमांक खोजें...',
                      ),
                      hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                      prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF94A3B8)),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close, size: 16, color: Color(0xFF64748B)),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _currentPage = 1);
                                _loadVoters();
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFF0284C7)),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () => _showFilterSheet(lang),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _hasMoreFilters ? const Color(0xFFE0F2FE) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _hasMoreFilters ? const Color(0xFF0284C7) : const Color(0xFFCBD5E1),
                    ),
                  ),
                  child: Icon(
                    Icons.tune_rounded,
                    size: 19,
                    color: _hasMoreFilters ? const Color(0xFF0284C7) : const Color(0xFF64748B),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              AppPdfButton.icon(
                tooltip: AppTranslations.getDownloadReport(lang),
                onPressed: () => VoterSlipGenerator.downloadVotersListReport(
                  voters: filtered,
                  totalCount: totalRoll,
                  currentFilterSummary: _selectedBooth != 'All'
                      ? '${AppTranslations.pick(lang, en: "Booth", mr: "बूथ", hi: "बूथ")}: $_selectedBooth'
                      : null,
                  lang: lang,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Row 2: Political Stance Dropdown + Booth Dropdown side-by-side
          Row(
            children: [
              Expanded(
                child: AppDropdown<String>(
                  title: AppTranslations.pick(
                    lang,
                    en: 'Filter by Stance',
                    mr: 'राजकीय भूमिका निवडा',
                    hi: 'राजनीतिक रुझान चुनें',
                  ),
                  value: stanceOptions.any((e) => e.$1 == _selectedFavour)
                      ? _selectedFavour
                      : 'All',
                  height: 38,
                  isExpanded: true,
                  backgroundColor: const Color(0xFFF8FAFC),
                  borderColor: const Color(0xFFE2E8F0),
                  prefixIcon: const Icon(
                    Icons.thumb_up_alt_outlined,
                    size: 15,
                    color: Color(0xFF0284C7),
                  ),
                  items: stanceOptions.map((opt) {
                    return DropdownMenuItem(
                      value: opt.$1,
                      child: Text(
                        opt.$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedFavour = val;
                        _currentPage = 1;
                      });
                      _loadVoters();
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppDropdown<String>(
                  title: AppTranslations.pick(
                    lang,
                    en: 'Filter by Booth',
                    mr: 'बूथनुसार निवडा',
                    hi: 'बूथ से फ़िल्टर करें',
                  ),
                  value: _selectedBooth == 'All' || _boothsList.contains(_selectedBooth)
                      ? _selectedBooth
                      : 'All',
                  height: 38,
                  isExpanded: true,
                  backgroundColor: const Color(0xFFF8FAFC),
                  borderColor: const Color(0xFFE2E8F0),
                  prefixIcon: const Icon(
                    Icons.how_to_vote_outlined,
                    size: 15,
                    color: Color(0xFF0284C7),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'All',
                      child: Text(
                        AppTranslations.pick(lang, en: 'All Booths', mr: 'सर्व बूथ', hi: 'सभी बूथ'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                    ..._boothsList.map(
                      (b) => DropdownMenuItem(
                        value: b,
                        child: AppTranslatedText(
                          b,
                          targetLanguage: lang,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedBooth = val;
                        _currentPage = 1;
                      });
                      _loadVoters();
                    }
                  },
                ),
              ),
            ],
          ),

          // Active Filter Chips Bar
          if (_hasAnyActiveFilter) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (_selectedFavour != 'All')
                    AppActiveFilterChip(
                      label: selectedStanceLabel,
                      lang: lang,
                      onDelete: () {
                        setState(() {
                          _selectedFavour = 'All';
                          _currentPage = 1;
                        });
                        _loadVoters();
                      },
                    ),
                  if (_selectedBooth != 'All')
                    AppActiveFilterChip(
                      label: _selectedBooth,
                      prefix: '${AppTranslations.pick(lang, en: "Booth", mr: "बूथ", hi: "बूथ")}: ',
                      translateDynamic: true,
                      lang: lang,
                      onDelete: () {
                        setState(() {
                          _selectedBooth = 'All';
                          _currentPage = 1;
                        });
                        _loadVoters();
                      },
                    ),
                  if (_searchCtrl.text.trim().isNotEmpty)
                    AppActiveFilterChip(
                      label: _searchCtrl.text.trim(),
                      prefix: '${AppTranslations.pick(lang, en: "Search", mr: "शोध", hi: "खोज")}: ',
                      lang: lang,
                      onDelete: () {
                        _searchCtrl.clear();
                        setState(() => _currentPage = 1);
                        _loadVoters();
                      },
                    ),
                  if (_selectedGender != 'All')
                    AppActiveFilterChip(
                      label: _selectedGender,
                      prefix: '${AppTranslations.pick(lang, en: "Gender", mr: "लिंग", hi: "लिंग")}: ',
                      lang: lang,
                      onDelete: () {
                        setState(() {
                          _selectedGender = 'All';
                          _currentPage = 1;
                        });
                        _loadVoters();
                      },
                    ),
                  if (_selectedAgeRange != 'All')
                    AppActiveFilterChip(
                      label: _selectedAgeRange,
                      prefix: '${AppTranslations.pick(lang, en: "Age", mr: "वय", hi: "उम्र")}: ',
                      lang: lang,
                      onDelete: () {
                        setState(() {
                          _selectedAgeRange = 'All';
                          _currentPage = 1;
                        });
                        _loadVoters();
                      },
                    ),
                  if (_friendsOnly)
                    AppActiveFilterChip(
                      label: AppTranslations.pick(lang, en: 'Friends Only', mr: 'फक्त मित्र', hi: 'केवल मित्र'),
                      lang: lang,
                      onDelete: () {
                        setState(() {
                          _friendsOnly = false;
                          _currentPage = 1;
                        });
                        _loadVoters();
                      },
                    ),
                  InkWell(
                    onTap: _clearAllFilters,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: Text(
                        AppTranslations.pick(
                          lang,
                          en: 'Clear all',
                          mr: 'सर्व काढा',
                          hi: 'सभी हटाएं',
                        ),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0284C7),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildVoterCard(VoterModel voter, String lang) {
    Color favourColor = const Color(0xFF64748B);
    Color favourBg = const Color(0xFFF1F5F9);

    switch (voter.favour?.toLowerCase()) {
      case 'favourable':
        favourColor = const Color(0xFF0284C7);
        favourBg = const Color(0xFFE0F2FE);
        break;
      case 'against':
        favourColor = const Color(0xFF475569);
        favourBg = const Color(0xFFF1F5F9);
        break;
      case 'neutral':
        favourColor = const Color(0xFF0284C7);
        favourBg = const Color(0xFFE0F2FE);
        break;
      case 'swing':
      case 'doubtful':
        favourColor = const Color(0xFF475569);
        favourBg = const Color(0xFFF1F5F9);
        break;
    }

    final displayName = voter.displayNameFor(lang);
    final ageStr = AppTranslations.formatDigits(voter.age, lang);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => VoterProfileScreen(voter: voter)),
          ).then((res) {
            if (res == true) _loadVoters(showLoading: false);
          });
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Row: Avatar, Names, Serial, Stance
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: const Color(0xFFE0F2FE),
                    child: Text(
                      displayName.isNotEmpty ? displayName.substring(0, 1) : 'V',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: AppTranslatedText(
                                displayName,
                                targetLanguage: lang,
                                isName: true,
                                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                              ),
                            ),
                            if (voter.isFriendRelative)
                              const Icon(Icons.star_rounded, size: 16, color: Color(0xFF0EA5E9)),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                'EPIC: ${AppTranslations.formatDigits(voter.epicNo, lang)}',
                                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                            ),
                            if (voter.serialNo != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE0F2FE),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  '#${AppTranslations.formatDigits(voter.serialNo, lang)}',
                                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: favourBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: favourColor.withOpacity(0.3)),
                    ),
                    child: Text(
                      voter.favourLabel(lang),
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: favourColor),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // Address & Booth info
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.location_on_outlined, size: 15, color: Colors.grey.shade500),
                  const SizedBox(width: 4),
                  Expanded(
                    child: AppTranslatedText(
                      '${voter.houseNo != null ? "#${voter.houseNo}, " : ""}${voter.address}',
                      targetLanguage: lang,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade700, height: 1.3),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 6),

              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.how_to_vote_outlined, size: 14, color: Colors.grey.shade500),
                      const SizedBox(width: 4),
                      Text(
                        AppTranslations.pick(lang, en: 'Booth: ', mr: 'बूथ: ', hi: 'बूथ: '),
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade600, fontWeight: FontWeight.w500),
                      ),
                      Flexible(
                        child: AppTranslatedText(
                          voter.booth,
                          targetLanguage: lang,
                          style: TextStyle(fontSize: 11, color: Colors.grey.shade600, fontWeight: FontWeight.w500),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  Text('•', style: TextStyle(color: Colors.grey.shade400)),
                  Text(
                    AppTranslations.pick(
                      lang,
                      en: 'Age: $ageStr Yrs (${voter.genderLabel(lang)})',
                      mr: 'वय: $ageStr वर्षे (${voter.genderLabel(lang)})',
                      hi: 'उम्र: $ageStr वर्ष (${voter.genderLabel(lang)})',
                    ),
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  ),
                ],
              ),

              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 8),

              // Action Buttons Row
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.print, size: 14, color: Color(0xFF0284C7)),
                    label: Text(
                      AppTranslations.pick(lang, en: 'Slip', mr: 'पावती', hi: 'पर्ची'),
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      side: const BorderSide(color: Color(0xFFBAE6FD)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => VoterSlipGenerator.printVoterSlip(voter, lang: lang),
                  ),
                  const SizedBox(width: 6),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.send_rounded, size: 13, color: Colors.white),
                    label: Text(
                      AppTranslations.pick(lang, en: 'WhatsApp', mr: 'व्हॉट्सअॅप', hi: 'व्हाट्सऐप'),
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0284C7),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      elevation: 0,
                    ),
                    onPressed: () => _shareSlipOnWhatsApp(voter, lang),
                  ),
                  if (voter.mobile != null && voter.mobile!.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    IconButton(
                      icon: const Icon(Icons.phone, size: 18, color: Color(0xFF0284C7)),
                      tooltip: AppTranslations.pick(lang, en: 'Call', mr: 'कॉल', hi: 'कॉल'),
                      onPressed: () => _callVoter(voter.mobile, lang),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(String lang) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Icon(Icons.person_search_outlined, size: 54, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          Text(
            AppTranslations.pick(
              lang,
              en: 'No voters found',
              mr: 'मतदार आढळले नाहीत',
              hi: 'कोई मतदाता नहीं मिला',
            ),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
          ),
          const SizedBox(height: 6),
          Text(
            AppTranslations.pick(
              lang,
              en: 'Please check the spelling of name, EPIC number or address and search again.',
              mr: 'कृपया नाव, ओळखपत्र क्र. किंवा पत्त्याची खात्री करून पुन्हा शोधा.',
              hi: 'कृपया नाम, EPIC नंबर या पते की जांच करें और पुनः खोजें।',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: Colors.grey.shade500),
          ),
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: () {
              _searchCtrl.clear();
              _addressFilterCtrl.clear();
              _houseNoFilterCtrl.clear();
              _casteFilterCtrl.clear();
              setState(() {
                _selectedBooth = 'All';
                _selectedFavour = 'All';
                _selectedGender = 'All';
                _selectedAgeRange = 'All';
                _friendsOnly = false;
                _currentPage = 1;
              });
              _loadVoters();
            },
            child: Text(
              AppTranslations.pick(lang, en: 'Show All Voters', mr: 'सर्व मतदार पहा', hi: 'सभी मतदाता देखें'),
            ),
          ),
        ],
      ),
    );
  }
}
