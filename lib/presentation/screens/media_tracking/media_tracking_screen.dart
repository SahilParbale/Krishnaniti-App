import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/models/media_tracking_model.dart';
import '../../../data/models/social_post_model.dart'; // for IntFormatting
import '../../../data/repositories/media_tracking_repository.dart';
import '../../../core/localization/app_translations.dart';
import '../../../core/services/translation_service.dart';
import '../../providers/language_provider.dart';
import '../../navigation/app_drawer.dart';
import '../../widgets/app_pdf_button.dart';
import 'media_tracking_detail_screen.dart';
import 'media_tracking_report_generator.dart';

class MediaTrackingScreen extends ConsumerStatefulWidget {
  const MediaTrackingScreen({super.key});

  @override
  ConsumerState<MediaTrackingScreen> createState() =>
      _MediaTrackingScreenState();
}

class _MediaTrackingScreenState extends ConsumerState<MediaTrackingScreen> {
  final TextEditingController _searchCtrl = TextEditingController();

  String _selectedProfileId = 'all';
  String _activeSentiment = 'all'; // 'all' | 'positive' | 'negative'
  String _viewMode = 'stream'; // 'stream' | 'table'
  bool _showTelemetry = false;
  bool _isScanning = false;

  bool _isLoading = true;
  List<MediaTrackingArticleModel> _allArticles = [];
  List<TrackingProfileModel> _profiles = [];
  List<TelemetryLogEntry> _telemetryLogs = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final repo = ref.read(mediaTrackingRepoProvider);
    final articles = await repo.getArticles();
    final profiles = await repo.getProfiles();
    final logs = await repo.getTelemetryLogs();

