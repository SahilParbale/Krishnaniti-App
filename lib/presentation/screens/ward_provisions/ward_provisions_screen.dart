import 'package:flutter/material.dart';
import 'package:nagarsevak_mobile/core/services/form_draft_service.dart';
import 'package:nagarsevak_mobile/presentation/providers/tenant_provider.dart';
import 'package:nagarsevak_mobile/presentation/widgets/draft_status_banner.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/models/ward_provision_model.dart';
import '../../../data/repositories/ward_provisions_repository.dart';
import '../../navigation/app_drawer.dart';
import '../../../core/localization/app_translations.dart';
import '../../../core/services/realtime_sync_service.dart';
import '../../../core/services/translation_service.dart';
import '../../providers/language_provider.dart';
import '../../widgets/app_modal_sheet.dart';
import '../../widgets/app_required_fields_dialog.dart';
import '../../widgets/app_date_picker.dart';
import '../../widgets/app_dropdown.dart';
import '../../widgets/app_filter_pickers.dart';
import '../../widgets/app_pdf_button.dart';
import '../../widgets/app_load_more_footer.dart';
import '../../widgets/app_shimmer_card.dart';
import '../../desktop/common/desktop_responsive.dart';
import 'ward_provision_report_generator.dart';

/// WardProvisions Screen matching EXACTLY the web page:
/// Nagarsevak-Managment/src/pages/ward/WardProvisions.tsx
class WardProvisionsScreen extends ConsumerStatefulWidget {
  const WardProvisionsScreen({super.key});

  @override
  ConsumerState<WardProvisionsScreen> createState() => _WardProvisionsScreenState();
}

