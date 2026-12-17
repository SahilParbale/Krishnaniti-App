import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/translation_service.dart';
import '../../../../core/services/ward_setup_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../providers/language_provider.dart';
import '../../../providers/tenant_provider.dart';

/// Shared responsive Complete Profile configuration widget (Desktop & Mobile).
/// Reads and persists per-tenant fields directly via [wardSetupProvider] -> `tenants.config['ward_setup']`.
class DesktopWardSetupSection extends ConsumerStatefulWidget {
  final VoidCallback? onSaved;
  const DesktopWardSetupSection({super.key, this.onSaved});

  @override
  ConsumerState<DesktopWardSetupSection> createState() => _DesktopWardSetupSectionState();
}

class _DesktopWardSetupSectionState extends ConsumerState<DesktopWardSetupSection> {
  String? _selectedWard;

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
    await ref.read(wardSetupProvider.notifier).updateConfig(next, tenantId: tenantId);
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
    final nextMap = Map<String, List<String>>.from(config.wardSocieties)..[ward] = current;
    _saveConfig(config.copyWith(wardSocieties: nextMap));
  }

  Future<void> _uploadSocietyExcel(WardSetupConfig config, String? activeWard) async {
    final ward = activeWard;
    if (ward == null) return;
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'txt', 'xlsx'],
    );
    if (files.isEmpty || files.first.path == null) return;
    final bytes = await File(files.first.path!).readAsBytes();

    final parsed = WardSetupService.parseSocietyNamesFromBytes(bytes);
    if (parsed.isEmpty) return;

    final current = Set<String>.from(config.wardSocieties[ward] ?? [])..addAll(parsed);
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
    final activeWard = (_selectedWard != null && availableWards.contains(_selectedWard))
        ? _selectedWard
        : (availableWards.isNotEmpty ? availableWards.first : null);
    final societiesForWard =
        activeWard != null ? (config.wardSocieties[activeWard] ?? []) : <String>[];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 520;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Complaint Types
            _buildCard(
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
                    buttonLabel: AppTranslations.pick(lang, en: 'Add Type', mr: 'प्रकार जोडा', hi: 'प्रकार जोड़ें'),
                    onAdd: () => _addType(config),
                    isNarrow: isNarrow,
                  ),
                  const SizedBox(height: 14),
                  if (config.complaintTypes.isEmpty)
                    _emptyHint(AppTranslations.pick(lang, en: 'No complaint types configured yet.', mr: 'अद्याप कोणतेही तक्रार प्रकार नाहीत.', hi: 'अभी तक कोई शिकायत प्रकार नहीं है।'))
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: config.complaintTypes.map((t) {
                        return Chip(
                          label: AppTranslatedText(
                            t,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.brand700,
                            ),
                          ),
                          backgroundColor: AppColors.brand50,
                          side: const BorderSide(color: AppColors.brand200),
                          deleteIconColor: AppColors.brand600,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          onDeleted: () {
                            final next = List<String>.from(config.complaintTypes)..remove(t);
                            _saveConfig(config.copyWith(complaintTypes: next));
                          },
                        );
                      }).toList(),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // 2. Ward Numbers
            _buildCard(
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
                    buttonLabel: AppTranslations.pick(lang, en: 'Add Ward', mr: 'प्रभाग जोडा', hi: 'वार्ड जोड़ें'),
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
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: availableWards.map((w) {
                        final selected = activeWard == w;
                        return InputChip(
                          label: AppTranslatedText(
                            w,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: selected ? Colors.white : AppColors.slate700,
                            ),
                          ),
                          selected: selected,
                          selectedColor: AppColors.brand600,
                          backgroundColor: AppColors.slate50,
                          side: BorderSide(color: selected ? AppColors.brand600 : AppColors.slate200),
                          deleteIconColor: selected ? Colors.white70 : AppColors.slate500,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          onSelected: (_) => setState(() => _selectedWard = w),
                          onDeleted: () {
                            final nextWards = List<String>.from(config.wardNumbers)..remove(w);
                            final nextSocieties = Map<String, List<String>>.from(config.wardSocieties)..remove(w);
                            if (_selectedWard == w) {
                              setState(() => _selectedWard = nextWards.isNotEmpty ? nextWards.first : null);
                            }
                            _saveConfig(config.copyWith(wardNumbers: nextWards, wardSocieties: nextSocieties));
                          },
                        );
                      }).toList(),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // 3. Society Names (Manual or Excel/CSV Upload)
            _buildCard(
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
                        AppTranslations.pick(lang, en: 'Enter society name manually', mr: 'सोसायटीचे नाव लिहा', hi: 'सोसायटी का नाम दर्ज करें'),
                      ),
                      onSubmitted: (_) => _addSocietyManual(config, activeWard),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ElevatedButton.icon(
                          onPressed: activeWard == null ? null : () => _addSocietyManual(config, activeWard),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.brand600,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: Text(AppTranslations.pick(lang, en: 'Add', mr: 'जोडा', hi: 'जोड़ें'), style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        OutlinedButton.icon(
                          onPressed: activeWard == null ? null : () => _uploadSocietyExcel(config, activeWard),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.brand700,
                            side: const BorderSide(color: AppColors.brand200),
                            backgroundColor: AppColors.brand50,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(Icons.upload_file_rounded, size: 18),
                          label: Text(AppTranslations.pick(lang, en: 'Upload CSV', mr: 'CSV अपलोड', hi: 'CSV अपलोड'), style: const TextStyle(fontWeight: FontWeight.w600)),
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
                              AppTranslations.pick(lang, en: 'Enter society name manually', mr: 'सोसायटीचे नाव लिहा', hi: 'सोसायटी का नाम दर्ज करें'),
                            ),
                            onSubmitted: (_) => _addSocietyManual(config, activeWard),
                          ),
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton.icon(
                          onPressed: activeWard == null ? null : () => _addSocietyManual(config, activeWard),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.brand600,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: Text(AppTranslations.pick(lang, en: 'Add', mr: 'जोडा', hi: 'जोड़ें'), style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          onPressed: activeWard == null ? null : () => _uploadSocietyExcel(config, activeWard),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.brand700,
                            side: const BorderSide(color: AppColors.brand200),
                            backgroundColor: AppColors.brand50,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
                    _emptyHint(AppTranslations.pick(lang, en: 'Add and select a ward number above first.', mr: 'प्रथम वर प्रभाग क्रमांक जोडा व निवडा.', hi: 'पहले ऊपर वार्ड नंबर जोड़ें और चुनें।'))
                  else if (societiesForWard.isEmpty)
                    _emptyHint(AppTranslations.pick(lang, en: 'No societies added for this ward yet. Add one manually or upload a CSV/Excel file.', mr: 'या प्रभागासाठी अद्याप कोणतीही सोसायटी जोडलेली नाही.', hi: 'इस वार्ड के लिए अभी तक कोई सोसायटी नहीं जोड़ी गई है।'))
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: societiesForWard.map((s) {
                        return Chip(
                          label: AppTranslatedText(
                            s,
                            isName: true,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.slate700,
                            ),
                          ),
                          backgroundColor: AppColors.slate50,
                          side: const BorderSide(color: AppColors.slate200),
                          deleteIconColor: AppColors.slate500,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          onDeleted: () {
                            final nextList = List<String>.from(societiesForWard)..remove(s);
                            final nextMap = Map<String, List<String>>.from(config.wardSocieties)
                              ..[activeWard] = nextList;
                            _saveConfig(config.copyWith(wardSocieties: nextMap));
                          },
                        );
                      }).toList(),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _buildListSetupCard(
              keyName: 'letterTypes',
              icon: Icons.description_outlined,
              title: AppTranslations.pick(
                lang,
                en: 'Letters — Letter Types',
                mr: 'पत्र व्यवहार — पत्रांचे प्रकार',
                hi: 'पत्र व्यवहार — पत्र प्रकार',
              ),
              subtitle: AppTranslations.pick(
                lang,
                en: 'Manage letter categories for Inward & Outward registers.',
                mr: 'आवक आणि जावक नोंदणीसाठी पत्रांचे प्रकार व्यवस्थापित करा.',
                hi: 'आवक और जावक रजिस्टर के लिए पत्र श्रेणियाँ प्रबंधित करें।',
              ),
              hint: AppTranslations.pick(
                lang,
                en: 'Add letter type (e.g. Residence Certificate)',
                mr: 'पत्राचा प्रकार जोडा (उदा. रहिवासी दाखला)',
                hi: 'पत्र प्रकार जोड़ें (जैसे निवास प्रमाण पत्र)',
              ),
              items: config.letterTypes,
              isNarrow: isNarrow,
              onUpdate: (next) => _saveConfig(config.copyWith(letterTypes: next)),
            ),
            const SizedBox(height: 18),
            _buildListSetupCard(
              keyName: 'visitPurposes',
              icon: Icons.people_outline_rounded,
              title: AppTranslations.pick(
                lang,
                en: 'Visitor Log — Purpose of Visit',
                mr: 'आगंतुक नोंद — भेटीचा उद्देश',
                hi: 'आगंतुक लॉग — आने का उद्देश्य',
              ),
              subtitle: AppTranslations.pick(
                lang,
                en: 'Define standard visit purposes for the office visitor log.',
                mr: 'कार्यालयातील आगंतुक नोंदीसाठी भेटीचे उद्देश ठरवा.',
                hi: 'कार्यालय आगंतुक लॉग के लिए मानक उद्देश्य निर्धारित करें।',
              ),
              hint: AppTranslations.pick(
                lang,
                en: 'Add visit purpose (e.g. Scheme Inquiry)',
                mr: 'भेटीचा उद्देश जोडा (उदा. योजना माहिती)',
                hi: 'उद्देश्य जोड़ें (जैसे योजना जानकारी)',
              ),
              items: config.visitPurposes,
              isNarrow: isNarrow,
              onUpdate: (next) => _saveConfig(config.copyWith(visitPurposes: next)),
            ),
            const SizedBox(height: 18),
            _buildListSetupCard(
              keyName: 'schemeCategories',
              icon: Icons.assignment_turned_in_outlined,
              title: AppTranslations.pick(
                lang,
                en: 'Government Schemes — Categories',
                mr: 'शासकीय योजना — श्रेणी',
                hi: 'सरकारी योजनाएं — श्रेणियाँ',
              ),
              subtitle: AppTranslations.pick(
                lang,
                en: 'Define scheme categories for filtering and reporting.',
                mr: 'योजना शोधण्यासाठी व अहवालासाठी श्रेणी ठरवा.',
                hi: 'फ़िल्टर और रिपोर्टिंग के लिए योजना श्रेणियाँ निर्धारित करें।',
              ),
              hint: AppTranslations.pick(
                lang,
                en: 'Add scheme category (e.g. Housing)',
                mr: 'योजना श्रेणी जोडा (उदा. घरकुल)',
                hi: 'योजना श्रेणी जोड़ें (जैसे आवास)',
              ),
              items: config.schemeCategories,
              isNarrow: isNarrow,
              onUpdate: (next) => _saveConfig(config.copyWith(schemeCategories: next)),
            ),
            const SizedBox(height: 18),
            _buildListSetupCard(
              keyName: 'meetingTypes',
              icon: Icons.menu_book_rounded,
              title: AppTranslations.pick(
                lang,
                en: 'GB Register — Meeting Types',
                mr: 'जीबी रजिस्टर — सभा प्रकार',
                hi: 'जीबी रजिस्टर — बैठक प्रकार',
              ),
              subtitle: AppTranslations.pick(
                lang,
                en: 'Uses your Ward Numbers above. Define meeting types here.',
                mr: 'वरील प्रभाग क्रमांक वापरते. येथे सभेचे प्रकार ठरवा.',
                hi: 'ऊपर दिए गए वार्ड नंबर का उपयोग करता है। यहाँ बैठक प्रकार तय करें।',
              ),
              hint: AppTranslations.pick(
                lang,
                en: 'Add meeting type (e.g. General Body)',
                mr: 'सभेचा प्रकार जोडा (उदा. सर्वसाधारण सभा)',
                hi: 'बैठक प्रकार जोड़ें (जैसे सामान्य सभा)',
              ),
              items: config.meetingTypes,
              isNarrow: isNarrow,
              onUpdate: (next) => _saveConfig(config.copyWith(meetingTypes: next)),
            ),
            const SizedBox(height: 18),
            _buildListSetupCard(
              keyName: 'officeDepartments',
              icon: Icons.account_balance_rounded,
              title: AppTranslations.pick(
                lang,
                en: 'Government Office — Departments',
                mr: 'शासकीय कार्यालय — विभाग',
                hi: 'सरकारी कार्यालय — विभाग',
              ),
              subtitle: AppTranslations.pick(
                lang,
                en: 'Define municipal and government office departments.',
                mr: 'महापालिका व शासकीय कार्यालयांचे विभाग निश्चित करा.',
                hi: 'नगर निगम और सरकारी कार्यालय विभाग निर्धारित करें।',
              ),
              hint: AppTranslations.pick(
                lang,
                en: 'Add department (e.g. Water)',
                mr: 'विभाग जोडा (उदा. पाणी पुरवठा)',
                hi: 'विभाग जोड़ें (जैसे जल विभाग)',
              ),
              items: config.officeDepartments,
              isNarrow: isNarrow,
              onUpdate: (next) => _saveConfig(config.copyWith(officeDepartments: next)),
            ),
            const SizedBox(height: 18),
            _buildListSetupCard(
              keyName: 'eventTypes',
              icon: Icons.calendar_today_rounded,
              title: AppTranslations.pick(
                lang,
                en: 'Events & Invites — Event Types',
                mr: 'कार्यक्रम व आमंत्रणे — कार्यक्रम प्रकार',
                hi: 'कार्यक्रम और निमंत्रण — कार्यक्रम प्रकार',
              ),
              subtitle: AppTranslations.pick(
                lang,
                en: 'Define event categories for ward programs and invitations.',
                mr: 'प्रभागातील कार्यक्रम आणि आमंत्रणांसाठी प्रकार ठरवा.',
                hi: 'वार्ड कार्यक्रमों और निमंत्रणों के लिए श्रेणियाँ तय करें।',
              ),
              hint: AppTranslations.pick(
                lang,
                en: 'Add event type (e.g. Health)',
                mr: 'कार्यक्रम प्रकार जोडा (उदा. आरोग्य)',
                hi: 'कार्यक्रम प्रकार जोड़ें (जैसे स्वास्थ्य)',
              ),
              items: config.eventTypes,
              isNarrow: isNarrow,
              onUpdate: (next) => _saveConfig(config.copyWith(eventTypes: next)),
            ),
            const SizedBox(height: 18),
            _buildListSetupCard(
              keyName: 'galleryCategories',
              icon: Icons.collections_outlined,
              title: AppTranslations.pick(
                lang,
                en: 'Gallery & Media — Image Categories',
                mr: 'गॅलरी व मीडिया — फोटो प्रकार',
                hi: 'गैलरी और मीडिया — छवि श्रेणियाँ',
              ),
              subtitle: AppTranslations.pick(
                lang,
                en: 'Define photo and media categories for the gallery.',
                mr: 'गॅलरीसाठी फोटो व मीडिया श्रेणी ठरवा.',
                hi: 'गैलरी के लिए फोटो और मीडिया श्रेणियाँ निर्धारित करें।',
              ),
              hint: AppTranslations.pick(
                lang,
                en: 'Add image category (e.g. Development)',
                mr: 'फोटो प्रकार जोडा (उदा. विकासकामे)',
                hi: 'छवि श्रेणी जोड़ें (जैसे विकास)',
              ),
              items: config.galleryCategories,
              isNarrow: isNarrow,
              onUpdate: (next) => _saveConfig(config.copyWith(galleryCategories: next)),
            ),
            const SizedBox(height: 18),
            _buildListSetupCard(
              keyName: 'ngoTypes',
              icon: Icons.corporate_fare_rounded,
              title: AppTranslations.pick(
                lang,
                en: 'NGO & Mandals — Organization Types',
                mr: 'एनजीओ व मंडळे — संस्था प्रकार',
                hi: 'एनजीओ और मंडल — संगठन प्रकार',
              ),
              subtitle: AppTranslations.pick(
                lang,
                en: 'Define types of NGOs, Mandals, and Trusts.',
                mr: 'संस्था, मंडळे व ट्रस्टचे प्रकार ठरवा.',
                hi: 'एनजीओ, मंडल और ट्रस्ट के प्रकार निर्धारित करें।',
              ),
              hint: AppTranslations.pick(
                lang,
                en: 'Add NGO type (e.g. Trust)',
                mr: 'संस्था प्रकार जोडा (उदा. ट्रस्ट)',
                hi: 'संगठन प्रकार जोड़ें (जैसे ट्रस्ट)',
              ),
              items: config.ngoTypes,
              isNarrow: isNarrow,
              onUpdate: (next) => _saveConfig(config.copyWith(ngoTypes: next)),
            ),
            const SizedBox(height: 18),
            _buildListSetupCard(
              keyName: 'voterFormTypes',
              icon: Icons.how_to_vote_outlined,
              title: AppTranslations.pick(
                lang,
                en: 'Voter Forms — Form Types',
                mr: 'मतदार अर्ज — अर्जांचे प्रकार',
                hi: 'मतदाता फॉर्म — फॉर्म प्रकार',
              ),
              subtitle: AppTranslations.pick(
                lang,
                en: 'Define election/voter form types.',
                mr: 'निवडणूक व मतदार नोंदणी अर्जांचे प्रकार ठरवा.',
                hi: 'चुनाव / मतदाता फॉर्म प्रकार निर्धारित करें।',
              ),
              hint: AppTranslations.pick(
                lang,
                en: 'Add form type (e.g. Form 6)',
                mr: 'अर्ज प्रकार जोडा (उदा. फॉर्म ६)',
                hi: 'फॉर्म प्रकार जोड़ें (जैसे फॉर्म 6)',
              ),
              items: config.voterFormTypes,
              isNarrow: isNarrow,
              onUpdate: (next) => _saveConfig(config.copyWith(voterFormTypes: next)),
            ),
            const SizedBox(height: 18),
            _buildListSetupCard(
              keyName: 'wardAreas',
              icon: Icons.query_stats_rounded,
              title: AppTranslations.pick(
                lang,
                en: 'Analysis & Strategy — Ward Areas',
                mr: 'विश्लेषण व रणनीती — प्रभाग भाग / वसाहती',
                hi: 'विश्लेषण और रणनीति — वार्ड क्षेत्र',
              ),
              subtitle: AppTranslations.pick(
                lang,
                en: 'Define ward areas/localities for strategic analysis.',
                mr: 'रणनीतिक विश्लेषणासाठी प्रभागातील भाग व वसाहती ठरवा.',
                hi: 'रणनीतिक विश्लेषण के लिए वार्ड क्षेत्र / मोहल्ले तय करें।',
              ),
              hint: AppTranslations.pick(
                lang,
                en: 'Add ward area / locality',
                mr: 'प्रभाग भाग / वसाहत जोडा',
                hi: 'वार्ड क्षेत्र / इलाका जोड़ें',
              ),
              items: config.wardAreas,
              isNarrow: isNarrow,
              onUpdate: (next) => _saveConfig(config.copyWith(wardAreas: next)),
            ),
          ],
        );
      },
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
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(buttonLabel, style: const TextStyle(fontWeight: FontWeight.w600)),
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
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(buttonLabel, style: const TextStyle(fontWeight: FontWeight.w600)),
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
    required String keyName,
    required IconData icon,
    required String title,
    required String subtitle,
    required String hint,
    required List<String> items,
    required bool isNarrow,
    required ValueChanged<List<String>> onUpdate,
  }) {
    final lang = ref.watch(appLanguageProvider);
    final ctrl = _ctrlFor(keyName);
    void addItem() {
      final val = ctrl.text.trim();
      if (val.isEmpty || items.contains(val)) return;
      ctrl.clear();
      onUpdate([...items, val]);
    }

    return _buildCard(
      icon: icon,
      title: title,
      subtitle: subtitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildAddRow(
            ctrl: ctrl,
            hint: hint,
            buttonLabel: AppTranslations.pick(lang, en: 'Add', mr: 'जोडा', hi: 'जोड़ें'),
            onAdd: addItem,
            isNarrow: isNarrow,
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: items.map((item) {
              return Chip(
                label: AppTranslatedText(
                  item,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.brand700,
                  ),
                ),
                backgroundColor: AppColors.brand50,
                side: const BorderSide(color: AppColors.brand200),
                deleteIconColor: AppColors.brand600,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                onDeleted: () => onUpdate(List<String>.from(items)..remove(item)),
              );
            }).toList(),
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
                      style: const TextStyle(fontSize: 12.5, color: AppColors.slate500),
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