    if (mounted) {
      setState(() {
        _allArticles = articles;
        _profiles = profiles;
        _telemetryLogs = logs;
        _isLoading = false;
      });
    }
  }

  Future<void> _simulateScanning() async {
    final lang = ref.read(appLanguageProvider);
    setState(() => _isScanning = true);
    await Future.delayed(const Duration(milliseconds: 900));
    if (mounted) {
      setState(() => _isScanning = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppTranslations.pick(
              lang,
              en: 'Media portals scan completed! Feeds updated.',
              mr: 'मीडिया पोर्टल्स स्कॅन पूर्ण झाले! फीड अद्यतनित केले.',
              hi: 'मीडिया पोर्टल स्कैन पूरा हुआ! फ़ीड अपडेट हो गए।',
            ),
          ),
          backgroundColor: const Color(0xFF0284C7),
        ),
      );
    }
  }

  List<MediaTrackingArticleModel> get _filteredArticles {
    final query = _searchCtrl.text.trim().toLowerCase();

    return _allArticles.where((a) {
      // Profile Filter
      if (_selectedProfileId != 'all') {
        final profile = _profiles.firstWhere((p) => p.id == _selectedProfileId,
            orElse: () => _profiles.first);
        if (profile.query.isNotEmpty) {
          final pq = profile.query.toLowerCase();
          final matchesProfile =
              a.personTracked.toLowerCase().contains(pq) ||
                  a.title.toLowerCase().contains(pq);
          if (!matchesProfile) return false;
        }
      }

      // Sentiment Filter
      if (_activeSentiment == 'positive' && !a.isPositive) return false;
      if (_activeSentiment == 'negative' && !a.isNegative) return false;

      // Search Query
      if (query.isNotEmpty) {
        final titleEnMatch = a.title.toLowerCase().contains(query);
        final titleMrMatch = a.titleMarathi.toLowerCase().contains(query);
        final sourceMatch = a.source.toLowerCase().contains(query);
        final summaryEnMatch = a.summary.toLowerCase().contains(query);
        final summaryMrMatch = a.summaryMarathi.toLowerCase().contains(query);
        final personMatch = a.personTracked.toLowerCase().contains(query);
        final keywordMatch = a.keywords.any((k) => k.toLowerCase().contains(query));

        if (!titleEnMatch &&
            !titleMrMatch &&
            !sourceMatch &&
            !summaryEnMatch &&
            !summaryMrMatch &&
            !personMatch &&
            !keywordMatch) {
          return false;
        }
      }

      return true;
    }).toList();
  }

  void _showHelpGuide() {
    final lang = ref.read(appLanguageProvider);
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.help_outline_rounded, color: Color(0xFF0284C7)),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  AppTranslations.pick(
                    lang,
                    en: 'Media Tracking Guide',
                    mr: 'माध्यम ट्रॅकिंग मार्गदर्शक',
                    hi: 'मीडिया ट्रैकिंग मार्गदर्शिका',
                  ),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  AppTranslations.pick(
                    lang,
                    en: 'Media Tracking & Online Portal Monitoring Guide',
                    mr: 'माध्यम ट्रॅकिंग आणि ऑनलाइन पोर्टल निरीक्षण मार्गदर्शक',
                    hi: 'मीडिया ट्रैकिंग व ऑनलाइन पोर्टल निगरानी मार्गदर्शिका',
                  ),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: Color(0xFF0284C7)),
                ),
                const SizedBox(height: 10),
                _GuideStep(
                  number: AppTranslations.formatDigits('1', lang),
                  title: AppTranslations.pick(
                    lang,
                    en: 'Search & Profiles',
                    mr: 'शोध आणि प्रोफाईल',
                    hi: 'खोज व प्रोफाइल',
                  ),
                  desc: AppTranslations.pick(
                    lang,
                    en: 'Track news mentions of the Nagarsevak, opposition leaders, or Prabhag 12 development works across regional portals.',
                    mr: 'नगरसेवक, विरोधी नेते किंवा प्रभाग १२ च्या विकासकामांचे प्रादेशिक पोर्टल्सवरील बातम्यांचे उल्लेख ट्रॅक करा.',
                    hi: 'नगरसेवक, विपक्षी नेताओं या वार्ड १२ के विकास कार्यों के क्षेत्रीय पोर्टल समाचार उल्लेख ट्रैक करें।',
                  ),
                ),
                _GuideStep(
                  number: AppTranslations.formatDigits('2', lang),
                  title: AppTranslations.pick(
                    lang,
                    en: 'Telemetry Logs',
                    mr: 'टेलिमेट्री लॉग्स',
                    hi: 'टेलीमेट्री लॉग',
                  ),
                  desc: AppTranslations.pick(
                    lang,
                    en: 'Tap the terminal icon to inspect real-time RSS crawlers scanning Sakal, ABP Majha, TV9, Lokmat, and Twitter.',
                    mr: 'सकाळ, एबीपी माझा, टीव्ही९, लोकमत आणि ट्विटर स्कॅन करणारे रिअल-टाइम लॉग्स पाहण्यासाठी टर्मिनल आयकॉनवर टॅप करा.',
                    hi: 'सकाल, एबीपी माझा, टीवी9, लोकमत व ट्विटर स्कैन करने वाले रीयल-टाइम लॉग देखने के लिए टर्मिनल आइकन टैप करें।',
                  ),
                ),
                _GuideStep(
                  number: AppTranslations.formatDigits('3', lang),
                  title: AppTranslations.pick(
                    lang,
                    en: 'Save to Newspaper Clippings',
                    mr: 'वृत्तपत्र कात्रणांमध्ये जतन करा',
                    hi: 'समाचार कतरन में सहेजें',
                  ),
                  desc: AppTranslations.pick(
                    lang,
                    en: 'One-click export allows any online digital story to be archived directly into your official Newspaper Clippings register.',
                    mr: 'एका क्लिकमध्ये कोणतीही ऑनलाइन बातमी अधिकृत वृत्तपत्र कात्रण नोंदवहीत संग्रहित करा.',
                    hi: 'एक क्लिक से किसी भी ऑनलाइन समाचार को सीधे अपने आधिकारिक समाचार पत्र कतरन रजिस्टर में सहेजें।',
                  ),
                ),
                _GuideStep(
                  number: AppTranslations.formatDigits('4', lang),
                  title: AppTranslations.pick(
                    lang,
                    en: 'PDF Audit Reports',
                    mr: 'पीडीएफ ऑडिट अहवाल',
                    hi: 'पीडीएफ ऑडिट रिपोर्ट',
                  ),
                  desc: AppTranslations.pick(
                    lang,
                    en: 'Download official landscape A4 reports summarizing sentiment share and estimated digital media reach.',
                    mr: 'भावनात्मक प्रमाण आणि अंदाजे डिजिटल पोहोच दर्शवणारे अधिकृत पीडीएफ अहवाल डाउनलोड करा.',
                    hi: 'भावना अनुपात व अनुमानित डिजिटल मीडिया पहुंच दर्शाने वाली आधिकारिक पीडीएफ रिपोर्ट डाउनलोड करें।',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                AppTranslations.pick(
                  lang,
                  en: 'Got it',
                  mr: 'समजले',
                  hi: 'समझ गया',
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final filtered = _filteredArticles;
    final totalCount = _allArticles.length;
    final positiveCount = _allArticles.where((a) => a.isPositive).length;
    final negativeCount = _allArticles.where((a) => a.isNegative).length;
    final positiveRatio =
        totalCount > 0 ? (positiveCount / totalCount) * 100 : 0.0;
    final totalReach =
        _allArticles.fold<int>(0, (acc, a) => acc + a.reachEstimate);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0xFF0284C7),
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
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
                mr: 'मेनू उघडा',
                hi: 'मेनू खोलें',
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
                AppTranslations.getNavTitle('media_tracking', lang),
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
                    ? 'टीव्ही चॅनेल्स आणि डिजिटल वृत्त ट्रॅकिंग'
                    : (lang == 'hi'
                        ? 'टीवी चैनल और डिजिटल समाचार ट्रैकिंग'
                        : 'TV channels & digital news tracking'),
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
        drawer: const NagarsevakAppDrawer(),
        body: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: Color(0xFF0284C7)))
            : RefreshIndicator(
                onRefresh: _loadData,
                color: const Color(0xFF0284C7),
                child: ListView(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 14),
                  children: [
                    // 1) SEARCH & SCANNER BAR
                    _buildSearchBar(lang),
                    const SizedBox(height: 12),

                    // 2) QUICK PROFILES CHIPS
                    _buildProfilesCarousel(lang),
                    const SizedBox(height: 14),

                    // 3) 4 EXECUTIVE SUMMARY KPI CARDS
                    _buildKpiGrid(
                      total: totalCount,
                      positive: positiveCount,
                      negative: negativeCount,
                      ratio: positiveRatio,
                      reach: totalReach,
                      lang: lang,
                    ),
                    const SizedBox(height: 14),

                    // 4) TELEMETRY TERMINAL LOGS (Collapsible)
                    if (_showTelemetry) ...[
                      _buildTelemetryTerminal(lang),
                      const SizedBox(height: 14),
                    ],

                    // 5) SENTIMENT FILTER TABS
                    _buildSentimentTabs(
                      total: totalCount,
                      positive: positiveCount,
                      negative: negativeCount,
                      lang: lang,
                    ),
                    const SizedBox(height: 12),

                    // 6) RESULTS COUNT
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            lang == 'mr'
                                ? 'एकूण ${AppTranslations.formatDigits(totalCount, lang)} पैकी ${AppTranslations.formatDigits(filtered.length, lang)} बातम्या दाखवत आहे'
                                : (lang == 'hi'
                                    ? 'कुल ${AppTranslations.formatDigits(totalCount, lang)} में से ${AppTranslations.formatDigits(filtered.length, lang)} समाचार दिखाए जा रहे हैं'
                                    : 'Showing ${filtered.length} of $totalCount news mentions'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            if (_searchCtrl.text.isNotEmpty)
                              InkWell(
                                onTap: () {
                                  _searchCtrl.clear();
                                  setState(() {});
                                },
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: Row(
                                    children: [
                                      Text(
                                        lang == 'mr' ? 'साफ करा' : (lang == 'hi' ? 'साफ़ करें' : 'Clear'),
                                        style: const TextStyle(
                                            fontSize: 11,
                                            color: Color(0xFF0284C7),
                                            fontWeight: FontWeight.bold),
                                      ),
                                      const SizedBox(width: 4),
                                      const Icon(Icons.close,
                                          size: 14, color: Color(0xFF0284C7)),
                                    ],
                                  ),
                                ),
                              ),
                            IconButton(
                              icon: Icon(
                                _viewMode == 'stream'
                                    ? Icons.table_chart_outlined
                                    : Icons.view_stream_rounded,
                                color: const Color(0xFF0284C7),
                                size: 20,
                              ),
                              tooltip: _viewMode == 'stream'
                                  ? AppTranslations.pick(
                                      lang,
                                      en: 'Switch to Table',
                                      mr: 'तक्त्यात पहा',
                                      hi: 'तालिका में देखें',
                                    )
                                  : AppTranslations.pick(
                                      lang,
                                      en: 'Switch to Stream',
                                      mr: 'कार्ड स्वरूपात पहा',
                                      hi: 'कार्ड रूप में देखें',
                                    ),
                              onPressed: () {
                                setState(() {
                                  _viewMode = _viewMode == 'stream' ? 'table' : 'stream';
                                });
                              },
                            ),
                            IconButton(
                              icon: Icon(
                                _showTelemetry ? Icons.terminal_rounded : Icons.terminal_outlined,
                                color: _showTelemetry ? const Color(0xFF16A34A) : const Color(0xFF0284C7),
                                size: 20,
                              ),
                              tooltip: AppTranslations.pick(
                                lang,
                                en: 'Scanner Telemetry Logs',
                                mr: 'स्कॅनर टेलिमेट्री लॉग्स',
                                hi: 'स्कैनर टेलीमेट्री लॉग',
                              ),
                              onPressed: () {
                                setState(() => _showTelemetry = !_showTelemetry);
                              },
                            ),
                            AppPdfButton.icon(
                              tooltip: AppTranslations.getDownloadReport(lang),
                              onPressed: () {
                                MediaTrackingReportGenerator.generateAndPrintReport(
                                  articles: filtered,
                                  profileFilter: _selectedProfileId,
                                  sentimentFilter: _activeSentiment,
                                  lang: lang,
                                );
                              },
                            ),

                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // 7) DUAL VIEW (STREAM CARDS vs REPORT TABLE)
                    if (filtered.isEmpty)
                      _buildEmptyState(lang)
                    else if (_viewMode == 'stream')
                      ...filtered.map((item) => _buildStreamCard(item, lang))
                    else
                      _buildTableView(filtered, lang),

                    const SizedBox(height: 24),
                  ],
                ),
              ),
      ),
    );
  }

  // 1) Search Bar
  Widget _buildSearchBar(String lang) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFCBD5E1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          const SizedBox(width: 12),
          const Icon(Icons.search_rounded, size: 20, color: Color(0xFF64748B)),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: AppTranslations.pick(
                  lang,
                  en: 'Enter name or topic (e.g. Amit Chougale)...',
                  mr: 'नाव किंवा विषय प्रविष्ट करा (उदा. अमित चौगुले)...',
                  hi: 'नाम या विषय दर्ज करें (उदा. अमित चौगुले)...',
                ),
                hintStyle:
                    const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          if (_searchCtrl.text.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.clear, size: 18),
              tooltip: AppTranslations.pick(lang, en: 'Clear', mr: 'साफ करा', hi: 'साफ़ करें'),
              onPressed: () {
                _searchCtrl.clear();
                setState(() {});
              },
            ),
          // Scan Portals Button
          InkWell(
            onTap: _isScanning ? null : _simulateScanning,
            borderRadius: const BorderRadius.horizontal(right: Radius.circular(12)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: const BoxDecoration(
                color: Color(0xFF0284C7),
                borderRadius:
                    BorderRadius.horizontal(right: Radius.circular(11)),
              ),
              child: Row(
                children: [
                  if (_isScanning)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  else
                    const Icon(Icons.radar_rounded, size: 16, color: Colors.white),
                  const SizedBox(width: 6),
                  Text(
                    _isScanning
                        ? AppTranslations.pick(lang, en: 'Scanning...', mr: 'स्कॅन सुरू...', hi: 'स्कैन हो रहा है...')
                        : AppTranslations.pick(lang, en: 'Scan', mr: 'स्कॅन करा', hi: 'स्कैन करें'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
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

  // 2) Quick Profiles Carousel
  Widget _buildProfilesCarousel(String lang) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: _profiles.map((prof) {
          final isSel = _selectedProfileId == prof.id;
          final rawName = (lang == 'mr' && prof.nameMarathi.isNotEmpty)
              ? prof.nameMarathi
              : prof.name;

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppTranslatedText(
                    rawName,
                    targetLanguage: lang,
                    isName: true,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                      color: isSel ? Colors.white : const Color(0xFF334155),
                    ),
                  ),
                  Text(
                    ' (${AppTranslations.formatDigits(prof.mentionsCount, lang)})',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                      color: isSel ? Colors.white : const Color(0xFF334155),
                    ),
                  ),
                ],
              ),
              selected: isSel,
              selectedColor: const Color(0xFF0284C7),
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: isSel
                      ? const Color(0xFF0284C7)
                      : const Color(0xFFCBD5E1),
                ),
              ),
              onSelected: (val) {
                if (val) setState(() => _selectedProfileId = prof.id);
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  // 3) 4 Executive KPI Cards
  Widget _buildKpiGrid({
    required int total,
    required int positive,
    required int negative,
    required double ratio,
    required int reach,
    required String lang,
  }) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildKpiTile(
                title: lang == 'mr' ? 'एकूण उल्लेख' : (lang == 'hi' ? 'कुल उल्लेख' : 'Total Mentions'),
                marathi: '',
                value: AppTranslations.formatDigits(total, lang),
                icon: Icons.language_rounded,
                color: const Color(0xFF0284C7),
                bgColor: const Color(0xFFF0F9FF),
                subtext: lang == 'mr' ? '८ पोर्टल्स सक्रिय' : (lang == 'hi' ? '८ पोर्टल्स सक्रिय' : '8 Portals Active'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildKpiTile(
                title: lang == 'mr' ? 'सकारात्मक प्रमाण' : (lang == 'hi' ? 'सकारात्मक अनुपात' : 'Sentiment Ratio'),
                marathi: '',
                value: '${AppTranslations.formatDigits(ratio.toStringAsFixed(0), lang)}%',
                icon: Icons.sentiment_very_satisfied_rounded,
                color: const Color(0xFF16A34A),
                bgColor: const Color(0xFFF0FDF4),
                subtext: '${AppTranslations.formatDigits(positive, lang)} ${lang == 'mr' ? 'सकारात्मक' : (lang == 'hi' ? 'सकारात्मक' : 'Positive')}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _buildKpiTile(
                title: lang == 'mr' ? 'महत्त्वाच्या समस्या' : (lang == 'hi' ? 'महत्वपूर्ण समस्याएं' : 'Critical Issues'),
                marathi: '',
                value: AppTranslations.formatDigits(negative, lang),
                icon: Icons.shield_outlined,
                color: const Color(0xFFDC2626),
                bgColor: const Color(0xFFFEF2F2),
                subtext: lang == 'mr' ? 'पाठपुरावा आवश्यक' : (lang == 'hi' ? 'अनुवर्ती आवश्यक' : 'Needs Follow-up'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildKpiTile(
                title: lang == 'mr' ? 'डिजिटल पोहोच' : (lang == 'hi' ? 'डिजिटल पहुंच' : 'Est. Digital Reach'),
                marathi: '',
                value: AppTranslations.formatDigits(reach.toLocaleString(), lang),
                icon: Icons.remove_red_eye_outlined,
                color: const Color(0xFF9333EA),
                bgColor: const Color(0xFFFAF5FF),
                subtext: lang == 'mr' ? 'वेब इम्प्रेशन्स' : (lang == 'hi' ? 'वेब इम्प्रेशन्स' : 'Web Impressions'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildKpiTile({
    required String title,
    required String marathi,
    required String value,
    required IconData icon,
    required Color color,
    required Color bgColor,
    required String subtext,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 5,
            offset: const Offset(0, 2),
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
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF64748B),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 16, color: color),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0F172A),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Text(
                marathi,
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF94A3B8),
                ),
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  subtext,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // 4) Telemetry Terminal Box
  Widget _buildTelemetryTerminal(String lang) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF334155)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 8,
            offset: const Offset(0, 3),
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
                child: Row(
                  children: [
                    const CircleAvatar(radius: 4, backgroundColor: Color(0xFF22C55E)),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        AppTranslations.pick(
                          lang,
                          en: 'TELEMETRY TERMINAL • RSS & WEB SCRAPING ENGINE',
                          mr: 'टेलिमेट्री टर्मिनल • आरएसएस आणि वेब स्कॅनिंग इंजिन',
                          hi: 'टेलीमेट्री टर्मिनल • आरएसएस व वेब स्कैनिंग इंजन',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF86EFAC),
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: () => setState(() => _showTelemetry = false),
                child: const Icon(Icons.close, size: 16, color: Color(0xFF94A3B8)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(height: 1, color: Color(0xFF1E293B)),
          const SizedBox(height: 8),
          ..._telemetryLogs.map((log) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppTranslations.formatDigits('[${log.timestamp}]', lang),
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 10,
                      fontFamily: 'monospace',
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppTranslatedText(
                    log.portal,
                    targetLanguage: lang,
                    style: const TextStyle(
                      color: Color(0xFF38BDF8),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'monospace',
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: AppTranslatedText(
                      log.message,
                      targetLanguage: lang,
                      style: const TextStyle(
                        color: Color(0xFFCBD5E1),
                        fontSize: 10,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // 5) Sentiment Tabs
  Widget _buildSentimentTabs({
    required int total,
    required int positive,
    required int negative,
    required String lang,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          Expanded(
            child: _buildSentimentTabItem(
              'all',
              lang == 'mr' ? 'सर्व उल्लेख' : (lang == 'hi' ? 'सभी उल्लेख' : 'All Mentions'),
              total,
              const Color(0xFF0284C7),
              lang,
            ),
          ),
          Expanded(
            child: _buildSentimentTabItem(
              'positive',
              lang == 'mr' ? 'सकारात्मक' : (lang == 'hi' ? 'सकारात्मक' : 'Positive'),
              positive,
              const Color(0xFF16A34A),
              lang,
            ),
          ),
          Expanded(
            child: _buildSentimentTabItem(
              'negative',
              lang == 'mr' ? 'महत्त्वाचे' : (lang == 'hi' ? 'महत्वपूर्ण' : 'Critical'),
              negative,
              const Color(0xFFDC2626),
              lang,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSentimentTabItem(
      String id, String label, int count, Color color, String lang) {
    final isSel = _activeSentiment == id;

    return GestureDetector(
      onTap: () => setState(() => _activeSentiment = id),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          color: isSel ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: isSel ? Colors.white : const Color(0xFF475569),
              ),
            ),
            const SizedBox(width: 4),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: isSel
                    ? Colors.white.withValues(alpha: 0.25)
                    : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                AppTranslations.formatDigits(count, lang),
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  color: isSel ? Colors.white : const Color(0xFF475569),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 6) Stream Card
  Widget _buildStreamCard(MediaTrackingArticleModel article, String lang) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => MediaTrackingDetailScreen(
                article: article,
                onArticleUpdated: _loadData,
              ),
            ),
          );
        },
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: article.sourceBrandColor,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(article.sourceIcon,
                                color: Colors.white, size: 12),
                            const SizedBox(width: 4),
                            AppTranslatedText(
                              article.source,
                              targetLanguage: lang,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${AppTranslations.formatDigits(article.date, lang)} • ${AppTranslations.formatDigits(article.time, lang)}',
                        style: const TextStyle(
                            fontSize: 10.5, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: article.sentimentBgColor,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: article.sentimentColor, width: 0.8),
                    ),
                    child: Text(
                      article.sentimentLabel(lang),
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: article.sentimentColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Tracked Subject Pill
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  const Icon(Icons.person_pin_rounded,
                      size: 13, color: Color(0xFF0284C7)),
                  const SizedBox(width: 4),
                  Expanded(
                    child: AppTranslatedText(
                      article.personTracked,
                      targetLanguage: lang,
                      isName: true,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0284C7),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),

            // Headline
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: AppTranslatedText(
                article.titleFor(lang),
                targetLanguage: lang,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  height: 1.4,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
            const SizedBox(height: 6),

            // Summary
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: AppTranslatedText(
                article.summaryFor(lang),
                targetLanguage: lang,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.45,
                  color: Color(0xFF475569),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Bottom Actions Bar
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: const BoxDecoration(
                color: Color(0xFFF8FAFC),
                border: Border(
                    top: BorderSide(color: Color(0xFFE2E8F0), width: 0.8)),
                borderRadius:
                    BorderRadius.vertical(bottom: Radius.circular(16)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.remove_red_eye_outlined,
                          size: 13, color: Color(0xFF64748B)),
                      const SizedBox(width: 4),
                      Text(
                        '${AppTranslations.formatDigits(article.reachEstimate.toLocaleString(), lang)} ${lang == 'mr' ? 'पोहोच' : (lang == 'hi' ? 'पहुंच' : 'reach')}',
                        style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF475569)),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      if (article.isSavedToClipping)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFDCFCE7),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            lang == 'mr'
                                ? 'कात्रणात जतन केले'
                                : (lang == 'hi' ? 'कतरन में सहेजा गया' : 'Saved in Clippings'),
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF16A34A),
                            ),
                          ),
                        )
                      else
                        InkWell(
                          onTap: () async {
                            try {
                              final repo = ref.read(mediaTrackingRepoProvider);
                              await repo.saveToClipping(article.id);
                              _loadData();
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      lang == 'mr'
                                          ? 'वृत्तपत्र कात्रणांमध्ये जतन केले!'
                                          : (lang == 'hi'
                                              ? 'समाचार पत्र कतरन में सहेजा गया!'
                                              : 'Saved to Newspaper Clippings!'),
                                    ),
                                    backgroundColor: const Color(0xFF16A34A),
                                  ),
                                );
                              }
                            } catch (e) {
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Failed to save clipping: $e'),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                              }
                            }
                          },
                          child: Row(
                            children: [
                              const Icon(Icons.bookmark_add_outlined,
                                  size: 14, color: Color(0xFF0284C7)),
                              const SizedBox(width: 3),
                              Text(
                                lang == 'mr'
                                    ? 'कात्रणात जतन करा'
                                    : (lang == 'hi' ? 'कतरन में सहेजें' : 'Save to Clipping'),
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0284C7),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(width: 12),
                      const Icon(Icons.chevron_right_rounded,
                          size: 16, color: Color(0xFF94A3B8)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 7) Report Table View
  Widget _buildTableView(List<MediaTrackingArticleModel> articles, String lang) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowColor: WidgetStateProperty.all(const Color(0xFFF1F5F9)),
          horizontalMargin: 12,
          columnSpacing: 16,
          headingTextStyle: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A)),
          dataTextStyle:
              const TextStyle(fontSize: 11, color: Color(0xFF1E293B)),
          columns: [
            DataColumn(label: Text(lang == 'mr' ? 'दिनांक व वेळ' : (lang == 'hi' ? 'दिनांक व समय' : 'Date & Time'))),
            DataColumn(label: Text(lang == 'mr' ? 'स्रोत पोर्टल' : (lang == 'hi' ? 'स्रोत पोर्टल' : 'Source Portal'))),
            DataColumn(label: Text(lang == 'mr' ? 'ट्रॅक केलेली व्यक्ती' : (lang == 'hi' ? 'ट्रैक की गई प्रोफाइल' : 'Tracked Profile'))),
            DataColumn(label: Text(lang == 'mr' ? 'मथळा' : (lang == 'hi' ? 'शीर्षक' : 'Headline'))),
            DataColumn(label: Text(lang == 'mr' ? 'भावना' : (lang == 'hi' ? 'भावना' : 'Sentiment'))),
            DataColumn(label: Text(lang == 'mr' ? 'पोहोच' : (lang == 'hi' ? 'पहुंच' : 'Reach')), numeric: true),
            DataColumn(label: Text(lang == 'mr' ? 'कृती' : (lang == 'hi' ? 'क्रिया' : 'Action'))),
          ],
          rows: articles.map((a) {
            return DataRow(
              cells: [
                DataCell(Text('${AppTranslations.formatDigits(a.date, lang)}\n${AppTranslations.formatDigits(a.time, lang)}')),
                DataCell(
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: a.sourceBrandColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                          color: a.sourceBrandColor, width: 0.5),
                    ),
                    child: AppTranslatedText(
                      a.source,
                      targetLanguage: lang,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: a.sourceBrandColor,
                      ),
                    ),
                  ),
                ),
                DataCell(
                  AppTranslatedText(
                    a.personTracked,
                    targetLanguage: lang,
                    isName: true,
                  ),
                ),
                DataCell(
                  SizedBox(
                    width: 200,
                    child: AppTranslatedText(
                      a.titleFor(lang),
                      targetLanguage: lang,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                DataCell(
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: a.sentimentBgColor,
                      borderRadius: BorderRadius.circular(4),
                      border:
                          Border.all(color: a.sentimentColor, width: 0.5),
                    ),
                    child: Text(
                      a.sentimentLabel(lang),
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: a.sentimentColor,
                      ),
                    ),
                  ),
                ),
                DataCell(Text(AppTranslations.formatDigits(a.reachEstimate.toLocaleString(), lang))),
                DataCell(
                  IconButton(
                    icon: const Icon(Icons.arrow_forward_rounded,
                        size: 16, color: Color(0xFF0284C7)),
                    tooltip: AppTranslations.getDetails(lang),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => MediaTrackingDetailScreen(
                            article: a,
                            onArticleUpdated: _loadData,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          }).toList(),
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
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          const Icon(Icons.search_off_rounded, size: 48, color: Color(0xFF94A3B8)),
          const SizedBox(height: 12),
          Text(
            lang == 'mr'
                ? 'कोणतेही मीडिया उल्लेख सापडले नाहीत'
                : (lang == 'hi'
                    ? 'कोई मीडिया उल्लेख नहीं मिला'
                    : 'No media mentions found'),
            style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: Color(0xFF1E293B)),
          ),
          const SizedBox(height: 4),
          Text(
            lang == 'mr'
                ? 'पोर्टल्स पुन्हा स्कॅन करून पहा किंवा "सर्व प्रोफाईल" निवडा.'
                : (lang == 'hi'
                    ? 'पोर्टल दोबारा स्कैन करके देखें या "सभी प्रोफाइल" चुनें.'
                    : 'Try scanning portals again or selecting "All Profiles".'),
            style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }
}

class _GuideStep extends StatelessWidget {
  final String number;
  final String title;
  final String desc;

  const _GuideStep({
    required this.number,
    required this.title,
    required this.desc,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: const Color(0xFF0284C7),
            child: Text(number,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 12)),
                const SizedBox(height: 2),
                Text(desc,
                    style: const TextStyle(
                        fontSize: 11, color: Color(0xFF475569))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

