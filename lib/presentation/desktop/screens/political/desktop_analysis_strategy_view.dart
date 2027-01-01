import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/realtime_sync_service.dart';
import '../../../../core/services/ward_setup_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../data/repositories/analysis_strategy_repository.dart';
import '../../../providers/language_provider.dart';
import '../../../providers/tenant_provider.dart';
import '../../../screens/analysis_strategy/analysis_strategy_report_generator.dart';
import '../../../screens/analysis_strategy/analysis_strategy_screen.dart';
import '../../../widgets/app_dropdown.dart';
import '../../../widgets/app_required_fields_dialog.dart';

class DesktopAnalysisStrategyView extends ConsumerStatefulWidget {
  const DesktopAnalysisStrategyView({super.key});

  @override
  ConsumerState<DesktopAnalysisStrategyView> createState() =>
      _DesktopAnalysisStrategyViewState();
}

class _DesktopAnalysisStrategyViewState
    extends ConsumerState<DesktopAnalysisStrategyView>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const [
        'complaints',
        'personal_requests',
        'voters',
        'staff',
        'ward_provisions',
        'election_results',
      ];

  @override
  void onRealtimeSync() => _loadAreaOptions();
  String _activeTab = 'strategy'; // 'strategy' | 'analytical'
  String _selectedTone = 'Development'; // 'Development' | 'Grievance' | 'Campaign'

  final TextEditingController _searchController = TextEditingController();
  String _selectedComplaintArea = '';

  List<String> _voterAddresses = [];
  List<String> _complaintAreas = [];
  bool _loadingAreas = true;

  bool _isGenerating = false;
  int _loadingStep = 0;
  bool _reportGenerated = false;
  CompiledAreaReport? _compiledReport;
  String? _loadedTenantId;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadAreaOptions);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadAreaOptions() async {
    if (!mounted) return;
    setState(() => _loadingAreas = true);
    try {
      final lang = ref.read(desktopLanguageProvider);
      final options = await ref
          .read(analysisStrategyRepoProvider)
          .fetchAreaOptions(lang: lang);
      if (mounted) {
        setState(() {
          _voterAddresses = options.voterAddresses;
          _complaintAreas = options.complaintAreas;
          _loadingAreas = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingAreas = false);
    }
  }

  Future<void> _generateReport(String rawArea) async {
    final area = rawArea.trim();
    final lang = ref.read(desktopLanguageProvider);
    final ok = await validateAndShowRequiredPopup(
      context,
      lang: lang,
      fields: [
        RequiredFieldCheck(
          AppTranslations.pick(lang, en: 'Area Name', mr: 'परिसराचे नाव', hi: 'क्षेत्र का नाम'),
          area.isEmpty,
        ),
      ],
    );
    if (!ok) return;

    setState(() {
      _isGenerating = true;
      _reportGenerated = false;
      _loadingStep = 0;
    });

    try {
      final compiled = await ref
          .read(analysisStrategyRepoProvider)
          .compileAreaReport(
            area,
            onStep: (step) {
              if (mounted) setState(() => _loadingStep = step);
            },
          );

      if (mounted) {
        setState(() {
          _compiledReport = compiled;
          _reportGenerated = true;
          _isGenerating = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isGenerating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppTranslations.pick(
                lang,
                en: 'Failed to compile intelligence report.',
                mr: 'अहवाल तयार करण्यात त्रुटी आली.',
                hi: 'रिपोर्ट तैयार करने में त्रुटि हुई।',
              ),
            ),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    }
  }

  String _localizedToneLabel(String tone, String lang) {
    switch (tone) {
      case 'Grievance':
        return AppTranslations.pick(
          lang,
          en: 'Grievance',
          mr: 'तक्रार निवारण',
          hi: 'शिकायत निवारण',
        );
      case 'Campaign':
        return AppTranslations.pick(
          lang,
          en: 'Campaign',
          mr: 'निवडणूक प्रचार',
          hi: 'चुनाव अभियान',
        );
      case 'Development':
      default:
        return AppTranslations.pick(
          lang,
          en: 'Development',
          mr: 'विकास कामे',
          hi: 'विकास कार्य',
        );
    }
  }

  String _buildBriefText(AreaMetrics m, String lang) {
    final toneLabel = _localizedToneLabel(_selectedTone, lang);
    final solveRate = m.totalComplaints > 0
        ? ((m.solvedComplaints / m.totalComplaints) * 100).round()
        : 0;

    return AppTranslations.formatDigits(
      AppTranslations.pick(
        lang,
        en: '''${m.areaName} — Strategic Intelligence Brief ($toneLabel Focus):

1. Voter & Outreach Snapshot: ${m.totalVoters} registered voters (${m.supportersCount} marked supporters/family, ${m.staffCount} local karyakartas). Mobile number coverage is ${m.mobileReach}%.
2. Civic Grievances & Requests: ${m.solvedComplaints} of ${m.totalComplaints} complaints resolved ($solveRate% resolution rate; ${m.ongoingComplaints} ongoing, ${m.assignedComplaints} assigned). Personal requests: ${m.solvedRequests} of ${m.totalRequests} resolved.
3. Electoral & Development Context: Election winner recorded as ${m.winnerName} (margin: ${m.winningMargin}, total votes: ${m.totalElectionVotes}). ${m.requestedProvisionsCount} ward provision requests totaling Rs. ${m.provisionsAmount.toStringAsFixed(0)} and ${m.conductedEventsCount} local events recorded.''',
        mr: '''${m.areaName} — रणनीतिक विश्लेषण सारांश ($toneLabel दिशा):

1. मतदार व संपर्क स्थिती: एकूण ${m.totalVoters} मतदार (${m.supportersCount} समर्थक/कुटुंब नोंदी, ${m.staffCount} स्थानिक कार्यकर्ते). मोबाईल क्रमांक उपलब्धता ${m.mobileReach}% आहे.
2. नागरी तक्रारी व वैयक्तिक विनंत्या: एकूण ${m.totalComplaints} पैकी ${m.solvedComplaints} तक्रारी निकाली ($solveRate% निवारण; ${m.ongoingComplaints} प्रलंबित/सुरू, ${m.assignedComplaints} नियुक्त). वैयक्तिक विनंत्या: ${m.totalRequests} पैकी ${m.solvedRequests} पूर्ण.
3. निवडणूक व विकास संदर्भ: नोंदवलेले विजेते: ${m.winnerName} (मताधिक्य: ${m.winningMargin}, एकूण मतदान: ${m.totalElectionVotes}). ${m.requestedProvisionsCount} प्रभाग निधी मागण्या (एकूण ₹${m.provisionsAmount.toStringAsFixed(0)}) आणि ${m.conductedEventsCount} स्थानिक कार्यक्रम नोंदवले आहेत.''',
        hi: '''${m.areaName} — रणनीतिक विश्लेषण सारांश ($toneLabel फोकस):

1. मतदाता एवं संपर्क स्थिति: कुल ${m.totalVoters} मतदाता (${m.supportersCount} समर्थक/परिवार प्रविष्टियाँ, ${m.staffCount} स्थानीय कार्यकर्ता). मोबाइल नंबर कवरेज ${m.mobileReach}% है।
2. नागरिक शिकायतें एवं अनुरोध: कुल ${m.totalComplaints} में से ${m.solvedComplaints} शिकायतें हल ($solveRate% समाधान दर; ${m.ongoingComplaints} लंबित/जारी, ${m.assignedComplaints} सौंपी गईं). व्यक्तिगत अनुरोध: ${m.totalRequests} में से ${m.solvedRequests} हल।
3. चुनावी एवं विकास संदर्भ: दर्ज विजेता: ${m.winnerName} (अंतर: ${m.winningMargin}, कुल मत: ${m.totalElectionVotes}). ${m.requestedProvisionsCount} वार्ड निधि प्रावधान (कुल ₹${m.provisionsAmount.toStringAsFixed(0)}) और ${m.conductedEventsCount} कार्यक्रम दर्ज हैं।''',
      ),
      lang,
    );
  }

  void _copyForWhatsApp(AreaMetrics m, String brief, String lang) {
    final msg =
        '${m.areaName} - Area Intelligence Brief\n\n'
        'Total Voters: ${m.totalVoters}\n'
        'Karyakartas: ${m.staffCount}\n'
        'Supporters: ${m.supportersCount}\n'
        'Solved Complaints: ${m.solvedComplaints}/${m.totalComplaints}\n'
        'Winner: ${m.winnerName} (Margin: ${m.winningMargin})\n'
        'Provisions Requested: ${m.requestedProvisionsCount} (Rs. ${m.provisionsAmount.toStringAsFixed(0)})\n\n'
        '$brief';
    Clipboard.setData(ClipboardData(text: msg));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppTranslations.pick(
            lang,
            en: 'Report summary copied to clipboard for WhatsApp.',
            mr: 'माहिती क्लिपबोर्डवर कॉपी केली! WhatsApp वर पेस्ट करा.',
            hi: 'रिपोर्ट सारांश क्लिपबोर्ड पर कॉपी हो गया! WhatsApp में पेस्ट करें।',
          ),
        ),
        backgroundColor: const Color(0xFF0284C7),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(desktopLanguageProvider);
    final tenantId = ref.watch(tenantProvider).tenant?.id;

    // Reload area addresses automatically when active tenant changes
    if (tenantId != null && tenantId != _loadedTenantId) {
      _loadedTenantId = tenantId;
      Future.microtask(() {
        if (!mounted) return;
        setState(() {
          _reportGenerated = false;
          _compiledReport = null;
          _searchController.clear();
          _selectedComplaintArea = '';
        });
        _loadAreaOptions();
      });
    }

    final report = _compiledReport;
    final metrics = report?.metrics;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(28.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.brandPrimary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(
                          Icons.query_stats_rounded,
                          color: AppColors.brandPrimary,
                          size: 28,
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
                                en: 'Analysis Strategy',
                                mr: 'विश्लेषण व रणनीती',
                                hi: 'विश्लेषण और रणनीति',
                              ),
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: AppColors.slate900,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Area-level ward intelligence, voter demographics, and local campaign insights',
                                mr: 'प्रभाग परिसरनिहाय मतदार लोकसंख्याशास्त्र, तक्रारी आणि मोहीम विश्लेषण',
                                hi: 'क्षेत्र-वार मतदाता जनसांख्यिकी, शिकायतें और अभियान अंतर्दृष्टि',
                              ),
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.slate500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (reportGeneratedAndValid(metrics)) ...[
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    onPressed: () => setState(() {
                      _reportGenerated = false;
                      _compiledReport = null;
                    }),
                    icon: const Icon(Icons.search_rounded, size: 16),
                    label: Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Change Area',
                        mr: 'परिसर बदला',
                        hi: 'क्षेत्र बदलें',
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: () => _copyForWhatsApp(
                      metrics!,
                      _buildBriefText(metrics, lang),
                      lang,
                    ),
                    icon: const Icon(
                      Icons.share_rounded,
                      size: 16,
                      color: Color(0xFF0284C7),
                    ),
                    label: Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Share WhatsApp',
                        mr: 'WhatsApp शेअर',
                        hi: 'WhatsApp शेयर',
                      ),
                      style: const TextStyle(
                        color: Color(0xFF0284C7),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: const Color(0xFFF0F9FF),
                      side: const BorderSide(color: Color(0xFFBAE6FD)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: () {
                      AnalysisStrategyReportGenerator.generateAndPrintReport(
                        context: context,
                        reportData: metrics!,
                        generatedBrief: _buildBriefText(metrics, lang),
                        lang: lang,
                      );
                    },
                    icon: const Icon(
                      Icons.download_rounded,
                      size: 16,
                      color: Color(0xFF0284C7),
                    ),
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 24),

            // Tabs Selector (matching web AnalysisStrategy.tsx)
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.slate200),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildTabButton(
                    'strategy',
                    AppTranslations.pick(
                      lang,
                      en: 'Analysis Strategy',
                      mr: 'विश्लेषण धोरण',
                      hi: 'विश्लेषण रणनीति',
                    ),
                    Icons.track_changes_rounded,
                  ),
                  _buildTabButton(
                    'analytical',
                    AppTranslations.pick(
                      lang,
                      en: 'Analytical Info',
                      mr: 'विश्लेषणात्मक माहिती',
                      hi: 'विश्लेषणात्मक जानकारी',
                    ),
                    Icons.insights_rounded,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            if (_isGenerating)
              _buildLoadingPipeline(lang)
            else if (!_reportGenerated || metrics == null)
              _buildAreaSelectorCard(lang)
            else if (_activeTab == 'strategy')
              _buildStrategyReportView(report!, lang)
            else
              _buildAnalyticalDashboardView(report!, lang),
          ],
        ),
      ),
    );
  }

  bool reportGeneratedAndValid(AreaMetrics? metrics) =>
      _reportGenerated && !_isGenerating && metrics != null;

  Widget _buildAreaSelectorCard(String lang) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Container(
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.slate200),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppColors.brandPrimary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: AppColors.brandPrimary.withValues(alpha: 0.2),
                  ),
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  size: 32,
                  color: AppColors.brandPrimary,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                AppTranslations.pick(
                  lang,
                  en: 'Select or Search Area',
                  mr: 'परिसर निवडा किंवा शोधा',
                  hi: 'क्षेत्र चुनें या खोजें',
                ),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppColors.slate900,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                AppTranslations.pick(
                  lang,
                  en: 'Search any voter address from your database. The system will compile a real report for that area.',
                  mr: 'तुमच्या मतदार यादीतील पत्ता शोधा. प्रणाली त्या क्षेत्रातील मतदार, तक्रारी आणि विकासकामांचा थेट अहवाल तयार करेल.',
                  hi: 'अपने डेटाबेस से कोई भी मतदाता पता खोजें। सिस्टम उस क्षेत्र के लिए वास्तविक रिपोर्ट तैयार करेगा।',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: AppColors.slate500),
              ),
              const SizedBox(height: 12),
              if (_loadingAreas)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0F9FF),
                    borderRadius: BorderRadius.circular(100),
                    border: Border.all(color: const Color(0xFFBAE6FD)),
                  ),
                  child: Text(
                    AppTranslations.pick(
                      lang,
                      en: '${_voterAddresses.length} unique voter addresses available',
                      mr: '${_voterAddresses.length} अद्वितीय पत्ते उपलब्ध',
                      hi: '${_voterAddresses.length} अद्वितीय पते उपलब्ध',
                    ),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0369A1),
                    ),
                  ),
                ),
              const SizedBox(height: 24),

              // Searchable Voter Address Autocomplete
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  AppTranslations.pick(
                    lang,
                    en: 'Search Voter Address / Locality:',
                    mr: 'मतदार पत्ता / परिसर शोधा:',
                    hi: 'मतदाता पता / क्षेत्र खोजें:',
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.slate600,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Autocomplete<String>(
                optionsBuilder: (textEditingValue) {
                  final setup = ref.read(wardSetupProvider);
                  final allOptions = {
                    ...setup.wardAreas,
                    ...setup.wardNumbers,
                    ..._voterAddresses,
                  }.where((e) => e.trim().isNotEmpty).toList();
                  final q = textEditingValue.text.trim().toLowerCase();
                  if (q.isEmpty) return allOptions.take(25);
                  return allOptions
                      .where((a) => a.toLowerCase().contains(q))
                      .take(25);
                },
                onSelected: (selection) {
                  _searchController.text = selection;
                  setState(() => _selectedComplaintArea = '');
                },
                fieldViewBuilder:
                    (context, controller, focusNode, onFieldSubmitted) {
                  if (controller.text != _searchController.text &&
                      _searchController.text.isNotEmpty &&
                      controller.text.isEmpty) {
                    controller.text = _searchController.text;
                  }
                  return TextField(
                    controller: controller,
                    focusNode: focusNode,
                    onChanged: (val) {
                      _searchController.text = val;
                    },
                    onSubmitted: (_) => _generateReport(controller.text),
                    decoration: InputDecoration(
                      hintText: AppTranslations.pick(
                        lang,
                        en: 'Type area, society, or address name...',
                        mr: 'परिसर, सोसायटी किंवा पत्ता टाईप करा...',
                        hi: 'क्षेत्र, सोसायटी या पता लिखें...',
                      ),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: AppColors.slate400,
                      ),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppColors.slate200),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppColors.slate200),
                      ),
                    ),
                  );
                },
              ),

              if (_complaintAreas.isNotEmpty) ...[
                const SizedBox(height: 20),
                const Divider(color: AppColors.slate100),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    AppTranslations.pick(
                      lang,
                      en: 'Or select from complaint / request areas:',
                      mr: 'किंवा तक्रार / विनंती क्षेत्रातून निवडा:',
                      hi: 'या शिकायत / अनुरोध क्षेत्रों में से चुनें:',
                    ),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.slate500,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                AppDropdown<String>(
                  value: _selectedComplaintArea.isEmpty
                      ? null
                      : _selectedComplaintArea,
                  hint: AppTranslations.pick(
                    lang,
                    en: '-- Select Complaint / Request Area --',
                    mr: '-- तक्रार / विनंती परिसर निवडा --',
                    hi: '-- शिकायत / अनुरोध क्षेत्र चुनें --',
                  ),
                  height: 46,
                  width: double.infinity,
                  prefixIcon: const Icon(
                    Icons.location_on_outlined,
                    size: 18,
                    color: AppColors.slate400,
                  ),
                  backgroundColor: Colors.white,
                  borderColor: AppColors.slate200,
                  items: _complaintAreas
                      .map(
                        (a) => DropdownMenuItem<String>(
                          value: a,
                          child: Text(a, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedComplaintArea = val;
                        _searchController.text = val;
                      });
                    }
                  },
                ),
              ],

              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: () {
                    final target = _searchController.text.trim().isNotEmpty
                        ? _searchController.text.trim()
                        : _selectedComplaintArea;
                    _generateReport(target);
                  },
                  icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: Text(
                    AppTranslations.pick(
                      lang,
                      en: 'Generate Intelligence Report',
                      mr: 'विश्लेषण अहवाल तयार करा',
                      hi: 'इंटेलिजेंस रिपोर्ट तैयार करें',
                    ),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.brandPrimary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingPipeline(String lang) {
    final steps = [
      AppTranslations.pick(
        lang,
        en: 'Fetching voters matching area...',
        mr: 'परिसरातील मतदार माहिती संकलित करत आहे...',
        hi: 'क्षेत्र के मतदाता डेटा एकत्र किया जा रहा है...',
      ),
      AppTranslations.pick(
        lang,
        en: 'Analyzing staff, complaints & personal requests...',
        mr: 'कार्यकर्ते, तक्रारी आणि वैयक्तिक विनंत्या तपासत आहे...',
        hi: 'कार्यकर्ता, शिकायतें और व्यक्तिगत अनुरोधों का विश्लेषण...',
      ),
      AppTranslations.pick(
        lang,
        en: 'Checking events, provisions & election results...',
        mr: 'कार्यक्रम, निधी मागण्या आणि निवडणूक निकाल तपासत आहे...',
        hi: 'कार्यक्रम, प्रावधान और चुनाव परिणाम की जाँच...',
      ),
      AppTranslations.pick(
        lang,
        en: 'Scanning media & newspaper mentions...',
        mr: 'वृत्तपत्र प्रसिद्धी नोंदी तपासत आहे...',
        hi: 'मीडिया और समाचार उल्लेख स्कैन हो रहे हैं...',
      ),
      AppTranslations.pick(
        lang,
        en: 'Compiling final area report...',
        mr: 'अंतिम अहवाल तयार करत आहे...',
        hi: 'अंतिम रिपोर्ट तैयार हो रही है...',
      ),
    ];

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Container(
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.slate200),
          ),
          child: Column(
            children: [
              const CircularProgressIndicator(color: AppColors.brandPrimary),
              const SizedBox(height: 18),
              Text(
                AppTranslations.pick(
                  lang,
                  en: 'Compiling Local Intelligence',
                  mr: 'क्षेत्रीय माहिती संकलित करत आहे',
                  hi: 'स्थानीय जानकारी संकलित की जा रही है',
                ),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.slate900,
                ),
              ),
              const SizedBox(height: 18),
              ...List.generate(steps.length, (index) {
                final done = _loadingStep > index;
                final active = _loadingStep == index;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        done
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_checked_rounded,
                        size: 16,
                        color: done
                            ? const Color(0xFF0284C7)
                            : (active
                                ? AppColors.brandPrimary
                                : AppColors.slate300),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          steps[index],
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight:
                                active ? FontWeight.bold : FontWeight.w500,
                            color: active
                                ? AppColors.brandPrimary
                                : AppColors.slate600,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStrategyReportView(CompiledAreaReport report, String lang) {
    final m = report.metrics;
    final briefText = _buildBriefText(m, lang);
    final supporterDensity = m.totalVoters > 0
        ? ((m.supportersCount / m.totalVoters) * 100).round()
        : 0;
    final totalV = m.totalVoters > 0 ? m.totalVoters : 1;
    final age1Pct = m.totalVoters > 0 ? ((m.age18_35 / totalV) * 100).round() : 0;
    final age2Pct = m.totalVoters > 0 ? ((m.age36_60 / totalV) * 100).round() : 0;
    final age3Pct = m.totalVoters > 0 ? ((m.age61Plus / totalV) * 100).round() : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildAreaBanner(m, lang),
        const SizedBox(height: 20),

        // SECTION 1: EXECUTIVE KPI SUMMARY GRID (matching AnalysisStrategy.tsx)
        Row(
          children: [
            Expanded(
              child: _buildMetricCard(
                AppTranslations.pick(lang, en: 'Total Voters', mr: 'एकूण मतदार', hi: 'कुल मतदाता'),
                AppTranslations.formatDigits('${m.totalVoters}', lang),
                Icons.how_to_reg_rounded,
                AppColors.brandPrimary,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildMetricCard(
                AppTranslations.pick(lang, en: 'Local Staff', mr: 'स्थानिक कार्यकर्ते', hi: 'स्थानीय कार्यकर्ता'),
                AppTranslations.formatDigits('${m.staffCount}', lang),
                Icons.business_rounded,
                AppColors.brand500,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildMetricCard(
                AppTranslations.pick(lang, en: 'Supporters', mr: 'समर्थक', hi: 'समर्थक'),
                AppTranslations.formatDigits('${m.supportersCount}', lang),
                Icons.check_circle_rounded,
                const Color(0xFF0284C7),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildMetricCard(
                AppTranslations.pick(lang, en: 'Supporter Density', mr: 'समर्थक प्रमाण', hi: 'समर्थक घनत्व'),
                AppTranslations.formatDigits('$supporterDensity%', lang),
                Icons.trending_up_rounded,
                const Color(0xFF0284C7),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // SECTION 2: DEMOGRAPHICS + CASTE DISTRIBUTION
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 2,
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.analytics_outlined, size: 18, color: AppColors.brandPrimary),
                        const SizedBox(width: 8),
                        Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Voter Demographics',
                            mr: 'मतदार लोकसंख्याशास्त्र',
                            hi: 'मतदाता जनसांख्यिकी',
                          ),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.slate800),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildDemographicBar(
                                '${AppTranslations.pick(lang, en: 'Youth (18-35)', mr: 'तरुण (१८-३५)', hi: 'युवा (18-35)')} (${m.age18_35})',
                                age1Pct,
                                const Color(0xFF0284C7),
                                lang,
                              ),
                              const SizedBox(height: 12),
                              _buildDemographicBar(
                                '${AppTranslations.pick(lang, en: 'Middle Aged (36-60)', mr: 'मध्यमवयीन (३६-६०)', hi: 'मध्यम आयु (36-60)')} (${m.age36_60})',
                                age2Pct,
                                const Color(0xFFF59E0B),
                                lang,
                              ),
                              const SizedBox(height: 12),
                              _buildDemographicBar(
                                '${AppTranslations.pick(lang, en: 'Seniors (60+)', mr: 'ज्येष्ठ (६०+)', hi: 'वरिष्ठ (60+)')} (${m.age61Plus})',
                                age3Pct,
                                const Color(0xFFEF4444),
                                lang,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 24),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSummaryRow(AppTranslations.getGender('Male', lang), '${m.genderMale}'),
                              _buildSummaryRow(AppTranslations.getGender('Female', lang), '${m.genderFemale}'),
                              _buildSummaryRow(AppTranslations.getGender('Other', lang), '${m.genderOther}'),
                              const Divider(color: AppColors.slate100, height: 18),
                              _buildSummaryRow(
                                AppTranslations.pick(lang, en: 'Mobile Reach', mr: 'मोबाईल संपर्क', hi: 'मोबाइल पहुंच'),
                                '${m.mobileReach}%',
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Caste Distributions',
                        mr: 'जातनिहाय वर्गवारी',
                        hi: 'जाति वितरण',
                      ),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.slate800),
                    ),
                    const SizedBox(height: 12),
                    if (m.casteDistribution.isEmpty)
                      Text(
                        AppTranslations.pick(
                          lang,
                          en: 'No caste data recorded in this area.',
                          mr: 'या परिसरात जात नोंद उपलब्ध नाही.',
                          hi: 'इस क्षेत्र में जाति डेटा दर्ज नहीं है।',
                        ),
                        style: const TextStyle(fontSize: 13, color: AppColors.slate500),
                      )
                    else
                      ...m.casteDistribution.entries.take(8).map(
                            (e) => _buildSummaryRow(e.key, '${e.value}'),
                          ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // SECTION 3: CIVIC COMPLAINTS & PERSONAL REQUESTS
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded, size: 18, color: Color(0xFF475569)),
                        const SizedBox(width: 8),
                        Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Civic Problems & Complaints',
                            mr: 'नागरी समस्या व तक्रारी',
                            hi: 'नागरिक समस्याएं और शिकायतें',
                          ),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.slate800),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        _buildMiniStatTile(
                          AppTranslations.pick(lang, en: 'Solved', mr: 'सोडवलेल्या', hi: 'हल'),
                          '${m.solvedComplaints}',
                          const Color(0xFF0284C7),
                          const Color(0xFFF0F9FF),
                        ),
                        const SizedBox(width: 10),
                        _buildMiniStatTile(
                          AppTranslations.pick(lang, en: 'Ongoing', mr: 'सुरू', hi: 'जारी'),
                          '${m.ongoingComplaints}',
                          const Color(0xFF475569),
                          const Color(0xFFF8FAFC),
                        ),
                        const SizedBox(width: 10),
                        _buildMiniStatTile(
                          AppTranslations.pick(lang, en: 'Assigned', mr: 'नियुक्त', hi: 'नियुक्त'),
                          '${m.assignedComplaints}',
                          const Color(0xFF0284C7),
                          const Color(0xFFF0F9FF),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${AppTranslations.pick(lang, en: 'Total Complaints Received', mr: 'एकूण प्राप्त तक्रारी', hi: 'कुल प्राप्त शिकायतें')}: ${m.totalComplaints}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.slate500),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.description_outlined, size: 18, color: AppColors.brandPrimary),
                        const SizedBox(width: 8),
                        Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Personal Requests',
                            mr: 'वैयक्तिक स्वरूपाची कामे',
                            hi: 'व्यक्तिगत अनुरोध',
                          ),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.slate800),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        _buildMiniStatTile(
                          AppTranslations.pick(lang, en: 'Completed', mr: 'पूर्ण', hi: 'पूर्ण'),
                          '${m.solvedRequests}',
                          const Color(0xFF0284C7),
                          const Color(0xFFF0F9FF),
                        ),
                        const SizedBox(width: 10),
                        _buildMiniStatTile(
                          AppTranslations.pick(lang, en: 'Pending', mr: 'प्रलंबित', hi: 'लंबित'),
                          '${m.pendingRequests}',
                          const Color(0xFF475569),
                          const Color(0xFFF1F5F9),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${AppTranslations.pick(lang, en: 'Total Requests', mr: 'एकूण विनंत्या', hi: 'कुल अनुरोध')}: ${m.totalRequests}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.slate500),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // SECTION 4 & 5: PAST ELECTION RESULTS + MUNICIPAL DEVELOPMENT WORKS
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _buildSummaryCard(
                title: AppTranslations.pick(lang, en: 'Past Election Results', mr: 'मागील निवडणूक निकाल', hi: 'पिछले चुनाव परिणाम'),
                icon: Icons.how_to_vote_rounded,
                rows: {
                  AppTranslations.pick(lang, en: 'Total Votes', mr: 'एकूण मतदान', hi: 'कुल मत'):
                      '${m.totalElectionVotes}',
                  AppTranslations.pick(lang, en: 'Winner', mr: 'विजेता', hi: 'विजेता'):
                      m.winnerName,
                  AppTranslations.pick(lang, en: 'Winning Margin', mr: 'मताधिक्य', hi: 'जीत का अंतर'):
                      '+ ${m.winningMargin}',
                  ...m.partyPerformance.map((k, v) => MapEntry(k, '$v')),
                },
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: _buildSummaryCard(
                title: AppTranslations.pick(lang, en: 'Municipal Development Works', mr: 'महानगरपालिका विकासकामे', hi: 'नगर निगम विकास कार्य'),
                icon: Icons.currency_rupee_rounded,
                rows: {
                  AppTranslations.pick(lang, en: 'Proposed Provisions', mr: 'सुचवलेली विकासकामे', hi: 'प्रस्तावित प्रावधान'):
                      '${m.requestedProvisionsCount}',
                  AppTranslations.pick(lang, en: 'Provisions Value', mr: 'अंदाजे रक्कम', hi: 'प्रावधान राशि'):
                      'Rs. ${m.provisionsAmount.toStringAsFixed(0)}',
                  AppTranslations.pick(lang, en: 'Events Hosted', mr: 'आयोजित कार्यक्रम', hi: 'आयोजित कार्यक्रम'):
                      '${m.conductedEventsCount} (Avg RSVP: ${m.avgRsvpAttendance})',
                  AppTranslations.pick(lang, en: 'News Mentions (+ / -)', mr: 'बातम्या (+ / -)', hi: 'समाचार (+ / -)'):
                      '${m.positiveArticlesCount} / ${m.negativeArticlesCount}',
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // SECTION 6: EVENTS & MEDIA MENTIONS LISTS
        if (report.areaEvents.isNotEmpty || report.areaArticles.isNotEmpty) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildSummaryCard(
                  title: AppTranslations.pick(lang, en: 'Events Hosted in Area', mr: 'परिसरातील कार्यक्रम', hi: 'क्षेत्र के कार्यक्रम'),
                  icon: Icons.calendar_today_rounded,
                  rows: report.areaEvents.isEmpty
                      ? {AppTranslations.pick(lang, en: 'Status', mr: 'स्थिती', hi: 'स्थिति'): AppTranslations.pick(lang, en: 'No events recorded', mr: 'नोंद नाही', hi: 'कोई कार्यक्रम नहीं')}
                      : {
                          for (final evt in report.areaEvents.take(5))
                            (evt['event_date']?.toString() ?? '-'): (evt['title']?.toString() ?? 'Event'),
                        },
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: _buildSummaryCard(
                  title: AppTranslations.pick(lang, en: 'Media Mentions', mr: 'प्रसिद्धी नोंदी', hi: 'मीडिया उल्लेख'),
                  icon: Icons.newspaper_rounded,
                  rows: report.areaArticles.isEmpty
                      ? {AppTranslations.pick(lang, en: 'Status', mr: 'स्थिती', hi: 'स्थिति'): AppTranslations.pick(lang, en: 'No media mentions', mr: 'नोंद नाही', hi: 'कोई मीडिया उल्लेख नहीं')}
                      : {
                          for (final art in report.areaArticles.take(5))
                            (art['date']?.toString() ?? '-'): (art['title']?.toString() ?? 'Article'),
                        },
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
        ],

        // SECTION 7: AI STRATEGIC VISIT BRIEFING
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.slate200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const Icon(Icons.auto_awesome_rounded, color: AppColors.brandPrimary, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Area Strategic Intelligence Brief',
                              mr: 'परिसर रणनीतिक विश्लेषण सारांश',
                              hi: 'क्षेत्र रणनीतिक विश्लेषण सारांश',
                            ),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.slate800),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SegmentedButton<String>(
                    segments: [
                      ButtonSegment(value: 'Development', label: Text(AppTranslations.pick(lang, en: 'Dev', mr: 'विकास', hi: 'विकास'))),
                      ButtonSegment(value: 'Grievance', label: Text(AppTranslations.pick(lang, en: 'Grievance', mr: 'तक्रार', hi: 'शिकायत'))),
                      ButtonSegment(value: 'Campaign', label: Text(AppTranslations.pick(lang, en: 'Campaign', mr: 'प्रचार', hi: 'अभियान'))),
                    ],
                    selected: {_selectedTone},
                    onSelectionChanged: (s) => setState(() => _selectedTone = s.first),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: Text(
                  briefText,
                  style: const TextStyle(fontSize: 14, height: 1.65, color: AppColors.slate800),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: AppColors.slate600),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.slate900),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniStatTile(String label, String count, Color fg, Color bg) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: fg.withValues(alpha: 0.25)),
        ),
        child: Column(
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: fg),
            ),
            const SizedBox(height: 4),
            Text(
              count,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: fg),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAnalyticalDashboardView(CompiledAreaReport report, String lang) {
    final m = report.metrics;
    final totalV = m.totalVoters > 0 ? m.totalVoters : 1;
    final malePct = m.totalVoters > 0 ? ((m.genderMale / totalV) * 100).round() : 0;
    final femalePct =
        m.totalVoters > 0 ? ((m.genderFemale / totalV) * 100).round() : 0;
    final otherPct = m.totalVoters > 0 ? ((m.genderOther / totalV) * 100).round() : 0;

    final age1Pct = m.totalVoters > 0 ? ((m.age18_35 / totalV) * 100).round() : 0;
    final age2Pct = m.totalVoters > 0 ? ((m.age36_60 / totalV) * 100).round() : 0;
    final age3Pct = m.totalVoters > 0 ? ((m.age61Plus / totalV) * 100).round() : 0;

    final categories = report.complaintCategories;
    final totalCatCount = categories.values.fold<int>(0, (s, v) => s + v);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildAreaBanner(m, lang),
        const SizedBox(height: 20),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Voter Gender & Age Demographics',
                        mr: 'मतदार लिंग व वयोगट वर्गवारी',
                        hi: 'मतदाता लिंग और आयु जनसांख्यिकी',
                      ),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: AppColors.slate800,
                      ),
                    ),
                    const SizedBox(height: 18),
                    _buildDemographicBar(
                      '${AppTranslations.getGender('Male', lang)} (${m.genderMale})',
                      malePct,
                      AppColors.brand600,
                      lang,
                    ),
                    const SizedBox(height: 12),
                    _buildDemographicBar(
                      '${AppTranslations.getGender('Female', lang)} (${m.genderFemale})',
                      femalePct,
                      const Color(0xFFEC4899),
                      lang,
                    ),
                    const SizedBox(height: 12),
                    _buildDemographicBar(
                      '${AppTranslations.getGender('Other', lang)} (${m.genderOther})',
                      otherPct,
                      const Color(0xFFF59E0B),
                      lang,
                    ),
                    const SizedBox(height: 18),
                    const Divider(color: AppColors.slate100),
                    const SizedBox(height: 14),
                    _buildDemographicBar(
                      '18–35 (${m.age18_35})',
                      age1Pct,
                      const Color(0xFF0284C7),
                      lang,
                    ),
                    const SizedBox(height: 12),
                    _buildDemographicBar(
                      '36–60 (${m.age36_60})',
                      age2Pct,
                      const Color(0xFFF59E0B),
                      lang,
                    ),
                    const SizedBox(height: 12),
                    _buildDemographicBar(
                      '61+ (${m.age61Plus})',
                      age3Pct,
                      const Color(0xFFEF4444),
                      lang,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Key Ward Grievances Distribution',
                        mr: 'परिसरातील तक्रारींचे वर्गीकरण',
                        hi: 'क्षेत्र की शिकायतों का वितरण',
                      ),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: AppColors.slate800,
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (categories.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          AppTranslations.pick(
                            lang,
                            en: 'No complaints recorded for this area.',
                            mr: 'या परिसरासाठी कोणतीही तक्रार नोंदवलेली नाही.',
                            hi: 'इस क्षेत्र के लिए कोई शिकायत दर्ज नहीं है।',
                          ),
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.slate500,
                          ),
                        ),
                      )
                    else
                      ...categories.entries.toList().asMap().entries.map((idxEntry) {
                        final idx = idxEntry.key;
                        final entry = idxEntry.value;
                        final pct = totalCatCount > 0
                            ? ((entry.value / totalCatCount) * 100).round()
                            : 0;
                        const palette = [
                          Color(0xFFEF4444),
                          Color(0xFFF59E0B),
                          Color(0xFF0284C7),
                          Color(0xFF10B981),
                        ];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _buildDemographicBar(
                            '${entry.key} (${entry.value})',
                            pct,
                            palette[idx % palette.length],
                            lang,
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAreaBanner(AreaMetrics m, String lang) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Row(
        children: [
          const Icon(Icons.location_on_rounded, color: AppColors.brandPrimary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              m.areaName,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: AppColors.slate900,
              ),
            ),
          ),
          Text(
            AppTranslations.pick(
              lang,
              en: 'Live Database Report',
              mr: 'थेट डेटाबेस अहवाल',
              hi: 'लाइव डेटाबेस रिपोर्ट',
            ),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0369A1),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard({
    required String title,
    required IconData icon,
    required Map<String, String> rows,
  }) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: AppColors.brandPrimary),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: AppColors.slate800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...rows.entries.map(
            (e) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    e.key,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.slate500,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      e.value,
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: AppColors.slate900,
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
  }

  Widget _buildMetricCard(
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.slate500,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppColors.slate900,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDemographicBar(
    String label,
    int percentage,
    Color color,
    String lang,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.slate700,
                ),
              ),
            ),
            Text(
              AppTranslations.formatDigits('$percentage%', lang),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: (percentage / 100).clamp(0.0, 1.0),
          backgroundColor: AppColors.slate100,
          valueColor: AlwaysStoppedAnimation(color),
          minHeight: 8,
          borderRadius: BorderRadius.circular(4),
        ),
      ],
    );
  }

  Widget _buildTabButton(String key, String label, IconData icon) {
    final isSelected = _activeTab == key;
    return InkWell(
      onTap: () => setState(() => _activeTab = key),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.brandPrimary.withValues(alpha: 0.1)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? AppColors.brandPrimary : AppColors.slate500,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? AppColors.brandPrimary : AppColors.slate600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
