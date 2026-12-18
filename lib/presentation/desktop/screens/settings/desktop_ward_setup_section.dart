import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/translation_service.dart';
import '../../../../core/services/ward_setup_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../providers/language_provider.dart';
import '../../../providers/tenant_provider.dart';

class _ModuleListCardSpec {
  final String keyName;
  final IconData icon;
  final String titleEn;
  final String titleMr;
  final String titleHi;
  final String subtitleEn;
  final String subtitleMr;
  final String subtitleHi;
  final String hintEn;
  final String hintMr;
  final String hintHi;
  final List<String> Function(WardSetupConfig config) itemsGetter;
  final WardSetupConfig Function(WardSetupConfig config, List<String> next)
  itemsUpdater;

  const _ModuleListCardSpec({
    required this.keyName,
    required this.icon,
    required this.titleEn,
    required this.titleMr,
    required this.titleHi,
    required this.subtitleEn,
    required this.subtitleMr,
    required this.subtitleHi,
    required this.hintEn,
    required this.hintMr,
    required this.hintHi,
    required this.itemsGetter,
    required this.itemsUpdater,
  });
}

final List<_ModuleListCardSpec> _moduleListSpecs = [
  _ModuleListCardSpec(
    keyName: 'letterTypes',
    icon: Icons.description_outlined,
    titleEn: 'Letters — Letter Types',
    titleMr: 'पत्र व्यवहार — पत्रांचे प्रकार',
    titleHi: 'पत्र व्यवहार — पत्र प्रकार',
    subtitleEn: 'Manage letter categories for Inward & Outward registers.',
    subtitleMr: 'आवक आणि जावक नोंदणीसाठी पत्रांचे प्रकार व्यवस्थापित करा.',
    subtitleHi: 'आवक और जावक रजिस्टर के लिए पत्र श्रेणियाँ प्रबंधित करें।',
    hintEn: 'Add letter type (e.g. Residence Certificate)',
    hintMr: 'पत्राचा प्रकार जोडा (उदा. रहिवासी दाखला)',
    hintHi: 'पत्र प्रकार जोड़ें (जैसे निवास प्रमाण पत्र)',
    itemsGetter: (c) => c.letterTypes,
    itemsUpdater: (c, next) => c.copyWith(letterTypes: next),
  ),
  _ModuleListCardSpec(
    keyName: 'visitPurposes',
    icon: Icons.people_outline_rounded,
    titleEn: 'Visitor Log — Purpose of Visit',
    titleMr: 'आगंतुक नोंद — भेटीचा उद्देश',
    titleHi: 'आगंतुक लॉग — आने का उद्देश्य',
    subtitleEn: 'Define standard visit purposes for the office visitor log.',
    subtitleMr: 'कार्यालयातील आगंतुक नोंदीसाठी भेटीचे उद्देश ठरवा.',
    subtitleHi: 'कार्यालय आगंतुक लॉग के लिए मानक उद्देश्य निर्धारित करें।',
    hintEn: 'Add visit purpose (e.g. Scheme Inquiry)',
    hintMr: 'भेटीचा उद्देश जोडा (उदा. योजना माहिती)',
    hintHi: 'उद्देश्य जोड़ें (जैसे योजना जानकारी)',
    itemsGetter: (c) => c.visitPurposes,
    itemsUpdater: (c, next) => c.copyWith(visitPurposes: next),
  ),
  _ModuleListCardSpec(
    keyName: 'schemeCategories',
    icon: Icons.assignment_turned_in_outlined,
    titleEn: 'Government Schemes — Categories',
    titleMr: 'शासकीय योजना — श्रेणी',
    titleHi: 'सरकारी योजनाएं — श्रेणियाँ',
    subtitleEn: 'Define scheme categories for filtering and reporting.',
    subtitleMr: 'योजना शोधण्यासाठी व अहवालासाठी श्रेणी ठरवा.',
    subtitleHi: 'फ़िल्टर और रिपोर्टिंग के लिए योजना श्रेणियाँ निर्धारित करें।',
    hintEn: 'Add scheme category (e.g. Housing)',
    hintMr: 'योजना श्रेणी जोडा (उदा. घरकुल)',
    hintHi: 'योजना श्रेणी जोड़ें (जैसे आवास)',
    itemsGetter: (c) => c.schemeCategories,
    itemsUpdater: (c, next) => c.copyWith(schemeCategories: next),
  ),
  _ModuleListCardSpec(
    keyName: 'meetingTypes',
    icon: Icons.menu_book_rounded,
    titleEn: 'GB Register — Meeting Types',
    titleMr: 'जीबी रजिस्टर — सभा प्रकार',
    titleHi: 'जीबी रजिस्टर — बैठक प्रकार',
    subtitleEn: 'Uses your Ward Numbers above. Define meeting types here.',
    subtitleMr: 'वरील प्रभाग क्रमांक वापरते. येथे सभेचे प्रकार ठरवा.',
    subtitleHi: 'ऊपर दिए गए वार्ड नंबर का उपयोग करता है। यहाँ बैठक प्रकार तय करें।',
    hintEn: 'Add meeting type (e.g. General Body)',
    hintMr: 'सभेचा प्रकार जोडा (उदा. सर्वसाधारण सभा)',
    hintHi: 'बैठक प्रकार जोड़ें (जैसे सामान्य सभा)',
    itemsGetter: (c) => c.meetingTypes,
    itemsUpdater: (c, next) => c.copyWith(meetingTypes: next),
  ),
  _ModuleListCardSpec(
    keyName: 'officeDepartments',
    icon: Icons.account_balance_rounded,
    titleEn: 'Government Office — Departments',
    titleMr: 'शासकीय कार्यालय — विभाग',
    titleHi: 'सरकारी कार्यालय — विभाग',
    subtitleEn: 'Define municipal and government office departments.',
    subtitleMr: 'महापालिका व शासकीय कार्यालयांचे विभाग निश्चित करा.',
    subtitleHi: 'नगर निगम और सरकारी कार्यालय विभाग निर्धारित करें।',
    hintEn: 'Add department (e.g. Water)',
    hintMr: 'विभाग जोडा (उदा. पाणी पुरवठा)',
    hintHi: 'विभाग जोड़ें (जैसे जल विभाग)',
    itemsGetter: (c) => c.officeDepartments,
    itemsUpdater: (c, next) => c.copyWith(officeDepartments: next),
  ),
  _ModuleListCardSpec(
    keyName: 'eventTypes',
    icon: Icons.calendar_today_rounded,
    titleEn: 'Events & Invites — Event Types',
    titleMr: 'कार्यक्रम व आमंत्रणे — कार्यक्रम प्रकार',
    titleHi: 'कार्यक्रम और निमंत्रण — कार्यक्रम प्रकार',
    subtitleEn: 'Define event categories for ward programs and invitations.',
    subtitleMr: 'प्रभागातील कार्यक्रम आणि आमंत्रणांसाठी प्रकार ठरवा.',
    subtitleHi: 'वार्ड कार्यक्रमों और निमंत्रणों के लिए श्रेणियाँ तय करें।',
    hintEn: 'Add event type (e.g. Health)',
    hintMr: 'कार्यक्रम प्रकार जोडा (उदा. आरोग्य)',
    hintHi: 'कार्यक्रम प्रकार जोड़ें (जैसे स्वास्थ्य)',
    itemsGetter: (c) => c.eventTypes,
    itemsUpdater: (c, next) => c.copyWith(eventTypes: next),
  ),
  _ModuleListCardSpec(
    keyName: 'galleryCategories',
    icon: Icons.collections_outlined,
    titleEn: 'Gallery & Media — Image Categories',
    titleMr: 'गॅलरी व मीडिया — फोटो प्रकार',
    titleHi: 'गैलरी और मीडिया — छवि श्रेणियाँ',
    subtitleEn: 'Define photo and media categories for the gallery.',
    subtitleMr: 'गॅलरीसाठी फोटो व मीडिया श्रेणी ठरवा.',
    subtitleHi: 'गैलरी के लिए फोटो और मीडिया श्रेणियाँ निर्धारित करें।',
    hintEn: 'Add image category (e.g. Development)',
    hintMr: 'फोटो प्रकार जोडा (उदा. विकासकामे)',
    hintHi: 'छवि श्रेणी जोड़ें (जैसे विकास)',
    itemsGetter: (c) => c.galleryCategories,
    itemsUpdater: (c, next) => c.copyWith(galleryCategories: next),
  ),
  _ModuleListCardSpec(
    keyName: 'ngoTypes',
    icon: Icons.corporate_fare_rounded,
    titleEn: 'NGO & Mandals — Organization Types',
    titleMr: 'एनजीओ व मंडळे — संस्था प्रकार',
    titleHi: 'एनजीओ और मंडल — संगठन प्रकार',
    subtitleEn: 'Define types of NGOs, Mandals, and Trusts.',
    subtitleMr: 'संस्था, मंडळे व ट्रस्टचे प्रकार ठरवा.',
    subtitleHi: 'एनजीओ, मंडल और ट्रस्ट के प्रकार निर्धारित करें।',
    hintEn: 'Add NGO type (e.g. Trust)',
    hintMr: 'संस्था प्रकार जोडा (उदा. ट्रस्ट)',
    hintHi: 'संगठन प्रकार जोड़ें (जैसे ट्रस्ट)',
    itemsGetter: (c) => c.ngoTypes,
    itemsUpdater: (c, next) => c.copyWith(ngoTypes: next),
  ),
  _ModuleListCardSpec(
    keyName: 'voterFormTypes',
    icon: Icons.how_to_vote_outlined,
    titleEn: 'Voter Forms — Form Types',
    titleMr: 'मतदार अर्ज — अर्जांचे प्रकार',
    titleHi: 'मतदाता फॉर्म — फॉर्म प्रकार',
    subtitleEn: 'Define election/voter form types.',
    subtitleMr: 'निवडणूक व मतदार नोंदणी अर्जांचे प्रकार ठरवा.',
    subtitleHi: 'चुनाव / मतदाता फॉर्म प्रकार निर्धारित करें।',
    hintEn: 'Add form type (e.g. Form 6)',
    hintMr: 'अर्ज प्रकार जोडा (उदा. फॉर्म ६)',
    hintHi: 'फॉर्म प्रकार जोड़ें (जैसे फॉर्म 6)',
    itemsGetter: (c) => c.voterFormTypes,
    itemsUpdater: (c, next) => c.copyWith(voterFormTypes: next),
  ),
  _ModuleListCardSpec(
    keyName: 'wardAreas',
    icon: Icons.query_stats_rounded,
    titleEn: 'Analysis & Strategy — Ward Areas',
    titleMr: 'विश्लेषण व रणनीती — प्रभाग भाग / वसाहती',
    titleHi: 'विश्लेषण और रणनीति — वार्ड क्षेत्र',
    subtitleEn: 'Define ward areas/localities for strategic analysis.',
    subtitleMr: 'रणनीतिक विश्लेषणासाठी प्रभागातील भाग व वसाहती ठरवा.',
    subtitleHi: 'रणनीतिक विश्लेषण के लिए वार्ड क्षेत्र / मोहल्ले तय करें।',
    hintEn: 'Add ward area / locality',
    hintMr: 'प्रभाग भाग / वसाहत जोडा',
    hintHi: 'वार्ड क्षेत्र / इलाका जोड़ें',
    itemsGetter: (c) => c.wardAreas,
    itemsUpdater: (c, next) => c.copyWith(wardAreas: next),
  ),
];

