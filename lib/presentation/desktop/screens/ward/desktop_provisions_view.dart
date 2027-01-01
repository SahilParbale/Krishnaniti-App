import 'package:flutter/material.dart';
import 'package:nagarsevak_mobile/core/services/form_draft_service.dart';
import 'package:nagarsevak_mobile/presentation/providers/tenant_provider.dart';
import 'package:nagarsevak_mobile/presentation/widgets/draft_status_banner.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/utils/server_time_service.dart';
import '../../../../core/services/realtime_sync_service.dart';
import '../../../../core/services/translation_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../data/models/ward_provision_model.dart';
import '../../../../data/repositories/ward_provisions_repository.dart';
import '../../../providers/language_provider.dart';
import '../../../screens/ward_provisions/ward_provision_report_generator.dart';
import '../../../widgets/app_date_picker.dart';
import '../../../widgets/app_dropdown.dart';
import '../../../widgets/app_load_more_footer.dart';
import '../../../widgets/app_required_fields_dialog.dart';
import '../../common/desktop_modal_dialog.dart';
import '../../common/desktop_overview_card.dart';
import '../../common/desktop_responsive.dart';

class DesktopProvisionsView extends ConsumerStatefulWidget {
  const DesktopProvisionsView({super.key});

  @override
  ConsumerState<DesktopProvisionsView> createState() => _DesktopProvisionsViewState();
}