class _WardProvisionsScreenState extends ConsumerState<WardProvisionsScreen>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['ward_provisions'];

  @override
  void onRealtimeSync() => _loadProvisions(showLoading: false);
  String _year = '2024-2025';
  String? _viewModeState; // 'grid' | 'table'
  String get _viewMode => _viewModeState ?? 'grid';
  set _viewMode(String val) => _viewModeState = val;

  String? _statusFilterState;
  String get _statusFilter => _statusFilterState ?? 'All';
  set _statusFilter(String val) => _statusFilterState = val;

  String? _areaFilterState;
  String get _areaFilter => _areaFilterState ?? '';
  set _areaFilter(String val) => _areaFilterState = val;

  TextEditingController? _searchCtrlState;
  TextEditingController get _searchCtrl =>
      _searchCtrlState ??= TextEditingController();

  bool _loading = true;
  List<WardProvisionModel> _provisions = [];
  int _displayedLimit = 20;

  @override
  void dispose() {
    _searchCtrlState?.dispose();
    super.dispose();
  }

  List<WardProvisionModel> get _filteredProvisions {
    final q = AppTranslations.normalizeAsciiDigits(_searchCtrl.text.trim())
        .toLowerCase();
    final lang = ref.read(appLanguageProvider);
    return _provisions.where((p) {
      if (_statusFilter != 'All') {
        final normItem =
            p.status.toLowerCase().replaceAll('_', '').replaceAll(' ', '');
        final normFilter =
            _statusFilter.toLowerCase().replaceAll('_', '').replaceAll(' ', '');
        if (normItem != normFilter) return false;
      }
      if (_areaFilter.isNotEmpty) {
        if (p.area.trim().toLowerCase() != _areaFilter.trim().toLowerCase()) {
          return false;
        }
      }
      if (q.isNotEmpty) {
        final cachedTitle =
            (DynamicTranslationService.getCachedTranslation(p.title, lang) ??
                    '')
                .toLowerCase();
        final cachedArea = AppTranslations.getAreaName(p.area, lang).toLowerCase();
        final matches = p.title.toLowerCase().contains(q) ||
            cachedTitle.contains(q) ||
            p.description.toLowerCase().contains(q) ||
            p.category.toLowerCase().contains(q) ||
            p.area.toLowerCase().contains(q) ||
            cachedArea.contains(q) ||
            p.letterReference.toLowerCase().contains(q);
        if (!matches) return false;
      }
      return true;
    }).toList();
  }

  List<WardProvisionModel> get _visibleProvisions =>
      _filteredProvisions.take(_displayedLimit).toList();

  List<MapEntry<String, int>> get _uniqueAreaCounts {
    final counts = <String, int>{};
    for (final p in _provisions) {
      final area = p.area.trim();
      if (area.isEmpty) continue;
      counts[area] = (counts[area] ?? 0) + 1;
    }
    final list = counts.entries.toList()
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));
    return list;
  }

  bool get _hasActiveFilters =>
      _statusFilter != 'All' ||
      _areaFilter.isNotEmpty ||
      _searchCtrl.text.trim().isNotEmpty;

  void _clearAllFilters() {
    setState(() {
      _statusFilter = 'All';
      _areaFilter = '';
      _searchCtrl.clear();
      _displayedLimit = 20;
    });
  }

  void _openAreaPicker(String lang) {
    AppAreaPickerSheet.show(
      context: context,
      initialArea: _areaFilter,
      areas: _uniqueAreaCounts,
      lang: lang,
      onSelect: (selected) {
        setState(() {
          _areaFilter = selected ?? '';
          _displayedLimit = 20;
        });
      },
    );
  }

  @override
  void initState() {
    super.initState();
    _loadProvisions();
  }

  Future<void> _loadProvisions({bool showLoading = true}) async {
    if (showLoading) setState(() => _loading = true);
    try {
      final repo = ref.read(wardProvisionsRepoProvider);
      final data = await repo.getProvisions(year: _year);
      if (mounted) {
        setState(() {
          _provisions = data;
          _loading = false;
          _displayedLimit = 20;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _provisions = [];
          _loading = false;
        });
      }
    }
  }

  String _formatCurrency(double? amount, String lang) {
    return AppTranslations.formatCurrency(amount ?? 0, lang);
  }

  String _formatProvDate(String raw, String lang) {
    final parsed = DateTime.tryParse(raw.trim());
    if (parsed != null) {
      return AppTranslations.formatDate(parsed, lang, pattern: 'dd MMM yyyy');
    }
    return AppTranslations.formatDigits(raw, lang);
  }

  Color _getStatusBg(String status) {
    switch (status) {
      case 'Approved':
        return const Color(0xFFF0F9FF);
      case 'Partially Approved':
        return const Color(0xFFEFF6FF);
      case 'Rejected':
        return const Color(0xFFF1F5F9);
      default:
        return const Color(0xFFF8FAFC);
    }
  }

  Color _getStatusTextColor(String status) {
    switch (status) {
      case 'Approved':
        return const Color(0xFF0369A1);
      case 'Partially Approved':
        return const Color(0xFF1D4ED8);
      case 'Rejected':
        return const Color(0xFF475569);
      default:
        return const Color(0xFF334155);
    }
  }

  Color _getStatusBorderColor(String status) {
    switch (status) {
      case 'Approved':
        return const Color(0xFFBAE6FD);
      case 'Partially Approved':
        return const Color(0xFFBFDBFE);
      case 'Rejected':
        return const Color(0xFFCBD5E1);
      default:
        return const Color(0xFFCBD5E1);
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case 'Approved':
      case 'Partially Approved':
        return Icons.check_circle_outline_rounded;
      case 'Rejected':
        return Icons.cancel_outlined;
      default:
        return Icons.access_time_rounded;
    }
  }

  String _getStatusText(String status, String lang) =>
      AppTranslations.getStatus(status, lang);

  Widget _fieldLabel(String text, {bool isRequired = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: RichText(
        text: TextSpan(
          text: text,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Color(0xFF334155),
          ),
          children: isRequired
              ? const [
                  TextSpan(
                    text: ' *',
                    style: TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ]
              : [],
        ),
      ),
    );
  }

  InputDecoration _inputDec({String? hintText, Widget? prefixIcon, Widget? suffixIcon, String? prefixText}) {
    return InputDecoration(
      hintText: hintText,
      prefixText: prefixText,
      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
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

  // Add Provision Request Modal matching WardProvisions.tsx lines 347-456
  void _openAddModal() {
    final lang = ref.read(appLanguageProvider);
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final reqAmtCtrl = TextEditingController();
    final catCtrl = TextEditingController();
    final areaCtrl = TextEditingController();
    final refCtrl = TextEditingController();
    DateTime selectedDate = DateTime.now();
    String finYear = _year;
    bool isSaving = false;

    final initialDateIso = selectedDate.toIso8601String();
    final initialYear = finYear;
    final draft = FormDraftBinding(
      draftKey: 'provision_form',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'title': titleCtrl,
        'desc': descCtrl,
        'reqAmt': reqAmtCtrl,
        'cat': catCtrl,
        'area': areaCtrl,
        'ref': refCtrl,
      },
      extraValues: () => {
        'selectedDate': selectedDate.toIso8601String(),
        'finYear': finYear,
      },
      restoreExtra: (extra) {
        final d = DateTime.tryParse(extra['selectedDate']?.toString() ?? '');
        if (d != null) selectedDate = d;
        if (extra['finYear'] is String && extra['finYear'].toString().isNotEmpty) {
          finYear = extra['finYear'].toString();
        }
      },
      hasExtraChanges: () =>
          selectedDate.toIso8601String() != initialDateIso || finYear != initialYear,
      resetExtra: () {
        selectedDate = DateTime.tryParse(initialDateIso) ?? DateTime.now();
        finYear = initialYear;
      },
    );
    draft.attachAndRestore();
    var modalAlive = true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (stCtx, setModalState) {
            draft.onChanged = () {
              if (modalAlive && stCtx.mounted) setModalState(() {});
            };
            final dateStr =
                '${selectedDate.year}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}';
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
                  // 1. FIXED HEADER
                  AppModalHeader(
                    icon: Icons.account_balance_wallet_rounded,
                    title: AppTranslations.t('ward_provision.add_request', lang: lang),
                    subtitle: AppTranslations.pick(
                      lang,
                      en: 'Record civic budget provision and funding requests',
                      mr: 'प्रभागातील प्रस्तावित कामांसाठी तरतूद मागणी नोंदवा',
                      hi: 'वार्ड के प्रस्तावित कार्यों के लिए बजट प्रावधान दर्ज करें',
                    ),
                    onClose: () => Navigator.pop(sheetCtx),
                  ),
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        16,
                        16,
                        16 + MediaQuery.of(sheetCtx).viewInsets.bottom,
                      ),
                      children: [
                        DraftStatusBanner(
                          visible: draft.hasDraft,
                          lang: lang,
                          onClear: () => draft.clearDraft(),
                        ),
                        // 1. Title *
                        _fieldLabel(
                          AppTranslations.t('ward_provision.form_title', lang: lang),
                          isRequired: true,
                        ),
                        TextField(
                          controller: titleCtrl,
                          decoration: _inputDec(
                            hintText: AppTranslations.pick(
                              lang,
                              en: 'Enter project name...',
                              mr: 'प्रकल्प / कामाचे नाव प्रविष्ट करा...',
                              hi: 'परियोजना का नाम दर्ज करें...',
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // 2. Requested Amount * & Date * side-by-side
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _fieldLabel(
                                    AppTranslations.t('ward_provision.form_amount', lang: lang),
                                    isRequired: true,
                                  ),
                                  TextField(
                                    controller: reqAmtCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: _inputDec(
                                      prefixText: '₹ ',
                                      hintText: AppTranslations.pick(lang, en: 'e.g. 2500000', mr: 'उदा. २५०००००', hi: 'उदा. २५०००००'),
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
                                  _fieldLabel(
                                    AppTranslations.t('ward_provision.col_date', lang: lang),
                                    isRequired: true,
                                  ),
                                  InkWell(
                                    onTap: () async {
                                      final picked = await showThemedDatePicker(
                                        context: sheetCtx,
                                        initialDate: selectedDate,
                                        firstDate: DateTime(2020),
                                        lastDate: DateTime(2030),
                                      );
                                      if (picked != null) {
                                        setModalState(() => selectedDate = picked);
                                        draft.notifyChanged();
                                      }
                                    },
                                    borderRadius: BorderRadius.circular(10),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: const Color(0xFFCBD5E1)),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(Icons.calendar_today_rounded, size: 15, color: Color(0xFF0284C7)),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              AppTranslations.formatDate(selectedDate, lang, pattern: 'dd MMM yyyy'),
                                              style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A)),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // 3. Category * & Area * side-by-side
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _fieldLabel(
                                    AppTranslations.t('ward_provision.form_category', lang: lang),
                                    isRequired: true,
                                  ),
                                  TextField(
                                    controller: catCtrl,
                                    decoration: _inputDec(
                                      hintText: AppTranslations.pick(
                                        lang,
                                        en: 'e.g. Roads, Water',
                                        mr: 'उदा. रस्ते, पाणी',
                                        hi: 'उदा. सड़क, पानी',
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
                                  _fieldLabel(
                                    AppTranslations.t('ward_provision.form_area', lang: lang),
                                    isRequired: true,
                                  ),
                                  TextField(
                                    controller: areaCtrl,
                                    decoration: _inputDec(
                                      hintText: AppTranslations.pick(
                                        lang,
                                        en: 'Enter Area / Ward Sector',
                                        mr: 'उदा. शनिवार पेठ',
                                        hi: 'क्षेत्र / सेक्टर दर्ज करें',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // 4. Financial Year & Letter Reference * side-by-side
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: AppDropdownFormField<String>(
                                label: AppTranslations.t('ward_provision.form_year', lang: lang),
                                value: finYear,
                                items: const [
                                  DropdownMenuItem(value: '2024-2025', child: Text('2024-2025', style: TextStyle(fontSize: 13))),
                                  DropdownMenuItem(value: '2023-2024', child: Text('2023-2024', style: TextStyle(fontSize: 13))),
                                ],
                                onChanged: (val) {
                                  if (val != null) {
                                    setModalState(() => finYear = val);
                                    draft.notifyChanged();
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _fieldLabel(
                                    AppTranslations.t('ward_provision.form_letter_ref', lang: lang),
                                    isRequired: true,
                                  ),
                                  TextField(
                                    controller: refCtrl,
                                    decoration: _inputDec(
                                      hintText: AppTranslations.pick(
                                        lang,
                                        en: 'Letter No / Registry ID',
                                        mr: 'पत्र क्र. / नोंदणी आयडी',
                                        hi: 'पत्र संख्या / पंजीकरण आईडी',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // 5. Description (optional)
                        _fieldLabel(
                          AppTranslations.t('ward_provision.form_desc', lang: lang),
                        ),
                        TextField(
                          controller: descCtrl,
                          maxLines: 3,
                          decoration: _inputDec(
                            hintText: AppTranslations.pick(
                              lang,
                              en: 'Brief details about the requirement...',
                              mr: 'गरजेबद्दल थोडक्यात तपशील...',
                              hi: 'आवश्यकता के बारे में संक्षिप्त विवरण...',
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),

                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0284C7),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              elevation: 0,
                            ),
                            icon: isSaving
                                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                : const Icon(Icons.check_circle_outline_rounded, size: 20),
                            label: Text(
                              AppTranslations.t('budget.save_btn', lang: lang),
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            onPressed: isSaving
                                ? null
                                : () async {
                                    final title = titleCtrl.text.trim();
                                    final normalizedAmt = AppTranslations.normalizeAsciiDigits(reqAmtCtrl.text.trim());
                                    final parsedAmt = double.tryParse(normalizedAmt);
                                    final cat = catCtrl.text.trim();
                                    final area = areaCtrl.text.trim();
                                    final letterRef = refCtrl.text.trim();

                                    final ok = await validateAndShowRequiredPopup(
                                      sheetCtx,
                                      lang: lang,
                                      fields: [
                                        RequiredFieldCheck(
                                          AppTranslations.t('ward_provision.form_title', lang: lang),
                                          title.isEmpty,
                                        ),
                                        RequiredFieldCheck(
                                          AppTranslations.t('ward_provision.form_amount', lang: lang),
                                          parsedAmt == null,
                                        ),
                                        RequiredFieldCheck(
                                          AppTranslations.t('ward_provision.form_category', lang: lang),
                                          cat.isEmpty,
                                        ),
                                        RequiredFieldCheck(
                                          AppTranslations.t('ward_provision.form_area', lang: lang),
                                          area.isEmpty,
                                        ),
                                        RequiredFieldCheck(
                                          AppTranslations.t('ward_provision.form_letter_ref', lang: lang),
                                          letterRef.isEmpty,
                                        ),
                                      ],
                                    );
                                    if (!ok || parsedAmt == null) return;

                                    setModalState(() => isSaving = true);
                                    try {
                                      final newProv = WardProvisionModel(
                                        id: 'prov-${DateTime.now().millisecondsSinceEpoch}',
                                        title: title,
                                        description: descCtrl.text.trim(),
                                        requestedAmount: parsedAmt,
                                        sanctionedAmount: null,
                                        requestedDate: dateStr,
                                        sanctionedDate: null,
                                        status: 'Pending',
                                        financialYear: finYear,
                                        category: cat,
                                        area: area,
                                        letterReference: letterRef,
                                      );

                                      final repo = ref.read(wardProvisionsRepoProvider);
                                      await repo.addProvision(newProv);
                                      await draft.markSubmitted();
                                      if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                                      await _loadProvisions(showLoading: false);
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(AppTranslations.t('ward_provision.success_add', lang: lang)),
                                            backgroundColor: const Color(0xFF0284C7),
                                          ),
                                        );
                                      }
                                    } catch (e) {
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text('Failed to add provision request: $e'),
                                            backgroundColor: const Color(0xFFDC2626),
                                          ),
                                        );
                                      }
                                    } finally {
                                      if (stCtx.mounted) setModalState(() => isSaving = false);
                                    }
                                  },
                          ),
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      modalAlive = false;
      draft.dispose();
    });
  }

  // Update Sanction Modal matching WardProvisions.tsx lines 460-540
  void _openUpdateModal(WardProvisionModel item) {
    final lang = ref.read(appLanguageProvider);
    final sancAmtCtrl = TextEditingController(text: (item.sanctionedAmount ?? item.requestedAmount).toStringAsFixed(0));
    final areaCtrl = TextEditingController(text: item.area);
    final now = DateTime.now();
    final sancDateCtrl = TextEditingController(
      text: item.sanctionedDate ??
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
    );
    String status = item.status == 'Pending' ? 'Approved' : item.status;

    final initialStatus = status;
    final updateDraft = FormDraftBinding(
      draftKey: 'provision_sanction_${item.id}',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'sancAmt': sancAmtCtrl,
        'area': areaCtrl,
        'sancDate': sancDateCtrl,
      },
      extraValues: () => {'status': status},
      restoreExtra: (extra) {
        if (extra['status'] is String && extra['status'].toString().isNotEmpty) {
          status = extra['status'].toString();
        }
      },
      hasExtraChanges: () => status != initialStatus,
      resetExtra: () => status = initialStatus,
    );
    updateDraft.attachAndRestore();
    var updateAlive = true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (stCtx, setModalState) {
            updateDraft.onChanged = () {
              if (updateAlive && stCtx.mounted) setModalState(() {});
            };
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
                children: [
                  // 1. FIXED HEADER
                  AppModalHeader(
                    icon: Icons.verified_rounded,
                    title: AppTranslations.pick(
                      lang,
                      en: 'Update Sanction Details',
                      mr: 'मंजुरी तपशील अद्यतनित करा',
                      hi: 'स्वीकृति विवरण अपडेट करें',
                    ),
                    subtitle: DynamicTranslationService.getCachedTranslation(item.title, lang) ?? item.title,
                    onClose: () => Navigator.pop(sheetCtx),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        DraftStatusBanner(
                          visible: updateDraft.hasDraft,
                          lang: lang,
                          onClear: () => updateDraft.clearDraft(),
                        ),
                        // Project overview card
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppTranslations.pick(lang, en: 'PROJECT', mr: 'प्रकल्प / काम', hi: 'परियोजना / कार्य'),
                                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8)),
                              ),
                              const SizedBox(height: 3),
                              AppTranslatedText(
                                item.title,
                                targetLanguage: lang,
                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${AppTranslations.pick(lang, en: "Requested", mr: "मागणी रक्कम", hi: "अपेक्षित राशि")}: ${_formatCurrency(item.requestedAmount, lang)}',
                                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Sanctioned Amount & Sanctioned Date side-by-side
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _fieldLabel(
                                    AppTranslations.pick(
                                      lang,
                                      en: 'Sanctioned Amount (₹)',
                                      mr: 'मंजूर रक्कम (₹)',
                                      hi: 'स्वीकृत राशि (₹)',
                                    ),
                                    isRequired: true,
                                  ),
                                  TextField(
                                    controller: sancAmtCtrl,
                                    keyboardType: TextInputType.number,
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                                    decoration: _inputDec(
                                      prefixText: '₹ ',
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
                                  _fieldLabel(
                                    AppTranslations.pick(
                                      lang,
                                      en: 'Sanctioned Date',
                                      mr: 'मंजूर तारीख',
                                      hi: 'स्वीकृति तिथि',
                                    ),
                                    isRequired: true,
                                  ),
                                  TextField(
                                    controller: sancDateCtrl,
                                    decoration: _inputDec(
                                      hintText: 'YYYY-MM-DD',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Area
                        _fieldLabel(
                          AppTranslations.pick(
                            lang,
                            en: 'Area / Ward Sector',
                            mr: 'परिसर / प्रभाग भाग',
                            hi: 'क्षेत्र / वार्ड सेक्टर',
                          ),
                          isRequired: true,
                        ),
                        TextField(
                          controller: areaCtrl,
                          decoration: _inputDec(),
                        ),
                        const SizedBox(height: 14),

                        // Status Choices
                        _fieldLabel(
                          AppTranslations.pick(
                            lang,
                            en: 'Approval Status',
                            mr: 'मंजुरी स्थिती',
                            hi: 'स्वीकृति स्थिति',
                          ),
                          isRequired: true,
                        ),
                        GridView.count(
                          crossAxisCount: 2,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 2.8,
                          children: ['Approved', 'Partially Approved', 'Pending', 'Rejected'].map((s) {
                            final isSel = status == s;
                            return InkWell(
                              onTap: () {
                                setModalState(() => status = s);
                                updateDraft.notifyChanged();
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: isSel ? const Color(0xFF0284C7) : Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: isSel ? const Color(0xFF0284C7) : const Color(0xFFCBD5E1)),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  _getStatusText(s, lang),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: isSel ? Colors.white : const Color(0xFF334155),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 24),

                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0284C7),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              elevation: 0,
                            ),
                            icon: const Icon(Icons.check_circle_outline_rounded, size: 20),
                            label: Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Update Sanction',
                                mr: 'मंजुरी अद्यतनित करा',
                                hi: 'स्वीकृति अपडेट करें',
                              ),
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            onPressed: () async {
                              final normalizedSancAmt = AppTranslations.normalizeAsciiDigits(sancAmtCtrl.text.trim());
                              final parsedSancAmt = double.tryParse(normalizedSancAmt);
                              final ok = await validateAndShowRequiredPopup(
                                sheetCtx,
                                lang: lang,
                                fields: [
                                  RequiredFieldCheck(
                                    AppTranslations.pick(lang, en: 'Sanctioned Amount (₹)', mr: 'मंजूर रक्कम (₹)', hi: 'स्वीकृत राशि (₹)'),
                                    parsedSancAmt == null,
                                  ),
                                  RequiredFieldCheck(
                                    AppTranslations.pick(lang, en: 'Sanctioned Date', mr: 'मंजूर तारीख', hi: 'स्वीकृति तिथि'),
                                    sancDateCtrl.text.trim().isEmpty,
                                  ),
                                  RequiredFieldCheck(
                                    AppTranslations.pick(lang, en: 'Area / Ward Sector', mr: 'परिसर / प्रभाग भाग', hi: 'क्षेत्र / वार्ड सेक्टर'),
                                    areaCtrl.text.trim().isEmpty,
                                  ),
                                ],
                              );
                              if (!ok) return;
                              final updated = item.copyWith(
                                sanctionedAmount: parsedSancAmt,
                                area: areaCtrl.text.trim(),
                                sanctionedDate: sancDateCtrl.text.trim(),
                                status: status,
                              );

                              final repo = ref.read(wardProvisionsRepoProvider);
                              await repo.updateProvision(updated);
                              await updateDraft.markSubmitted();
                              await _loadProvisions(showLoading: false);

                              if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      AppTranslations.pick(
                                        lang,
                                        en: 'Sanction details updated successfully!',
                                        mr: 'मंजुरी तपशील यशस्वीरित्या अद्यतनित केले!',
                                        hi: 'स्वीकृति विवरण सफलतापूर्वक अपडेट किए गए!',
                                      ),
                                    ),
                                    backgroundColor: const Color(0xFF0284C7),
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      updateAlive = false;
      updateDraft.dispose();
    });
  }

  // Delete target modal matching lines 542-570
  void _confirmDelete(WardProvisionModel item) {
    final lang = ref.read(appLanguageProvider);
    final displayTitle =
        DynamicTranslationService.getCachedTranslation(item.title, lang) ??
            item.title;
    showDialog(
      context: context,
      builder: (dCtx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            AppTranslations.pick(
              lang,
              en: 'Delete Provision?',
              mr: 'तरतूद हटवायची का?',
              hi: 'प्रावधान हटाएं?',
            ),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          content: Text(
            AppTranslations.pick(
              lang,
              en: 'Are you sure you want to delete "$displayTitle"? This action cannot be undone.',
              mr: 'तुम्हाला "$displayTitle" ही तरतूद नक्की हटवायची आहे का? ही कृती पूर्ववत करता येणार नाही.',
              hi: 'क्या आप वाकई "$displayTitle" को हटाना चाहते हैं? यह क्रिया पूर्ववत नहीं की जा सकती।',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx),
              child: Text(
                AppTranslations.pick(
                  lang,
                  en: 'Cancel',
                  mr: 'रद्द करा',
                  hi: 'रद्द करें',
                ),
                style: const TextStyle(color: Color(0xFF64748B)),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
              onPressed: () async {
                Navigator.pop(dCtx);
                final repo = ref.read(wardProvisionsRepoProvider);
                await repo.deleteProvision(item.id);
                await _loadProvisions(showLoading: false);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        AppTranslations.pick(
                          lang,
                          en: 'Provision deleted successfully',
                          mr: 'तरतूद यशस्वीरित्या हटवली',
                          hi: 'प्रावधान सफलतापूर्वक हटाया गया',
                        ),
                      ),
                    ),
                  );
                }
              },
              child: Text(
                AppTranslations.pick(
                  lang,
                  en: 'Delete',
                  mr: 'हटवा',
                  hi: 'हटाएं',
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

    final totalRequested = _provisions.fold<double>(0, (sum, p) => sum + p.requestedAmount);
    final totalSanctioned = _provisions.fold<double>(0, (sum, p) => sum + (p.sanctionedAmount ?? 0));
    final successRate = totalRequested > 0 ? ((totalSanctioned / totalRequested) * 100).toStringAsFixed(1) : '0';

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
        drawer: const NagarsevakAppDrawer(currentTabIndex: 0),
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
                AppTranslations.pick(
                  lang,
                  en: 'Ward Wise Provision',
                  mr: 'प्रभागनिहाय तरतूद',
                  hi: 'वार्ड-वार प्रावधान',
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
                  en: 'Yearly provisions & fund allocations',
                  mr: 'वार्षिक तरतुदी आणि निधी वाटप',
                  hi: 'वार्षिक प्रावधान व निधि आवंटन',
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
          actions: const [],
        ),
        body: Column(
          children: [
            // Top Segmented Tab Toggle (Cards View / Report Table)
            AppSegmentedTabToggle(
              leftLabel: AppTranslations.pick(
                lang,
                en: 'Cards View',
                mr: 'कार्ड्स दृश्य',
                hi: 'कार्ड्स दृश्य',
              ),
              leftIcon: Icons.grid_view_rounded,
              rightLabel: AppTranslations.pick(
                lang,
                en: 'Report Table',
                mr: 'अहवाल तक्ता',
                hi: 'रिपोर्ट तालिका',
              ),
              rightIcon: Icons.table_chart_outlined,
              isLeftSelected: _viewMode == 'grid',
              onChanged: (isLeft) =>
                  setState(() => _viewMode = isLeft ? 'grid' : 'table'),
            ),

            // Pinned Search, Status, FY, Area & PDF Filter Bar
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Column(
                children: [
                  // Row 1: Search Input + Status Dropdown + PDF Download Icon
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 40,
                          child: TextField(
                            controller: _searchCtrl,
                            onChanged: (_) =>
                                setState(() => _displayedLimit = 20),
                            style: const TextStyle(fontSize: 13),
                            decoration: InputDecoration(
                              hintText: AppTranslations.pick(
                                lang,
                                en: 'Search title, area or ref...',
                                mr: 'प्रकल्प, परिसर किंवा संदर्भ शोधा...',
                                hi: 'परियोजना, क्षेत्र या संदर्भ खोजें...',
                              ),
                              hintStyle: const TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 12.5,
                              ),
                              prefixIcon: const Icon(
                                Icons.search,
                                size: 18,
                                color: Color(0xFF94A3B8),
                              ),
                              suffixIcon: _searchCtrl.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(
                                        Icons.close,
                                        size: 16,
                                        color: Color(0xFF64748B),
                                      ),
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        setState(() => _displayedLimit = 20);
                                      },
                                    )
                                  : null,
                              filled: true,
                              fillColor: const Color(0xFFF8FAFC),
                              contentPadding: EdgeInsets.zero,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(
                                  color: Color(0xFFCBD5E1),
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(
                                  color: Color(0xFFCBD5E1),
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(
                                  color: Color(0xFF0284C7),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      AppDropdown<String>(
                        value: _statusFilter,
                        height: 40,
                        isExpanded: false,
                        backgroundColor: const Color(0xFFF8FAFC),
                        borderColor: const Color(0xFFCBD5E1),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        title: AppTranslations.pick(
                          lang,
                          en: 'Filter by Status',
                          mr: 'स्थितीनुसार निवडा',
                          hi: 'स्थिति के अनुसार चुनें',
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'All',
                            child: Text(
                              AppTranslations.pick(
                                lang,
                                en: 'All Status',
                                mr: 'सर्व स्थिती',
                                hi: 'सभी स्थिति',
                              ),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'Pending',
                            child: Text(
                              _getStatusText('Pending', lang),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'Approved',
                            child: Text(
                              _getStatusText('Approved', lang),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'Partially Approved',
                            child: Text(
                              _getStatusText('Partially Approved', lang),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'Rejected',
                            child: Text(
                              _getStatusText('Rejected', lang),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _statusFilter = val;
                              _displayedLimit = 20;
                            });
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      AppPdfButton.icon(
                        tooltip: AppTranslations.getDownloadReport(lang),
                        onPressed: () {
                          WardProvisionReportGenerator
                              .generateAndPrintProvisionReport(
                            context: context,
                            provisions: _filteredProvisions,
                            year: _year,
                            statusFilter: _statusFilter,
                            lang: lang,
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Row 2: Financial Year Dropdown + Area Picker Pill
                  Row(
                    children: [
                      Expanded(
                        child: AppDropdown<String>(
                          title: AppTranslations.pick(
                            lang,
                            en: 'Select Financial Year',
                            mr: 'आर्थिक वर्ष निवडा',
                            hi: 'वित्तीय वर्ष चुनें',
                          ),
                          value: _year,
                          height: 38,
                          isExpanded: true,
                          backgroundColor: const Color(0xFFF8FAFC),
                          borderColor: const Color(0xFFE2E8F0),
                          prefixIcon: const Icon(
                            Icons.calendar_today_outlined,
                            size: 14,
                            color: Color(0xFF0284C7),
                          ),
                          items: [
                            DropdownMenuItem(
                              value: '2024-2025',
                              child: Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'FY 2024-2025',
                                  mr: 'आर्थिक वर्ष २०२४-२०२५',
                                  hi: 'वित्त वर्ष २०२४-२०२५',
                                ),
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                            DropdownMenuItem(
                              value: '2023-2024',
                              child: Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'FY 2023-2024',
                                  mr: 'आर्थिक वर्ष २०२३-२०२४',
                                  hi: 'वित्त वर्ष २०२३-२०२४',
                                ),
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              setState(() {
                                _year = val;
                                _displayedLimit = 20;
                              });
                              _loadProvisions();
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AppFilterPickerButton(
                          icon: Icons.location_on_outlined,
                          placeholder: AppTranslations.pick(
                            lang,
                            en: 'Search area...',
                            mr: 'परिसर शोधा...',
                            hi: 'क्षेत्र खोजें...',
                          ),
                          value: _areaFilter.isEmpty ? null : _areaFilter,
                          lang: lang,
                          translateDynamic: true,
                          onTap: () => _openAreaPicker(lang),
                          onClear: () => setState(() {
                            _areaFilter = '';
                            _displayedLimit = 20;
                          }),
                        ),
                      ),
                    ],
                  ),

                  // Active Filter Chips Bar
                  if (_hasActiveFilters) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (_statusFilter != 'All')
                            AppActiveFilterChip(
                              label: _getStatusText(_statusFilter, lang),
                              lang: lang,
                              onDelete: () => setState(() {
                                _statusFilter = 'All';
                                _displayedLimit = 20;
                              }),
                            ),
                          if (_areaFilter.isNotEmpty)
                            AppActiveFilterChip(
                              label: _areaFilter,
                              prefix:
                                  '${AppTranslations.pick(lang, en: "Area", mr: "परिसर", hi: "क्षेत्र")}: ',
                              translateDynamic: true,
                              lang: lang,
                              onDelete: () => setState(() {
                                _areaFilter = '';
                                _displayedLimit = 20;
                              }),
                            ),
                          if (_searchCtrl.text.trim().isNotEmpty)
                            AppActiveFilterChip(
                              label: _searchCtrl.text.trim(),
                              prefix:
                                  '${AppTranslations.pick(lang, en: "Search", mr: "शोध", hi: "खोज")}: ',
                              lang: lang,
                              onDelete: () => setState(() {
                                _searchCtrl.clear();
                                _displayedLimit = 20;
                              }),
                            ),
                          InkWell(
                            onTap: _clearAllFilters,
                            borderRadius: BorderRadius.circular(12),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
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
            ),

            Expanded(
              child: _loading
                  ? const AppShimmerList(count: 6)
                  : RefreshIndicator(
                      onRefresh: _loadProvisions,
                      color: const Color(0xFF0284C7),
                      child: ListView(
                        padding: const EdgeInsets.only(top: 14),
                        children: [
                          // Overview Cards matching WardProvisions.tsx lines 208-242
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(
                              children: [
                          // Total Requested Card
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Colors.white, Color(0xFFF0F9FF)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(14),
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
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          AppTranslations.pick(
                                            lang,
                                            en: 'Total Requested',
                                            mr: 'एकूण मागणी',
                                            hi: 'कुल मांग',
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.all(6),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF0F9FF),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: const Color(0xFFBAE6FD)),
                                        ),
                                        child: const Icon(Icons.access_time_rounded, size: 16, color: Color(0xFF0284C7)),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      _formatCurrency(totalRequested, lang),
                                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${AppTranslations.formatDigits('${_provisions.length}', lang)} ${AppTranslations.pick(lang, en: "pending requests", mr: "प्रस्तावित कामे", hi: "प्रस्तावित कार्य")}',
                                    style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),

                          // Total Sanctioned Card
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Colors.white, Color(0xFFF0F9FF)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(14),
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
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          AppTranslations.pick(
                                            lang,
                                            en: 'Total Sanctioned',
                                            mr: 'एकूण मंजूर',
                                            hi: 'कुल स्वीकृत',
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.all(6),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF0F9FF),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: const Color(0xFFBAE6FD)),
                                        ),
                                        child: const Icon(Icons.currency_rupee_rounded, size: 16, color: Color(0xFF0284C7)),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      _formatCurrency(totalSanctioned, lang),
                                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: totalRequested > 0 ? (totalSanctioned / totalRequested) : 0,
                                      backgroundColor: const Color(0xFFE2E8F0),
                                      color: const Color(0xFF0284C7),
                                      minHeight: 5,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${AppTranslations.formatDigits(successRate, lang)}% ${AppTranslations.pick(lang, en: "success rate", mr: "मंजुरी दर", hi: "सफलता दर")}',
                                    style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Main Content: Cards View vs Report Table
                    if (_viewMode == 'grid')
                      _buildCardsView(lang, _visibleProvisions)
                    else
                      _buildReportTable(lang, _visibleProvisions),

                    if (_filteredProvisions.isNotEmpty)
                      AppLoadMoreFooter(
                        currentCount: _visibleProvisions.length,
                        totalCount: _filteredProvisions.length,
                        pageSize: 20,
                        onLoadMore: () => setState(() => _displayedLimit += 20),
                        label: AppTranslations.pick(lang, en: 'provisions', mr: 'तरतुदी', hi: 'प्रावधान'),
                        isMarathi: lang == 'mr',
                      ),

                    const SizedBox(height: 80),
                        ],
                      ),
                    ),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: const Color(0xFF0284C7),
          foregroundColor: Colors.white,
          elevation: 4,
          onPressed: _openAddModal,
          icon: const Icon(Icons.add_rounded, size: 22),
          label: Text(
            AppTranslations.pick(
              lang,
              en: 'New Provision',
              mr: 'नवीन मागणी',
              hi: 'नया प्रावधान',
            ),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(String lang) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      alignment: Alignment.center,
      child: Column(
        children: [
          const Icon(Icons.description_outlined, size: 48, color: Color(0xFF94A3B8)),
          const SizedBox(height: 12),
          Text(
            _hasActiveFilters
                ? AppTranslations.pick(
                    lang,
                    en: 'No provision records match your filters',
                    mr: 'निवडलेल्या फिल्टरसाठी तरतूद आढळली नाही',
                    hi: 'इस फ़िल्टर के लिए कोई प्रावधान नहीं मिला',
                  )
                : AppTranslations.pick(
                    lang,
                    en: 'No provision records found',
                    mr: 'कोणतेही तरतूद रेकॉर्ड आढळले नाही',
                    hi: 'कोई प्रावधान रिकॉर्ड नहीं मिला',
                  ),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              color: Color(0xFF64748B),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          if (_hasActiveFilters)
            OutlinedButton.icon(
              onPressed: _clearAllFilters,
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF0284C7),
                side: const BorderSide(color: Color(0xFFBAE6FD)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
              label: Text(
                AppTranslations.pick(
                  lang,
                  en: 'Clear Filters',
                  mr: 'फिल्टर काढा',
                  hi: 'फ़िल्टर हटाएं',
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCardsView(String lang, List<WardProvisionModel> items) {
    if (items.isEmpty) return _buildEmptyState(lang);

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 600) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (ctx, idx) => _buildProvisionCard(lang, items[idx]),
            ),
          );
        }

        final innerWidth =
            (constraints.maxWidth - 32).clamp(320.0, double.infinity);
        final cols = DesktopResponsive.adaptiveGridColumns(
          innerWidth,
          targetCardWidth: 300,
          spacing: 14,
          minColumns: 2,
          maxColumns: 6,
        );
        final rows = <Widget>[];
        for (int i = 0; i < items.length; i += cols) {
          rows.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int c = 0; c < cols; c++) ...[
                  if (c > 0) const SizedBox(width: 14),
                  Expanded(
                    child: i + c < items.length
                        ? _buildProvisionCard(lang, items[i + c])
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          );
          if (i + cols < items.length) {
            rows.add(const SizedBox(height: 12));
          }
        }
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(children: rows),
        );
      },
    );
  }

  Widget _buildProvisionCard(String lang, WardProvisionModel item) {
    final hasSanction = item.sanctionedAmount != null && item.sanctionedAmount! > 0;
    final statusBg = _getStatusBg(item.status);
    final statusFg = _getStatusTextColor(item.status);
    final statusBorder = _getStatusBorderColor(item.status);

    return InkWell(
      onTap: () => _openUpdateModal(item),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x05000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Status Pill & Category Badge
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: statusBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_getStatusIcon(item.status), size: 12, color: statusFg),
                      const SizedBox(width: 4),
                      Text(
                        _getStatusText(item.status, lang),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: statusFg,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: AppTranslatedText(
                      item.category,
                      targetLanguage: lang,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Title
            AppTranslatedText(
              item.title,
              targetLanguage: lang,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F172A),
                height: 1.3,
              ),
            ),

            // Optional Description
            if (item.description.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              AppTranslatedText(
                item.description,
                targetLanguage: lang,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFF64748B),
                  height: 1.35,
                ),
              ),
            ],
            const SizedBox(height: 12),

            // Requested vs Sanctioned Amount Summary Box
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Requested',
                            mr: 'मागितलेली रक्कम',
                            hi: 'मांगी गई राशि',
                          ),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _formatCurrency(item.requestedAmount, lang),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: hasSanction && item.sanctionedAmount! < item.requestedAmount
                                ? const Color(0xFF64748B)
                                : const Color(0xFF0F172A),
                            decoration: hasSanction && item.sanctionedAmount! < item.requestedAmount
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 28,
                    color: const Color(0xFFE2E8F0),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Sanctioned',
                            mr: 'मंजूर रक्कम',
                            hi: 'स्वीकृत राशि',
                          ),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.sanctionedAmount != null
                              ? _formatCurrency(item.sanctionedAmount, lang)
                              : '—',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: item.sanctionedAmount != null
                                ? const Color(0xFF0284C7)
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Area & Letter Reference + Date
            Row(
              children: [
                const Icon(Icons.location_on_outlined, size: 14, color: Color(0xFF0284C7)),
                const SizedBox(width: 4),
                Expanded(
                  child: AppTranslatedText(
                    item.area.isNotEmpty
                        ? AppTranslations.getAreaName(item.area, lang)
                        : '-',
                    targetLanguage: lang,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF334155),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.calendar_today_outlined, size: 12.5, color: Color(0xFF64748B)),
                const SizedBox(width: 4),
                Text(
                  _formatProvDate(
                    item.sanctionedDate ?? item.requestedDate,
                    lang,
                  ),
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                ),
              ],
            ),
            if (item.letterReference.trim().isNotEmpty) ...[
              const SizedBox(height: 5),
              Row(
                children: [
                  const Icon(Icons.description_outlined, size: 13.5, color: Color(0xFF64748B)),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '${AppTranslations.pick(lang, en: "Ref", mr: "संदर्भ", hi: "संदर्भ")}: ${AppTranslations.formatDigits(item.letterReference, lang)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                    ),
                  ),
                ],
              ),
            ],

            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1, color: Color(0xFFF1F5F9)),
            ),

            // Footer Actions: Update Sanction & Delete
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => _openUpdateModal(item),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F9FF),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFBAE6FD)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.edit_outlined, size: 14, color: Color(0xFF0284C7)),
                          const SizedBox(width: 6),
                          Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Update Sanction',
                              mr: 'मंजुरी अद्यतनित करा',
                              hi: 'स्वीकृति अपडेट करें',
                            ),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0284C7),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () => _confirmDelete(item),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: const Icon(
                      Icons.delete_outline_rounded,
                      size: 16,
                      color: Color(0xFFDC2626),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReportTable(String lang, List<WardProvisionModel> items) {
    if (items.isEmpty) return _buildEmptyState(lang);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
          columnSpacing: 18,
          columns: [
            DataColumn(label: Text(AppTranslations.pick(lang, en: 'Title / Scope', mr: 'प्रकल्प शीर्षक', hi: 'परियोजना शीर्षक'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
            DataColumn(label: Text(AppTranslations.pick(lang, en: 'Area', mr: 'परिसर', hi: 'क्षेत्र'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
            DataColumn(label: Text(AppTranslations.pick(lang, en: 'Amount', mr: 'रक्कम', hi: 'राशि'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
            DataColumn(label: Text(AppTranslations.pick(lang, en: 'Status', mr: 'स्थिती', hi: 'स्थिति'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
            DataColumn(label: Text(AppTranslations.pick(lang, en: 'Date', mr: 'तारीख', hi: 'तारीख'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
            DataColumn(label: Text(AppTranslations.pick(lang, en: 'Actions', mr: 'कृती', hi: 'कार्रवाई'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
          ],
          rows: items.map((item) {
            return DataRow(
              cells: [
                DataCell(
                  SizedBox(
                    width: 180,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppTranslatedText(
                          item.title,
                          targetLanguage: lang,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: AppTranslatedText(
                                item.category,
                                targetLanguage: lang,
                                style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                '${AppTranslations.pick(lang, en: "Ref", mr: "संदर्भ", hi: "संदर्भ")}: ${AppTranslations.formatDigits(item.letterReference, lang)}',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                DataCell(
                  SizedBox(
                    width: 100,
                    child: AppTranslatedText(
                      item.area.isNotEmpty ? item.area : '-',
                      targetLanguage: lang,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: Color(0xFF334155)),
                    ),
                  ),
                ),
                DataCell(
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _formatCurrency(item.sanctionedAmount ?? item.requestedAmount, lang),
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                      ),
                      if (item.sanctionedAmount != null && item.sanctionedAmount! < item.requestedAmount) ...[
                        Text(
                          '${AppTranslations.pick(lang, en: "req", mr: "मागणी", hi: "मांग")}: ${_formatCurrency(item.requestedAmount, lang)}',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFF94A3B8),
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                DataCell(
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: _getStatusBg(item.status),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: _getStatusBorderColor(item.status)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(_getStatusIcon(item.status), size: 12, color: _getStatusTextColor(item.status)),
                        const SizedBox(width: 4),
                        Text(
                          _getStatusText(item.status, lang),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: _getStatusTextColor(item.status),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                DataCell(
                  Text(
                    _formatProvDate(item.sanctionedDate ?? item.requestedDate, lang),
                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                  ),
                ),
                DataCell(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 16, color: Color(0xFF0284C7)),
                        tooltip: AppTranslations.pick(
                          lang,
                          en: 'Update Sanction',
                          mr: 'मंजुरी अद्यतनित करा',
                          hi: 'स्वीकृति अपडेट करें',
                        ),
                        onPressed: () => _openUpdateModal(item),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Color(0xFFEF4444)),
                        tooltip: AppTranslations.pick(
                          lang,
                          en: 'Delete',
                          mr: 'हटवा',
                          hi: 'हटाएं',
                        ),
                        onPressed: () => _confirmDelete(item),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }
}