/// Shared responsive Complete Profile configuration widget (Desktop & Mobile).
/// Reads and persists per-tenant fields directly via [wardSetupProvider] -> `tenants.config['ward_setup']`.
///
/// Set [scrollable] to `true` on full-tab screens so the 13 setup cards plus
/// optional [headerWidgets] and [footerWidgets] are lazily virtualized in a
/// [CustomScrollView] + [SliverList.builder] instead of eagerly building all
/// off-screen cards upfront.
class DesktopWardSetupSection extends ConsumerStatefulWidget {
  final VoidCallback? onSaved;
  final bool scrollable;
  final EdgeInsetsGeometry? padding;
  final List<Widget> headerWidgets;
  final List<Widget> footerWidgets;

  const DesktopWardSetupSection({
    super.key,
    this.onSaved,
    this.scrollable = false,
    this.padding,
    this.headerWidgets = const [],
    this.footerWidgets = const [],
  });

  @override
  ConsumerState<DesktopWardSetupSection> createState() =>
      _DesktopWardSetupSectionState();
}

class _DesktopWardSetupSectionState
    extends ConsumerState<DesktopWardSetupSection> {
  static const int _initialChipLimit = 30;
  static const int _setupCardCount = 13;

  String? _selectedWard;
  final Set<String> _expandedKeys = <String>{};

  final _typeCtrl = TextEditingController();
  final _wardCtrl = TextEditingController();
  final _societyCtrl = TextEditingController();
  final Map<String, TextEditingController> _moduleCtrls = {};

  TextEditingController _ctrlFor(String key) =>
      _moduleCtrls.putIfAbsent(key, () => TextEditingController());

  @override
  void dispose() {
    _typeCtrl.dispose();
    _wardCtrl.dispose();
    _societyCtrl.dispose();
    for (final c in _moduleCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _saveConfig(WardSetupConfig next) async {
    final tenantId = ref.read(tenantProvider).tenant?.id;
    await ref
        .read(wardSetupProvider.notifier)
        .updateConfig(next, tenantId: tenantId);
    widget.onSaved?.call();
  }

  void _addType(WardSetupConfig config) {
    final val = _typeCtrl.text.trim();
    if (val.isEmpty || config.complaintTypes.contains(val)) return;
    _typeCtrl.clear();
    _saveConfig(config.copyWith(complaintTypes: [...config.complaintTypes, val]));
  }

  void _addWard(WardSetupConfig config) {
    final val = _wardCtrl.text.trim();
    if (val.isEmpty || config.wardNumbers.contains(val)) return;
    _wardCtrl.clear();
    final nextWards = [...config.wardNumbers, val];
    setState(() => _selectedWard = val);
    _saveConfig(config.copyWith(wardNumbers: nextWards));
  }

  void _addSocietyManual(WardSetupConfig config, String? activeWard) {
    final ward = activeWard;
    final val = _societyCtrl.text.trim();
    if (ward == null || val.isEmpty) return;
    _societyCtrl.clear();
    final current = List<String>.from(config.wardSocieties[ward] ?? []);
    if (!current.contains(val)) current.add(val);
    final nextMap = Map<String, List<String>>.from(config.wardSocieties)
      ..[ward] = current;
    _saveConfig(config.copyWith(wardSocieties: nextMap));
  }

  Future<void> _uploadSocietyExcel(
    WardSetupConfig config,
    String? activeWard,
  ) async {
    final ward = activeWard;
    if (ward == null) return;
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'txt', 'xlsx'],
    );
    if (files.isEmpty) return;
    final bytes = await files.first.xFile.readAsBytes();

    final parsed = WardSetupService.parseSocietyNamesFromBytes(bytes);
    if (parsed.isEmpty) return;

    final current = Set<String>.from(config.wardSocieties[ward] ?? [])
      ..addAll(parsed);
    final nextMap = Map<String, List<String>>.from(config.wardSocieties)
      ..[ward] = current.toList();
    await _saveConfig(config.copyWith(wardSocieties: nextMap));

    if (mounted) {
      final lang = ref.read(appLanguageProvider);
      final countStr = AppTranslations.formatDigits(parsed.length, lang);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppTranslations.pick(
              lang,
              en: 'Imported ${parsed.length} societies into $ward',
              mr: '$ward मध्ये $countStr सोसायट्या आयात केल्या',
              hi: '$ward में $countStr सोसायटियाँ आयात की गईं',
            ),
          ),
        ),
      );
    }
  }

  InputDecoration _inputDeco(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 13, color: AppColors.slate400),
      isDense: true,
      filled: true,
      fillColor: AppColors.slate50,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.slate200),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.slate200),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.brand600, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final config = ref.watch(wardSetupProvider);
    final availableWards = config.wardNumbers;
    final activeWard =
        (_selectedWard != null && availableWards.contains(_selectedWard))
            ? _selectedWard
            : (availableWards.isNotEmpty ? availableWards.first : null);
    final societiesForWard =
        activeWard != null
            ? (config.wardSocieties[activeWard] ?? [])
            : <String>[];

    if (widget.scrollable) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 560;
          final headerCount = widget.headerWidgets.length;
          final footerCount = widget.footerWidgets.length;
          final totalCount = headerCount + _setupCardCount + footerCount;

          return CustomScrollView(
            physics: const ClampingScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: widget.padding ?? EdgeInsets.zero,
                sliver: SliverList.builder(
                  addAutomaticKeepAlives: false,
                  itemCount: totalCount,
                  itemBuilder: (context, index) {
                    if (index < headerCount) {
                      final isLastHeader = index == headerCount - 1;
                      return Padding(
                        padding: EdgeInsets.only(bottom: isLastHeader ? 20 : 0),
                        child: widget.headerWidgets[index],
                      );
                    }

                    final cardIdx = index - headerCount;
                    if (cardIdx < _setupCardCount) {
                      final isLastCard = cardIdx == _setupCardCount - 1;
                      return Padding(
                        padding: EdgeInsets.only(
                          bottom: isLastCard ? (footerCount > 0 ? 20 : 0) : 18,
                        ),
                        child: RepaintBoundary(
                          child: _buildSetupCardAtIndex(
                            cardIdx: cardIdx,
                            config: config,
                            lang: lang,
                            isNarrow: isNarrow,
                            availableWards: availableWards,
                            activeWard: activeWard,
                            societiesForWard: societiesForWard,
                          ),
                        ),
                      );
                    }

                    final footerIdx = cardIdx - _setupCardCount;
                    return RepaintBoundary(
                      child: widget.footerWidgets[footerIdx],
                    );
                  },
                ),
              ),
            ],
          );
        },
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 520;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...widget.headerWidgets,
            if (widget.headerWidgets.isNotEmpty) const SizedBox(height: 20),
            for (int i = 0; i < _setupCardCount; i++) ...[
              RepaintBoundary(
                child: _buildSetupCardAtIndex(
                  cardIdx: i,
                  config: config,
                  lang: lang,
                  isNarrow: isNarrow,
                  availableWards: availableWards,
                  activeWard: activeWard,
                  societiesForWard: societiesForWard,
                ),
              ),
              if (i < _setupCardCount - 1) const SizedBox(height: 18),
            ],
            if (widget.footerWidgets.isNotEmpty) const SizedBox(height: 20),
            ...widget.footerWidgets,
          ],
        );
      },
    );
  }

  Widget _buildSetupCardAtIndex({
    required int cardIdx,
    required WardSetupConfig config,
    required String lang,
    required bool isNarrow,
    required List<String> availableWards,
    required String? activeWard,
    required List<String> societiesForWard,
  }) {
    if (cardIdx == 0) {
      return _buildCard(
        icon: Icons.category_rounded,
        title: AppTranslations.pick(
          lang,
          en: 'Requests & Complaints — Complaint Types',
          mr: 'तक्रारी व विनंत्या — तक्रारींचे प्रकार',
          hi: 'शिकायतें और अनुरोध — शिकायत प्रकार',
        ),
        subtitle: AppTranslations.pick(
          lang,
          en: 'Define the issue categories available when logging new complaints.',
          mr: 'नवीन तक्रार नोंदवताना उपलब्ध असलेले तक्रार प्रकार ठरवा.',
          hi: 'नई शिकायत दर्ज करते समय उपलब्ध समस्या श्रेणियाँ निर्धारित करें।',
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildAddRow(
              ctrl: _typeCtrl,
              hint: AppTranslations.pick(
                lang,
                en: 'Add complaint type (e.g. Water Supply)',
                mr: 'तक्रार प्रकार जोडा (उदा. पाणी पुरवठा)',
                hi: 'शिकायत प्रकार जोड़ें (जैसे जल आपूर्ति)',
              ),
              buttonLabel: AppTranslations.pick(
                lang,
                en: 'Add Type',
                mr: 'प्रकार जोडा',
                hi: 'प्रकार जोड़ें',
              ),
              onAdd: () => _addType(config),
              isNarrow: isNarrow,
            ),
            const SizedBox(height: 14),
            if (config.complaintTypes.isEmpty)
              _emptyHint(
                AppTranslations.pick(
                  lang,
                  en: 'No complaint types configured yet.',
                  mr: 'अद्याप कोणतेही तक्रार प्रकार नाहीत.',
                  hi: 'अभी तक कोई शिकायत प्रकार नहीं है।',
                ),
              )
            else
              _buildTagWrap(
                expandKey: 'complaintTypes',
                items: config.complaintTypes,
                lang: lang,
                onDeleted: (t) {
                  final next = List<String>.from(config.complaintTypes)
                    ..remove(t);
                  _saveConfig(config.copyWith(complaintTypes: next));
                },
              ),
          ],
        ),
      );
    }

    if (cardIdx == 1) {
      return _buildCard(
        icon: Icons.map_rounded,
        title: AppTranslations.pick(
          lang,
          en: 'Ward Numbers',
          mr: 'प्रभाग क्रमांक',
          hi: 'वार्ड नंबर',
        ),
        subtitle: AppTranslations.pick(
          lang,
          en: 'Add your ward numbers, then select a ward below to manage its societies.',
          mr: 'आपले प्रभाग क्रमांक जोडा, त्यानंतर खाली प्रभाग निवडून सोसायट्या व्यवस्थापित करा.',
          hi: 'अपने वार्ड नंबर जोड़ें, फिर उसकी सोसायटियों को प्रबंधित करने के लिए नीचे वार्ड चुनें।',
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildAddRow(
              ctrl: _wardCtrl,
              hint: AppTranslations.pick(
                lang,
                en: 'Add ward number / sector (e.g. Ward 5)',
                mr: 'प्रभाग क्रमांक जोडा (उदा. प्रभाग ५)',
                hi: 'वार्ड नंबर जोड़ें (जैसे वार्ड 5)',
              ),
              buttonLabel: AppTranslations.pick(
                lang,
                en: 'Add Ward',
                mr: 'प्रभाग जोडा',
                hi: 'वार्ड जोड़ें',
              ),
              onAdd: () => _addWard(config),
              isNarrow: isNarrow,
            ),
            const SizedBox(height: 14),
            if (availableWards.isEmpty)
              _emptyHint(
                AppTranslations.pick(
                  lang,
                  en: 'No wards added yet. Add a ward number above to configure it.',
                  mr: 'अद्याप कोणतेही प्रभाग जोडलेले नाहीत. वरील बॉक्समधून प्रभाग जोडा.',
                  hi: 'अभी तक कोई वार्ड नहीं जोड़ा गया है। ऊपर से वार्ड जोड़ें।',
                ),
              )
            else
              _buildTagWrap(
                expandKey: 'wardNumbers',
                items: availableWards,
                lang: lang,
                selectedValue: activeWard,
                onSelected: (w) => setState(() => _selectedWard = w),
                onDeleted: (w) {
                  final nextWards = List<String>.from(config.wardNumbers)
                    ..remove(w);
                  final nextSocieties =
                      Map<String, List<String>>.from(config.wardSocieties)
                        ..remove(w);
                  if (_selectedWard == w) {
                    setState(
                      () => _selectedWard =
                          nextWards.isNotEmpty ? nextWards.first : null,
                    );
                  }
                  _saveConfig(
                    config.copyWith(
                      wardNumbers: nextWards,
                      wardSocieties: nextSocieties,
                    ),
                  );
                },
              ),
          ],
        ),
      );
    }

    if (cardIdx == 2) {
      return _buildCard(
        icon: Icons.apartment_rounded,
        title: AppTranslations.pick(
          lang,
          en: 'Societies for ${activeWard ?? "Selected Ward"}',
          mr: '${activeWard ?? "निवडलेला प्रभाग"} मधील सोसायट्या',
          hi: '${activeWard ?? "चयनित वार्ड"} की सोसायटियाँ',
        ),
        subtitle: AppTranslations.pick(
          lang,
          en: 'Type society names manually or bulk-import from an Excel / CSV file.',
          mr: 'सोसायटीचे नाव लिहा किंवा Excel / CSV फाइलमधून एकत्र अपलोड करा.',
          hi: 'सोसायटी का नाम दर्ज करें या Excel / CSV फ़ाइल से एक साथ अपलोड करें।',
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isNarrow) ...[
              TextField(
                controller: _societyCtrl,
                enabled: activeWard != null,
                decoration: _inputDeco(
                  AppTranslations.pick(
                    lang,
                    en: 'Enter society name manually',
                    mr: 'सोसायटीचे नाव लिहा',
                    hi: 'सोसायटी का नाम दर्ज करें',
                  ),
                ),
                onSubmitted: (_) => _addSocietyManual(config, activeWard),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    onPressed: activeWard == null
                        ? null
                        : () => _addSocietyManual(config, activeWard),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brand600,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Add',
                        mr: 'जोडा',
                        hi: 'जोड़ें',
                      ),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: activeWard == null
                        ? null
                        : () => _uploadSocietyExcel(config, activeWard),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.brand700,
                      side: const BorderSide(color: AppColors.brand200),
                      backgroundColor: AppColors.brand50,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.upload_file_rounded, size: 18),
                    label: Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Upload CSV',
                        mr: 'CSV अपलोड',
                        hi: 'CSV अपलोड',
                      ),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ] else
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _societyCtrl,
                      enabled: activeWard != null,
                      decoration: _inputDeco(
                        AppTranslations.pick(
                          lang,
                          en: 'Enter society name manually',
                          mr: 'सोसायटीचे नाव लिहा',
                          hi: 'सोसायटी का नाम दर्ज करें',
                        ),
                      ),
                      onSubmitted: (_) => _addSocietyManual(config, activeWard),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: activeWard == null
                        ? null
                        : () => _addSocietyManual(config, activeWard),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brand600,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 13,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Add',
                        mr: 'जोडा',
                        hi: 'जोड़ें',
                      ),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: activeWard == null
                        ? null
                        : () => _uploadSocietyExcel(config, activeWard),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.brand700,
                      side: const BorderSide(color: AppColors.brand200),
                      backgroundColor: AppColors.brand50,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 13,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.upload_file_rounded, size: 18),
                    label: Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Upload Excel / CSV',
                        mr: 'Excel / CSV अपलोड',
                        hi: 'Excel / CSV अपलोड',
                      ),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 14),
            if (activeWard == null)
              _emptyHint(
                AppTranslations.pick(
                  lang,
                  en: 'Add and select a ward number above first.',
                  mr: 'प्रथम वर प्रभाग क्रमांक जोडा व निवडा.',
                  hi: 'पहले ऊपर वार्ड नंबर जोड़ें और चुनें।',
                ),
              )
            else if (societiesForWard.isEmpty)
              _emptyHint(
                AppTranslations.pick(
                  lang,
                  en: 'No societies added for this ward yet. Add one manually or upload a CSV/Excel file.',
                  mr: 'या प्रभागासाठी अद्याप कोणतीही सोसायटी जोडलेली नाही.',
                  hi: 'इस वार्ड के लिए अभी तक कोई सोसायटी नहीं जोड़ी गई है।',
                ),
              )
            else
              _buildTagWrap(
                expandKey: 'societies::$activeWard',
                items: societiesForWard,
                lang: lang,
                isName: true,
                neutralStyle: true,
                onDeleted: (s) {
                  final nextList = List<String>.from(societiesForWard)..remove(s);
                  final nextMap = Map<String, List<String>>.from(
                    config.wardSocieties,
                  )..[activeWard] = nextList;
                  _saveConfig(config.copyWith(wardSocieties: nextMap));
                },
              ),
          ],
        ),
      );
    }

    final spec = _moduleListSpecs[cardIdx - 3];
    return _buildListSetupCard(
      spec: spec,
      config: config,
      lang: lang,
      isNarrow: isNarrow,
    );
  }

  Widget _buildTagWrap({
    required String expandKey,
    required List<String> items,
    required String lang,
    required ValueChanged<String> onDeleted,
    bool isName = false,
    bool neutralStyle = false,
    String? selectedValue,
    ValueChanged<String>? onSelected,
  }) {
    final isExpanded = _expandedKeys.contains(expandKey);
    final hasOverflow = items.length > _initialChipLimit;
    final visibleItems =
        (!hasOverflow || isExpanded) ? items : items.take(_initialChipLimit);

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in visibleItems)
          _SetupTagChip(
            text: item,
            lang: lang,
            isName: isName,
            neutralStyle: neutralStyle,
            isSelected: selectedValue != null && selectedValue == item,
            onTap: onSelected != null ? () => onSelected(item) : null,
            onDeleted: () => onDeleted(item),
          ),
        if (hasOverflow)
          InkWell(
            onTap: () {
              setState(() {
                if (isExpanded) {
                  _expandedKeys.remove(expandKey);
                } else {
                  _expandedKeys.add(expandKey);
                }
              });
            },
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.brand200),
              ),
              child: Text(
                isExpanded
                    ? AppTranslations.pick(
                        lang,
                        en: 'Show less',
                        mr: 'कमी दाखवा',
                        hi: 'कम दिखाएं',
                      )
                    : '+${items.length - _initialChipLimit} ${AppTranslations.pick(lang, en: 'more', mr: 'अधिक', hi: 'अधिक')}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.brand700,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildAddRow({
    required TextEditingController ctrl,
    required String hint,
    required String buttonLabel,
    required VoidCallback onAdd,
    required bool isNarrow,
  }) {
    if (isNarrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: ctrl,
            decoration: _inputDeco(hint),
            onSubmitted: (_) => onAdd(),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              onPressed: onAdd,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.brand600,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 11,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(
                buttonLabel,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: ctrl,
            decoration: _inputDeco(hint),
            onSubmitted: (_) => onAdd(),
          ),
        ),
        const SizedBox(width: 12),
        ElevatedButton.icon(
          onPressed: onAdd,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.brand600,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(
            buttonLabel,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _emptyHint(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.slate50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Text(
        message,
        style: const TextStyle(fontSize: 12.5, color: AppColors.slate500),
      ),
    );
  }

  Widget _buildListSetupCard({
    required _ModuleListCardSpec spec,
    required WardSetupConfig config,
    required String lang,
    required bool isNarrow,
  }) {
    final items = spec.itemsGetter(config);
    final ctrl = _ctrlFor(spec.keyName);

    void addItem() {
      final val = ctrl.text.trim();
      if (val.isEmpty || items.contains(val)) return;
      ctrl.clear();
      _saveConfig(spec.itemsUpdater(config, [...items, val]));
    }

    return _buildCard(
      icon: spec.icon,
      title: AppTranslations.pick(
        lang,
        en: spec.titleEn,
        mr: spec.titleMr,
        hi: spec.titleHi,
      ),
      subtitle: AppTranslations.pick(
        lang,
        en: spec.subtitleEn,
        mr: spec.subtitleMr,
        hi: spec.subtitleHi,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildAddRow(
            ctrl: ctrl,
            hint: AppTranslations.pick(
              lang,
              en: spec.hintEn,
              mr: spec.hintMr,
              hi: spec.hintHi,
            ),
            buttonLabel: AppTranslations.pick(
              lang,
              en: 'Add',
              mr: 'जोडा',
              hi: 'जोड़ें',
            ),
            onAdd: addItem,
            isNarrow: isNarrow,
          ),
          const SizedBox(height: 14),
          _buildTagWrap(
            expandKey: spec.keyName,
            items: items,
            lang: lang,
            onDeleted: (item) => _saveConfig(
              spec.itemsUpdater(config, List<String>.from(items)..remove(item)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.brand50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.brand100),
                ),
                child: Icon(icon, size: 19, color: AppColors.brand600),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.slate900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.slate500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: AppColors.slate100),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

/// Lightweight tag pill that skips [AppTranslatedText] listener/state allocation
/// when the label is already synchronously known in the active language.
class _SetupTagChip extends StatelessWidget {
  final String text;
  final String lang;
  final bool isName;
  final bool neutralStyle;
  final bool isSelected;
  final VoidCallback? onTap;
  final VoidCallback onDeleted;

  const _SetupTagChip({
    required this.text,
    required this.lang,
    required this.isName,
    required this.neutralStyle,
    required this.isSelected,
    this.onTap,
    required this.onDeleted,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isSelected
        ? AppColors.brand600
        : (neutralStyle ? AppColors.slate50 : AppColors.brand50);
    final borderColor = isSelected
        ? AppColors.brand600
        : (neutralStyle ? AppColors.slate200 : AppColors.brand200);
    final textColor = isSelected
        ? Colors.white
        : (neutralStyle ? AppColors.slate700 : AppColors.brand700);
    final iconColor = isSelected
        ? Colors.white70
        : (neutralStyle ? AppColors.slate500 : AppColors.brand600);

    final style = TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      color: textColor,
    );

    final clean = text.trim();
    final String? syncHit;
    if (lang == 'en' && !DynamicTranslationService.containsDevanagari(clean)) {
      syncHit = AppTranslations.formatDigits(
        AppTranslations.applyTierTerminology(text, 'en'),
        'en',
      );
    } else {
      final cached = DynamicTranslationService.getCachedTranslation(
        text,
        lang,
        isName: isName,
      );
      syncHit = cached != null
          ? AppTranslations.formatDigits(
              AppTranslations.applyTierTerminology(cached, lang),
              lang,
            )
          : null;
    }

    final Widget labelWidget = syncHit != null
        ? Text(syncHit, style: style)
        : AppTranslatedText(
            text,
            targetLanguage: lang,
            isName: isName,
            style: style,
          );

    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: labelWidget),
          const SizedBox(width: 6),
          InkWell(
            onTap: onDeleted,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(Icons.close_rounded, size: 14, color: iconColor),
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return pill;
    return GestureDetector(onTap: onTap, child: pill);
  }
}