class _DesktopProvisionsViewState extends ConsumerState<DesktopProvisionsView>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['ward_provisions'];

  @override
  void onRealtimeSync() => _loadProvisions(showLoading: false);
  String _year = '2024-2025';
  String? _viewModeState; // 'grid' | 'table'
  String get _viewMode => _viewModeState ?? 'grid';
  set _viewMode(String val) => _viewModeState = val;

  String? _searchTermState;
  String get _searchTerm => _searchTermState ?? '';
  set _searchTerm(String val) => _searchTermState = val;

  String? _selectedStatusState;
  String get _selectedStatus => _selectedStatusState ?? 'All';
  set _selectedStatus(String val) => _selectedStatusState = val;

  String? _selectedAreaState;
  String get _selectedArea => _selectedAreaState ?? 'All';
  set _selectedArea(String val) => _selectedAreaState = val;

  TextEditingController? _searchControllerState;
  TextEditingController get _searchController =>
      _searchControllerState ??= TextEditingController();

  bool _loading = true;
  List<WardProvisionModel> _provisions = [];
  int _displayedLimit = 20;

  @override
  void dispose() {
    _searchControllerState?.dispose();
    super.dispose();
  }

  List<String> get _uniqueAreas {
    final areas = _provisions
        .map((p) => p.area.trim())
        .where((a) => a.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return ['All', ...areas];
  }

  List<WardProvisionModel> get _filteredProvisions {
    final q = AppTranslations.normalizeAsciiDigits(_searchTerm.trim())
        .toLowerCase();
    final lang = ref.read(desktopLanguageProvider);
    return _provisions.where((p) {
      if (_selectedStatus != 'All') {
        final normItem =
            p.status.toLowerCase().replaceAll('_', '').replaceAll(' ', '');
        final normFilter = _selectedStatus
            .toLowerCase()
            .replaceAll('_', '')
            .replaceAll(' ', '');
        if (normItem != normFilter) return false;
      }
      if (_selectedArea != 'All') {
        if (p.area.trim() != _selectedArea) return false;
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

  int _statusCount(String status) {
    if (status == 'All') return _provisions.length;
    final normTarget =
        status.toLowerCase().replaceAll('_', '').replaceAll(' ', '');
    return _provisions
        .where((p) =>
            p.status.toLowerCase().replaceAll('_', '').replaceAll(' ', '') ==
            normTarget)
        .length;
  }

  List<WardProvisionModel> get _visibleProvisions =>
      _filteredProvisions.take(_displayedLimit).toList();

  @override
  void initState() {
    super.initState();
    _loadProvisions();
  }

  Future<void> _loadProvisions({bool showLoading = true}) async {
    if (showLoading) setState(() => _loading = true);
    try {
      final repo = ref.read(wardProvisionsRepoProvider);
      final list = await repo.getProvisions(year: _year);
      if (mounted) {
        setState(() {
          _provisions = list;
          _loading = false;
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

  double get _totalRequested =>
      _provisions.fold(0.0, (sum, p) => sum + p.requestedAmount);

  double get _totalSanctioned =>
      _provisions.fold(0.0, (sum, p) => sum + (p.sanctionedAmount ?? 0.0));

  String _formatCurrency(double amount, String lang) {
    final format = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
    return AppTranslations.formatDigits(format.format(amount), lang);
  }

  String _formatDate(String raw, String lang) {
    if (raw.isEmpty) return '-';
    final dt = IstDateTime.tryParseToIst(raw);
    if (dt != null) {
      return AppTranslations.formatDate(dt, lang, pattern: 'dd/MM/yyyy');
    }
    return AppTranslations.formatDigits(raw, lang);
  }

  String _localizedStatus(String status, String lang) {
    switch (status.toLowerCase()) {
      case 'approved':
        return AppTranslations.pick(lang, en: 'Approved', mr: 'मंजूर', hi: 'स्वीकृत');
      case 'partially approved':
      case 'partially_approved':
      case 'partial':
        return AppTranslations.pick(lang, en: 'Partially Approved', mr: 'अंशतः मंजूर', hi: 'आंशिक स्वीकृत');
      case 'rejected':
        return AppTranslations.pick(lang, en: 'Rejected', mr: 'नाकारले', hi: 'अस्वीकृत');
      case 'pending':
      default:
        return AppTranslations.pick(lang, en: 'Pending', mr: 'प्रलंबित', hi: 'लंबित');
    }
  }

  void _showAddModal() {
    final titleController = TextEditingController();
    final descController = TextEditingController();
    final reqAmountController = TextEditingController();
    final catController = TextEditingController();
    final areaController = TextEditingController();
    final refController = TextEditingController();
    String selectedYear = _year;
    DateTime selectedDate = DateTime.now();
    bool isSaving = false;

    final initialYear = selectedYear;
    final initialDateIso = selectedDate.toIso8601String();
    final draft = FormDraftBinding(
      draftKey: 'provision_form',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'title': titleController,
        'desc': descController,
        'reqAmt': reqAmountController,
        'cat': catController,
        'area': areaController,
        'ref': refController,
      },
      extraValues: () => {
        'finYear': selectedYear,
        'selectedDate': selectedDate.toIso8601String(),
      },
      restoreExtra: (extra) {
        if (extra['finYear'] is String && extra['finYear'].toString().isNotEmpty) {
          selectedYear = extra['finYear'].toString();
        }
        final d = DateTime.tryParse(extra['selectedDate']?.toString() ?? '');
        if (d != null) selectedDate = d;
      },
      hasExtraChanges: () =>
          selectedYear != initialYear ||
          selectedDate.toIso8601String() != initialDateIso,
      resetExtra: () {
        selectedYear = initialYear;
        selectedDate = DateTime.tryParse(initialDateIso) ?? DateTime.now();
      },
    );
    draft.attachAndRestore();
    var modalAlive = true;

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => Consumer(
        builder: (ctx, modalRef, _) {
          final lang = modalRef.watch(desktopLanguageProvider);
          return StatefulBuilder(
            builder: (ctx, setModalState) {
              draft.onChanged = () {
                if (modalAlive && ctx.mounted) setModalState(() {});
              };
              final dateStr =
                  '${selectedDate.year}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}';
              return DesktopModalDialog(
                title: AppTranslations.t('ward_provision.add_request', lang: lang),
                subtitle: AppTranslations.pick(
                  lang,
                  en: 'Municipal provisions, ward works and sanctioned projects',
                  mr: 'महापालिका तरतुदी, प्रभाग कामे आणि मंजूर प्रकल्प',
                  hi: 'नगर निगम प्रावधान, वार्ड कार्य और स्वीकृत परियोजनाएं',
                ),
                icon: Icons.handshake_outlined,
                width: 580,
                onClose: () => Navigator.pop(ctx),
                actions: [
                  DesktopModalDialog.cancelButton(ctx),
                  const SizedBox(width: 12),
                  DesktopModalDialog.primaryButton(
                    text: AppTranslations.t('budget.save_btn', lang: lang),
                    isLoading: isSaving,
                    onPressed: isSaving
                        ? () {}
                        : () async {
                            final title = titleController.text.trim();
                            final amtText = AppTranslations.normalizeAsciiDigits(reqAmountController.text.trim());
                            final parsedAmount = double.tryParse(amtText);
                            final category = catController.text.trim();
                            final area = areaController.text.trim();
                            final letterRef = refController.text.trim();

                            final ok = await validateAndShowRequiredPopup(
                              ctx,
                              lang: lang,
                              fields: [
                                RequiredFieldCheck(
                                  AppTranslations.t('ward_provision.form_title', lang: lang),
                                  title.isEmpty,
                                ),
                                RequiredFieldCheck(
                                  AppTranslations.t('ward_provision.form_amount', lang: lang),
                                  parsedAmount == null,
                                ),
                                RequiredFieldCheck(
                                  AppTranslations.t('ward_provision.form_category', lang: lang),
                                  category.isEmpty,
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
                            if (!ok || parsedAmount == null) return;

                            setModalState(() => isSaving = true);
                            try {
                              final newProvision = WardProvisionModel(
                                id: 'prov-${DateTime.now().millisecondsSinceEpoch}',
                                title: title,
                                description: descController.text.trim(),
                                requestedAmount: parsedAmount,
                                requestedDate: dateStr,
                                category: category,
                                area: area,
                                letterReference: letterRef,
                                financialYear: selectedYear,
                              );

                              final repo = ref.read(wardProvisionsRepoProvider);
                              await repo.addProvision(newProvision);
                              await draft.markSubmitted();
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(AppTranslations.t('ward_provision.success_add', lang: lang)),
                                    backgroundColor: const Color(0xFF0284C7),
                                  ),
                                );
                              }
                              _loadProvisions();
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
                              if (ctx.mounted) setModalState(() => isSaving = false);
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
                    // 1. Title *
                    Text(
                      '${AppTranslations.t('ward_provision.form_title', lang: lang)} *',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: titleController,
                      decoration: desktopInputDecoration(
                        hintText: AppTranslations.pick(
                          lang,
                          en: 'Enter project name...',
                          mr: 'प्रकल्पाचे नाव प्रविष्ट करा...',
                          hi: 'परियोजना का नाम दर्ज करें...',
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 2. Requested Amount * & Requested Date *
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${AppTranslations.t('ward_provision.form_amount', lang: lang)} *',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: reqAmountController,
                                keyboardType: TextInputType.number,
                                decoration: desktopInputDecoration(
                                  hintText: AppTranslations.formatDigits('500000', lang),
                                  prefixIcon: const Padding(
                                    padding: EdgeInsets.only(left: 14, right: 6),
                                    child: Text('₹ ', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
                                  ),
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
                                '${AppTranslations.t('ward_provision.col_date', lang: lang)} *',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              InkWell(
                                onTap: () async {
                                  final picked = await showThemedDatePicker(
                                    context: ctx,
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
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF8FAFC),
                                    border: Border.all(color: AppColors.slate200),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        AppTranslations.formatDate(selectedDate, lang, pattern: 'dd/MM/yyyy'),
                                        style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A)),
                                      ),
                                      const Icon(Icons.calendar_today_outlined, size: 16, color: Color(0xFF64748B)),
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

                    // 3. Category * & Area *
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${AppTranslations.t('ward_provision.form_category', lang: lang)} *',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: catController,
                                decoration: desktopInputDecoration(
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
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${AppTranslations.t('ward_provision.form_area', lang: lang)} *',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: areaController,
                                decoration: desktopInputDecoration(
                                  hintText: AppTranslations.pick(
                                    lang,
                                    en: 'Enter Area / Ward Sector',
                                    mr: 'परिसर / प्रभाग क्षेत्र लिहा',
                                    hi: 'क्षेत्र / वार्ड सेक्टर दर्ज करें',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // 4. Financial Year & Letter Reference *
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppTranslations.t('ward_provision.form_year', lang: lang),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              AppDropdown<String>(
                                value: selectedYear,
                                height: 44,
                                backgroundColor: const Color(0xFFF8FAFC),
                                borderColor: const Color(0xFFE2E8F0),
                                items: const [
                                  DropdownMenuItem(value: '2024-2025', child: Text('2024-2025')),
                                  DropdownMenuItem(value: '2023-2024', child: Text('2023-2024')),
                                ],
                                onChanged: (val) {
                                  if (val != null) {
                                    setModalState(() => selectedYear = val);
                                    draft.notifyChanged();
                                  }
                                },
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
                                '${AppTranslations.t('ward_provision.form_letter_ref', lang: lang)} *',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: refController,
                                decoration: desktopInputDecoration(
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

                    // 5. Description
                    Text(
                      AppTranslations.t('ward_provision.form_desc', lang: lang),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: descController,
                      maxLines: 3,
                      decoration: desktopInputDecoration(
                        hintText: AppTranslations.pick(
                          lang,
                          en: 'Brief details about the requirement...',
                          mr: 'गरजेबद्दल थोडक्यात तपशील...',
                          hi: 'आवश्यकता के बारे में संक्षिप्त विवरण...',
                        ),
                      ),
                    ),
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

  void _showUpdateModal(WardProvisionModel item) {
    final sancAmountController = TextEditingController(
      text: item.sanctionedAmount != null ? item.sanctionedAmount!.toInt().toString() : item.requestedAmount.toInt().toString(),
    );
    final areaController = TextEditingController(text: item.area);
    String selectedStatus = item.status == 'Pending' ? 'Approved' : item.status;
    DateTime sancDate = (item.sanctionedDate != null && item.sanctionedDate!.trim().isNotEmpty)
        ? (DateTime.tryParse(item.sanctionedDate!.trim()) ?? DateTime.now())
        : DateTime.now();
    bool isSaving = false;

    final initialStatus = selectedStatus;
    final initialSancDateIso = sancDate.toIso8601String();
    final updateDraft = FormDraftBinding(
      draftKey: 'provision_sanction_${item.id}',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'sancAmt': sancAmountController,
        'area': areaController,
      },
      extraValues: () => {
        'status': selectedStatus,
        'sancDate': sancDate.toIso8601String(),
      },
      restoreExtra: (extra) {
        if (extra['status'] is String && extra['status'].toString().isNotEmpty) {
          selectedStatus = extra['status'].toString();
        }
        final d = DateTime.tryParse(extra['sancDate']?.toString() ?? '');
        if (d != null) sancDate = d;
      },
      hasExtraChanges: () =>
          selectedStatus != initialStatus ||
          sancDate.toIso8601String() != initialSancDateIso,
      resetExtra: () {
        selectedStatus = initialStatus;
        sancDate = DateTime.tryParse(initialSancDateIso) ?? DateTime.now();
      },
    );
    updateDraft.attachAndRestore();
    var updateAlive = true;

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => Consumer(
        builder: (ctx, modalRef, _) {
          final lang = modalRef.watch(desktopLanguageProvider);
          return StatefulBuilder(
            builder: (ctx, setModalState) {
              updateDraft.onChanged = () {
                if (updateAlive && ctx.mounted) setModalState(() {});
              };
              final sancDateStr =
                  '${sancDate.year}-${sancDate.month.toString().padLeft(2, '0')}-${sancDate.day.toString().padLeft(2, '0')}';
              return DesktopModalDialog(
                title: AppTranslations.t('ward_provision.update_sanction', lang: lang),
                subtitle: item.title,
                icon: Icons.edit_note_rounded,
                width: 500,
                onClose: () => Navigator.pop(ctx),
                actions: [
                  DesktopModalDialog.cancelButton(ctx),
                  const SizedBox(width: 12),
                  DesktopModalDialog.primaryButton(
                    text: AppTranslations.t('budget.update_btn', lang: lang),
                    isLoading: isSaving,
                    onPressed: isSaving
                        ? () {}
                        : () async {
                            final area = areaController.text.trim();
                            final parsedAmt = double.tryParse(
                              AppTranslations.normalizeAsciiDigits(sancAmountController.text.trim()),
                            );
                            final ok = await validateAndShowRequiredPopup(
                              ctx,
                              lang: lang,
                              fields: [
                                RequiredFieldCheck(
                                  AppTranslations.t('ward_provision.sanctioned_amount', lang: lang),
                                  parsedAmt == null,
                                ),
                                RequiredFieldCheck(
                                  AppTranslations.t('ward_provision.form_area', lang: lang),
                                  area.isEmpty,
                                ),
                              ],
                            );
                            if (!ok || parsedAmt == null) return;

                            setModalState(() => isSaving = true);
                            try {
                              final updated = item.copyWith(
                                sanctionedAmount: parsedAmt,
                                area: area,
                                sanctionedDate: sancDateStr,
                                status: selectedStatus,
                              );

                              final repo = ref.read(wardProvisionsRepoProvider);
                              await repo.updateProvision(updated);
                              await updateDraft.markSubmitted();
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(AppTranslations.t('ward_provision.success_update', lang: lang)),
                                    backgroundColor: const Color(0xFF0284C7),
                                  ),
                                );
                              }
                              _loadProvisions();
                            } catch (e) {
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Failed to update sanction details: $e'),
                                    backgroundColor: const Color(0xFFDC2626),
                                  ),
                                );
                              }
                            } finally {
                              if (ctx.mounted) setModalState(() => isSaving = false);
                            }
                          },
                  ),
                ],
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DraftStatusBanner(
                      visible: updateDraft.hasDraft,
                      lang: lang,
                      onClear: () => updateDraft.clearDraft(),
                    ),
                    // Project Info Banner
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.slate200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Requested: ₹ ${item.requestedAmount.toInt()}',
                            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Sanctioned Amount *
                    Text(
                      '${AppTranslations.t('ward_provision.sanctioned_amount', lang: lang)} *',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: sancAmountController,
                      keyboardType: TextInputType.number,
                      decoration: desktopInputDecoration(
                        hintText: AppTranslations.pick(lang, en: 'Enter amount', mr: 'रक्कम प्रविष्ट करा', hi: 'राशि दर्ज करें'),
                        prefixIcon: const Padding(
                          padding: EdgeInsets.only(left: 14, right: 6),
                          child: Text('₹ ', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Area / Locality *
                    Text(
                      '${AppTranslations.t('ward_provision.form_area', lang: lang)} *',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: areaController,
                      decoration: desktopInputDecoration(
                        hintText: AppTranslations.pick(lang, en: 'Enter Area / Ward Sector', mr: 'परिसर / प्रभाग क्षेत्र लिहा', hi: 'क्षेत्र / वार्ड सेक्टर दर्ज करें'),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Sanctioned Date *
                    Text(
                      '${AppTranslations.t('ward_provision.sanctioned_date', lang: lang)} *',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: () async {
                        final picked = await showThemedDatePicker(
                          context: ctx,
                          initialDate: sancDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2030),
                        );
                        if (picked != null) {
                          setModalState(() => sancDate = picked);
                          updateDraft.notifyChanged();
                        }
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          border: Border.all(color: AppColors.slate200),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              AppTranslations.formatDate(sancDate, lang, pattern: 'dd/MM/yyyy'),
                              style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A)),
                            ),
                            const Icon(Icons.calendar_today_outlined, size: 16, color: Color(0xFF64748B)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Status
                    Text(
                      AppTranslations.t('ward_provision.col_status', lang: lang),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    AppDropdown<String>(
                      value: selectedStatus,
                      height: 44,
                      backgroundColor: const Color(0xFFF8FAFC),
                      borderColor: const Color(0xFFE2E8F0),
                      items: [
                        DropdownMenuItem(value: 'Approved', child: Text(_localizedStatus('Approved', lang))),
                        DropdownMenuItem(value: 'Partially Approved', child: Text(_localizedStatus('Partially Approved', lang))),
                        DropdownMenuItem(value: 'Pending', child: Text(_localizedStatus('Pending', lang))),
                        DropdownMenuItem(value: 'Rejected', child: Text(_localizedStatus('Rejected', lang))),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() => selectedStatus = val);
                          updateDraft.notifyChanged();
                        }
                      },
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    ).whenComplete(() {
      updateAlive = false;
      updateDraft.dispose();
    });
  }

  void _showDeleteConfirm(WardProvisionModel item) {
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => Consumer(
        builder: (ctx, modalRef, _) {
          final lang = modalRef.watch(desktopLanguageProvider);
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text(
              AppTranslations.pick(lang, en: 'Delete Provision', mr: 'तरतूद हटवा', hi: 'प्रावधान हटाएं'),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppTranslations.pick(
                    lang,
                    en: 'Are you sure you want to delete this provision?',
                    mr: 'तुम्हाला ही तरतूद नक्की हटवायची आहे का?',
                    hi: 'क्या आप वाकई इस प्रावधान को हटाना चाहते हैं?',
                  ),
                ),
                const SizedBox(height: 6),
                AppTranslatedText(
                  '"${item.title}"',
                  targetLanguage: lang,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(AppTranslations.getCommon('cancel', lang)),
              ),
              ElevatedButton(
                onPressed: () async {
                  final repo = ref.read(wardProvisionsRepoProvider);
                  await repo.deleteProvision(item.id);
                  if (ctx.mounted) Navigator.pop(ctx);
                  _loadProvisions();
                },
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
                child: Text(
                  AppTranslations.getCommon('delete', lang),
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(desktopLanguageProvider);
    final successRate = _totalRequested > 0 ? (_totalSanctioned / _totalRequested) * 100 : 0.0;
    final demandsCount = AppTranslations.formatDigits(_provisions.length, lang);
    final rateStr = AppTranslations.formatDigits(successRate.toStringAsFixed(1), lang);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Section
          _buildHeader(lang),
          const SizedBox(height: 24),

          // Overview 2-Card Row
          Row(
            children: [
              // Total Requested Card
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: const [BoxShadow(color: Color(0x04000000), blurRadius: 4, offset: Offset(0, 1))],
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
                                en: 'Total Demanded Amount',
                                mr: 'एकूण मागितलेली रक्कम',
                                hi: 'कुल मांगी गई राशि',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0F9FF),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFFBAE6FD)),
                            ),
                            child: const Icon(Icons.access_time_filled, size: 20, color: Color(0xFF0284C7)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _formatCurrency(_totalRequested, lang),
                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF0F172A), letterSpacing: -0.5),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(Icons.description_outlined, size: 14, color: Color(0xFF94A3B8)),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              AppTranslations.pick(
                                lang,
                                en: '$demandsCount budget demands registered',
                                mr: '$demandsCount अंदाजपत्रक मागण्या नोंदवल्या',
                                hi: '$demandsCount बजट मांगें दर्ज',
                              ),
                              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 20),

              // Total Sanctioned Card
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: const [BoxShadow(color: Color(0x04000000), blurRadius: 4, offset: Offset(0, 1))],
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
                                en: 'Total Sanctioned Amount',
                                mr: 'एकूण मंजूर रक्कम',
                                hi: 'कुल स्वीकृत राशि',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0F9FF),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFFBAE6FD)),
                            ),
                            child: const Icon(Icons.currency_rupee, size: 20, color: Color(0xFF0284C7)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _formatCurrency(_totalSanctioned, lang),
                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF0F172A), letterSpacing: -0.5),
                      ),
                      const SizedBox(height: 12),

                      // Progress Bar
                      ClipRRect(
                        borderRadius: BorderRadius.circular(100),
                        child: LinearProgressIndicator(
                          value: _totalRequested > 0 ? (_totalSanctioned / _totalRequested).clamp(0.0, 1.0) : 0.0,
                          backgroundColor: const Color(0xFFF1F5F9),
                          valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF0284C7)),
                          minHeight: 6,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        AppTranslations.pick(
                          lang,
                          en: '$rateStr% Approval Rate',
                          mr: '$rateStr% मंजुरी दर',
                          hi: '$rateStr% स्वीकृति दर',
                        ),
                        style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Filter Toolbar & Grid/Table Toggle matching other desktop views
          _buildFilterToolbar(lang),
          const SizedBox(height: 20),

          // Main Content: Card Grid or Report Table
          if (_loading)
            _buildLoadingGrid()
          else if (_viewMode == 'table')
            _buildTableCard(lang)
          else
            _buildCardGrid(_visibleProvisions, lang),

          if (!_loading && _filteredProvisions.isNotEmpty)
            AppLoadMoreFooter(
              currentCount: _visibleProvisions.length,
              totalCount: _filteredProvisions.length,
              pageSize: 20,
              onLoadMore: () {
                setState(() => _displayedLimit += 20);
              },
              label: AppTranslations.pick(lang, en: 'provisions', mr: 'तरतुदी', hi: 'प्रावधान'),
              isMarathi: lang == 'mr',
            ),
        ],
      ),
    );
  }

  Widget _buildHeader(String lang) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.currency_rupee_rounded, size: 26, color: Color(0xFF0369A1)),
                  const SizedBox(width: 10),
                  Text(
                    AppTranslations.getNavTitle('provisions', lang),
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
                  en: 'Ward budget demands, approvals and sanction tracking',
                  mr: 'प्रभाग निधी मागण्या, मंजुरी आणि पाठपुरावा',
                  hi: 'वार्ड बजट मांग, स्वीकृति और ट्रैकिंग',
                ),
                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),

        // Year select & action buttons
        Row(
          children: [
            // Year Selector
            AppDropdown<String>(
              value: _year,
              height: 40,
              width: 175,
              prefixIcon: const Icon(Icons.calendar_today_outlined, size: 15, color: Color(0xFF94A3B8)),
              backgroundColor: Colors.white,
              borderColor: const Color(0xFFE2E8F0),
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
            const SizedBox(width: 12),

            // Download Report
            OutlinedButton.icon(
              onPressed: () {
                WardProvisionReportGenerator.generateAndPrintProvisionReport(
                  context: context,
                  provisions: _filteredProvisions,
                  year: _year,
                  statusFilter: _selectedStatus,
                  lang: lang,
                );
              },
              icon: const Icon(Icons.download_rounded, size: 16, color: Color(0xFF0284C7)),
              label: Text(
                AppTranslations.getDownloadReport(lang),
                style: const TextStyle(color: Color(0xFF0284C7), fontWeight: FontWeight.w600, fontSize: 14),
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: const Color(0xFFF0F9FF),
                side: const BorderSide(color: Color(0xFFBAE6FD)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(width: 12),

            // Add Request Button (ns-btn-primary matching WardProvisions.tsx)
            ElevatedButton(
              onPressed: _showAddModal,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7), // bg-brand-600
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), // rounded-xl
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.add, size: 16, color: Colors.white), // Plus w-4 h-4
                  const SizedBox(width: 8), // gap-2
                  Text(
                    AppTranslations.pick(
                      lang,
                      en: 'Add Provision Request',
                      mr: 'तरतूद मागणी जोडा',
                      hi: 'प्रावधान मांग जोड़ें',
                    ),
                    style: const TextStyle(
                      fontSize: 14, // text-sm
                      fontWeight: FontWeight.w600, // font-semibold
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

  Widget _buildFilterToolbar(String lang) {
    final statuses = [
      ('All', AppTranslations.t('common.all', lang: lang)),
      ('Pending', _localizedStatus('Pending', lang)),
      ('Approved', _localizedStatus('Approved', lang)),
      ('Partially Approved', _localizedStatus('Partially Approved', lang)),
      ('Rejected', _localizedStatus('Rejected', lang)),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(color: Color(0x04000000), blurRadius: 4, offset: Offset(0, 1)),
        ],
      ),
      child: Column(
        children: [
          // Row 1: Search & Area Dropdown
          Row(
            children: [
              Expanded(
                flex: 3,
                child: SizedBox(
                  height: 42,
                  child: TextField(
                    controller: _searchController,
                    onChanged: (val) => setState(() {
                      _searchTerm = val;
                      _displayedLimit = 20;
                    }),
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: AppTranslations.pick(
                        lang,
                        en: 'Search project title, category, area or ref...',
                        mr: 'प्रकल्प शीर्षक, वर्गवारी, परिसर किंवा संदर्भ शोधा...',
                        hi: 'परियोजना शीर्षक, श्रेणी, क्षेत्र या संदर्भ खोजें...',
                      ),
                      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                      prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF94A3B8)),
                      suffixIcon: _searchTerm.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 16, color: Color(0xFF64748B)),
                              onPressed: () {
                                _searchController.clear();
                                setState(() {
                                  _searchTerm = '';
                                  _displayedLimit = 20;
                                });
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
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
              const SizedBox(width: 12),
              Expanded(
                flex: 1,
                child: AppDropdown<String>(
                  value: _uniqueAreas.contains(_selectedArea) ? _selectedArea : 'All',
                  height: 42,
                  prefixIcon: const Icon(Icons.location_on_outlined, size: 16, color: Color(0xFF94A3B8)),
                  backgroundColor: const Color(0xFFF8FAFC),
                  borderColor: const Color(0xFFE2E8F0),
                  items: _uniqueAreas.map((area) {
                    final label = area == 'All'
                        ? AppTranslations.pick(lang, en: 'All Areas', mr: 'सर्व परिसर', hi: 'सभी क्षेत्र')
                        : AppTranslations.getAreaName(area, lang);
                    return DropdownMenuItem(
                      value: area,
                      child: area == 'All'
                          ? Text(label, overflow: TextOverflow.ellipsis)
                          : AppTranslatedText(
                              label,
                              targetLanguage: lang,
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
            ],
          ),
          const SizedBox(height: 12),

          // Row 2: Status Filter Pills & Grid/Table Toggle
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: statuses.map((entry) {
                      final key = entry.$1;
                      final label = entry.$2;
                      final isSelected = _selectedStatus == key;
                      final count = AppTranslations.formatDigits('${_statusCount(key)}', lang);
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: InkWell(
                          onTap: () => setState(() {
                            _selectedStatus = key;
                            _displayedLimit = 20;
                          }),
                          borderRadius: BorderRadius.circular(100),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                            decoration: BoxDecoration(
                              color: isSelected ? const Color(0xFF0284C7) : Colors.white,
                              borderRadius: BorderRadius.circular(100),
                              border: Border.all(
                                color: isSelected ? const Color(0xFF0284C7) : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: isSelected ? Colors.white : const Color(0xFF475569),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? Colors.white.withValues(alpha: 0.2)
                                        : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(100),
                                  ),
                                  child: Text(
                                    count,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: isSelected ? Colors.white : const Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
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
                      label: AppTranslations.pick(lang, en: 'Grid', mr: 'ग्रिड', hi: 'ग्रिड'),
                      isActive: _viewMode == 'grid',
                      onTap: () => setState(() => _viewMode = 'grid'),
                    ),
                    const SizedBox(width: 4),
                    _buildViewToggleButton(
                      icon: Icons.table_rows_rounded,
                      label: AppTranslations.pick(lang, en: 'Table', mr: 'तक्ता', hi: 'तालिका'),
                      isActive: _viewMode == 'table',
                      onTap: () => setState(() => _viewMode = 'table'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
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
          boxShadow: isActive
              ? [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 2, offset: const Offset(0, 1))]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: isActive ? const Color(0xFF0369A1) : const Color(0xFF64748B)),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isActive ? const Color(0xFF0369A1) : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = DesktopResponsive.adaptiveGridColumns(
          constraints.maxWidth,
          targetCardWidth: 300,
          spacing: 20,
          minColumns: 2,
          maxColumns: 6,
        );
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: crossAxisCount * 2,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 20,
            mainAxisSpacing: 20,
            mainAxisExtent: 260,
          ),
          itemBuilder: (_, _) => Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            padding: const EdgeInsets.all(20),
            child: const Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0284C7)),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCardGrid(List<WardProvisionModel> items, String lang) {
    if (items.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(48),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          children: [
            const Icon(Icons.folder_open_outlined, size: 48, color: Color(0xFFCBD5E1)),
            const SizedBox(height: 12),
            Text(
              AppTranslations.pick(
                lang,
                en: 'No provision records found',
                mr: 'कोणत्याही तरतुदी आढळल्या नाहीत',
                hi: 'कोई प्रावधान रिकॉर्ड नहीं मिला',
              ),
              style: const TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w500),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = DesktopResponsive.adaptiveGridColumns(
          constraints.maxWidth,
          targetCardWidth: 300,
          spacing: 20,
          minColumns: 2,
          maxColumns: 6,
        );
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 20,
            mainAxisSpacing: 20,
            mainAxisExtent: 330,
          ),
          itemBuilder: (context, index) => _buildDesktopProvisionCard(items[index], lang),
        );
      },
    );
  }

  Widget _buildDesktopProvisionCard(WardProvisionModel item, String lang) {
    final hasPartialSanction =
        item.sanctionedAmount != null && item.sanctionedAmount! < item.requestedAmount;

    return InkWell(
      onTap: () => _showUpdateModal(item),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: const [
            BoxShadow(color: Color(0x04000000), blurRadius: 4, offset: Offset(0, 1)),
          ],
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Status Badge & Category Chip
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildStatusBadge(item.status, lang),
                const SizedBox(width: 8),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: AppTranslatedText(
                      lang == 'en' ? item.category.toUpperCase() : item.category,
                      targetLanguage: lang,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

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
            const SizedBox(height: 10),

            // Requested vs Sanctioned Box
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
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
                          AppTranslations.pick(lang, en: 'Requested', mr: 'मागितलेले', hi: 'मांगी गई'),
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _formatCurrency(item.requestedAmount, lang),
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: hasPartialSanction ? const Color(0xFF64748B) : const Color(0xFF0F172A),
                            decoration: hasPartialSanction ? TextDecoration.lineThrough : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(width: 1, height: 26, color: const Color(0xFFE2E8F0)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppTranslations.pick(lang, en: 'Sanctioned', mr: 'मंजूर', hi: 'स्वीकृत'),
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.sanctionedAmount != null ? _formatCurrency(item.sanctionedAmount!, lang) : '—',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: item.sanctionedAmount != null ? const Color(0xFF0284C7) : const Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const Spacer(),

            // Area, Ref & Date
            Row(
              children: [
                const Icon(Icons.location_on_outlined, size: 14, color: Color(0xFF0284C7)),
                const SizedBox(width: 4),
                Expanded(
                  child: AppTranslatedText(
                    item.area.isNotEmpty ? AppTranslations.getAreaName(item.area, lang) : '-',
                    targetLanguage: lang,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _formatDate(item.sanctionedDate ?? item.requestedDate, lang),
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                ),
              ],
            ),
            if (item.letterReference.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                '${AppTranslations.pick(lang, en: 'Ref', mr: 'संदर्भ', hi: 'संदर्भ')}: ${AppTranslations.formatDigits(item.letterReference, lang)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
              ),
            ],
            const SizedBox(height: 10),
            const Divider(height: 1, color: Color(0xFFF1F5F9)),
            const SizedBox(height: 8),

            // Footer Actions
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                InkWell(
                  onTap: () => _showUpdateModal(item),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.edit_outlined, size: 15, color: Color(0xFF0284C7)),
                        const SizedBox(width: 5),
                        Text(
                          AppTranslations.pick(lang, en: 'Update Sanction', mr: 'मंजुरी अद्ययावत करा', hi: 'स्वीकृति अपडेट करें'),
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF0284C7)),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 17, color: Color(0xFFDC2626)),
                  tooltip: AppTranslations.getCommon('delete', lang),
                  constraints: const BoxConstraints(),
                  padding: const EdgeInsets.all(4),
                  onPressed: () => _showDeleteConfirm(item),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTableCard(String lang) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [BoxShadow(color: Color(0x04000000), blurRadius: 4, offset: Offset(0, 1))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Column(
          children: [
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_filteredProvisions.isEmpty)
              Padding(
                padding: const EdgeInsets.all(48),
                child: Column(
                  children: [
                    const Icon(Icons.folder_open_outlined, size: 48, color: Color(0xFFCBD5E1)),
                    const SizedBox(height: 12),
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'No provision records found',
                        mr: 'कोणत्याही तरतुदी आढळल्या नाहीत',
                        hi: 'कोई प्रावधान रिकॉर्ड नहीं मिला',
                      ),
                      style: const TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              )
            else
              DesktopFullWidthTable(
                child: DataTable(
                  headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
                  dataRowMinHeight: 56,
                  dataRowMaxHeight: double.infinity,
                  columnSpacing: 28,
                  horizontalMargin: 24,
                  columns: [
                    DataColumn(label: Text(AppTranslations.pick(lang, en: 'Project Title / Ref', mr: 'प्रकल्प शीर्षक / संदर्भ', hi: 'परियोजना शीर्षक / संदर्भ'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)))),
                    DataColumn(label: Text(AppTranslations.pick(lang, en: 'Area', mr: 'परिसर', hi: 'क्षेत्र'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)))),
                    DataColumn(label: Text(AppTranslations.pick(lang, en: 'Sanctioned / Demanded', mr: 'मंजूर / मागितलेले', hi: 'स्वीकृत / मांगी गई'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)))),
                    DataColumn(label: Text(AppTranslations.pick(lang, en: 'Status', mr: 'स्थिती', hi: 'स्थिति'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)))),
                    DataColumn(label: Text(AppTranslations.pick(lang, en: 'Date', mr: 'दिनांक', hi: 'दिनांक'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)))),
                    DataColumn(label: Text(AppTranslations.pick(lang, en: 'Actions', mr: 'कृती', hi: 'कार्रवाई'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)))),
                  ],
                  rows: _visibleProvisions.map((item) {
                    final displayAmount = item.sanctionedAmount ?? item.requestedAmount;
                    return DataRow(
                      cells: [
                        DataCell(
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 300),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AppTranslatedText(
                                    item.title,
                                    targetLanguage: lang,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A)),
                                  ),
                                  const SizedBox(height: 3),
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF1F5F9),
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: AppTranslatedText(
                                          lang == 'en' ? item.category.toUpperCase() : item.category,
                                          targetLanguage: lang,
                                          style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                        ),
                                      ),
                                      if (item.letterReference.isNotEmpty) ...[
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            '${AppTranslations.pick(lang, en: 'Ref', mr: 'संदर्भ', hi: 'संदर्भ')}: ${AppTranslations.formatDigits(item.letterReference, lang)}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        DataCell(
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 180),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: AppTranslatedText(
                                AppTranslations.getAreaName(item.area, lang),
                                targetLanguage: lang,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, color: Color(0xFF334155)),
                              ),
                            ),
                          ),
                        ),
                        DataCell(
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(_formatCurrency(displayAmount, lang), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                              if (item.sanctionedAmount != null && item.sanctionedAmount! < item.requestedAmount)
                                Text(
                                  '${AppTranslations.pick(lang, en: 'Demanded', mr: 'मागितलेले', hi: 'मांगी गई')}: ${_formatCurrency(item.requestedAmount, lang)}',
                                  style: const TextStyle(fontSize: 10, decoration: TextDecoration.lineThrough, color: Color(0xFF94A3B8)),
                                ),
                            ],
                          ),
                        ),
                        DataCell(_buildStatusBadge(item.status, lang)),
                        DataCell(Text(_formatDate(item.sanctionedDate ?? item.requestedDate, lang), style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)))),
                        DataCell(
                          Row(
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 18, color: Color(0xFF64748B)),
                                tooltip: AppTranslations.pick(lang, en: 'Update Sanction', mr: 'मंजुरी अद्ययावत करा', hi: 'स्वीकृति अपडेट करें'),
                                onPressed: () => _showUpdateModal(item),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 18, color: Color(0xFFDC2626)),
                                tooltip: AppTranslations.getCommon('delete', lang),
                                onPressed: () => _showDeleteConfirm(item),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBadge(String status, String lang) {
    Color bg;
    Color text;
    Color border;
    IconData icon;

    if (status == 'Approved') {
      bg = const Color(0xFFF0F9FF);
      text = const Color(0xFF0369A1);
      border = const Color(0xFFBAE6FD);
      icon = Icons.check_circle_outline;
    } else if (status == 'Partially Approved') {
      bg = const Color(0xFFF0F9FF);
      text = const Color(0xFF0369A1);
      border = const Color(0xFFBAE6FD);
      icon = Icons.check_circle_outline;
    } else if (status == 'Rejected') {
      bg = const Color(0xFFF1F5F9);
        text = const Color(0xFF475569);
        border = const Color(0xFFCBD5E1);
      icon = Icons.cancel_outlined;
    } else {
      bg = const Color(0xFFF8FAFC);
      text = const Color(0xFF334155);
      border = const Color(0xFFCBD5E1);
      icon = Icons.access_time;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: text),
          const SizedBox(width: 4),
          Text(_localizedStatus(status, lang), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: text)),
        ],
      ),
    );
  }
}
