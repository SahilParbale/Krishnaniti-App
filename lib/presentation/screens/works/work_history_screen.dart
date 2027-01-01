import 'package:flutter/material.dart';
import 'package:nagarsevak_mobile/core/services/form_draft_service.dart';
import 'package:nagarsevak_mobile/presentation/providers/tenant_provider.dart';
import 'package:nagarsevak_mobile/presentation/widgets/draft_status_banner.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../data/models/work_history_model.dart';
import '../../../data/repositories/work_history_repository.dart';
import '../../../core/localization/app_translations.dart';
import '../../../core/services/realtime_sync_service.dart';
import '../../../core/services/translation_service.dart';
import '../../providers/language_provider.dart';
import '../../navigation/app_drawer.dart';
import '../../widgets/app_modal_sheet.dart';
import '../../widgets/app_required_fields_dialog.dart';
import '../../widgets/app_date_picker.dart';
import '../../widgets/app_dropdown.dart';
import '../../widgets/app_filter_pickers.dart';
import '../../widgets/app_pdf_button.dart';
import '../../widgets/app_load_more_footer.dart';
import '../../widgets/app_shimmer_card.dart';
import 'ahwal_report_generator.dart';
import 'work_detail_screen.dart';
import 'work_report_generator.dart';

/// WorkHistory Screen matching EXACTLY the web page:
/// Nagarsevak-Managment/src/pages/works/WorkHistory.tsx
class WorkHistoryScreen extends ConsumerStatefulWidget {
  const WorkHistoryScreen({super.key});

  @override
  ConsumerState<WorkHistoryScreen> createState() => _WorkHistoryScreenState();
}

class _WorkHistoryScreenState extends ConsumerState<WorkHistoryScreen>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['works', 'work_feedback'];

  @override
  void onRealtimeSync() => _fetchData(showLoading: false);
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _areaSearchCtrl = TextEditingController();
  final TextEditingController _dateSearchCtrl = TextEditingController();

  String _viewMode = 'grid'; // 'grid' | 'report' matching WorkHistory.tsx line 42
  String _statusFilter = 'All';

  bool _loading = true;
  List<WorkHistoryModel> _items = [];

  int _displayedLimit = 20;

  // Ahwal Selection Mode State matching lines 54-58
  bool _selectionMode = false;
  final Set<String> _selectedWorkIds = {};

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _areaSearchCtrl.dispose();
    _dateSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchData({bool showLoading = true}) async {
    if (showLoading) setState(() => _loading = true);
    final repo = ref.read(workHistoryRepoProvider);
    final works = await repo.getWorks();
    if (mounted) {
      setState(() {
        _items = works;
        _loading = false;
      });
    }
  }

  // Area Suggestions with counts matching WorkHistory.tsx lines 226-234
  List<Map<String, dynamic>> get _areaSuggestions {
    final Map<String, int> stats = {};
    for (final item in _items) {
      if (item.area.isNotEmpty) {
        stats[item.area] = (stats[item.area] ?? 0) + 1;
      }
    }
    final list = stats.entries.map((e) => {'area': e.key, 'count': e.value}).toList();
    list.sort((a, b) => (b['count'] as int).compareTo(a['count'] as int));
    return list;
  }

  String _formatWorkDate(String raw, String lang) {
    if (raw.trim().isEmpty) return '-';
    final dt = DateTime.tryParse(raw.trim());
    if (dt != null) {
      return AppTranslations.formatDate(dt, lang, pattern: 'MMM d, yyyy');
    }
    return AppTranslations.formatDigits(raw, lang);
  }

  // Date Suggestions with counts matching WorkHistory.tsx lines 237-246
  List<Map<String, dynamic>> _buildDateSuggestions(String lang) {
    final Map<String, ({String label, int count})> stats = {};
    for (final item in _items) {
      if (item.date.isNotEmpty) {
        final dt = DateTime.tryParse(item.date);
        final keyStr = dt != null ? DateFormat('MMM d, yyyy').format(dt) : item.date;
        final labelStr = _formatWorkDate(item.date, lang);
        final prev = stats[keyStr];
        stats[keyStr] = (label: labelStr, count: (prev?.count ?? 0) + 1);
      }
    }
    final list = stats.entries
        .map((e) => {'date': e.key, 'label': e.value.label, 'count': e.value.count})
        .toList();
    list.sort((a, b) => b['date'].toString().compareTo(a['date'].toString()));
    return list;
  }

  // Filtered Items matching lines 248-262
  List<WorkHistoryModel> get _filteredItems {
    final search = AppTranslations.normalizeAsciiDigits(_searchCtrl.text.trim()).toLowerCase();
    final areaSearch = AppTranslations.normalizeAsciiDigits(_areaSearchCtrl.text.trim()).toLowerCase();
    final dateSearch = AppTranslations.normalizeAsciiDigits(_dateSearchCtrl.text.trim()).toLowerCase();

    return _items.where((item) {
      final matchesSearch = search.isEmpty ||
          item.title.toLowerCase().contains(search) ||
          item.description.toLowerCase().contains(search) ||
          item.location.toLowerCase().contains(search);

      final matchesArea = areaSearch.isEmpty ||
          item.area.toLowerCase().contains(areaSearch);

      String formattedDate = item.date;
      try {
        formattedDate = DateFormat('MMM d, yyyy').format(DateTime.parse(item.date));
      } catch (_) {}

      final matchesDate = dateSearch.isEmpty ||
          formattedDate.toLowerCase().contains(dateSearch) ||
          item.date.toLowerCase().contains(dateSearch) ||
          AppTranslations.normalizeAsciiDigits(_formatWorkDate(item.date, 'mr')).toLowerCase().contains(dateSearch) ||
          AppTranslations.normalizeAsciiDigits(_formatWorkDate(item.date, 'hi')).toLowerCase().contains(dateSearch);

      final normalizedItemStatus = item.status.toLowerCase().replaceAll('_', '').replaceAll(' ', '');
      final normalizedFilterStatus = _statusFilter.toLowerCase().replaceAll('_', '').replaceAll(' ', '');
      final matchesStatus = _statusFilter == 'All' || normalizedItemStatus == normalizedFilterStatus;

      return matchesStatus && matchesSearch && matchesArea && matchesDate;
    }).toList();
  }

  List<WorkHistoryModel> get _visibleWorks =>
      _filteredItems.take(_displayedLimit).toList();

  void _toggleSelectionMode() {
    setState(() {
      _selectionMode = !_selectionMode;
      _selectedWorkIds.clear();
    });
  }

  void _handleCardClick(WorkHistoryModel item) {
    if (_selectionMode) {
      setState(() {
        if (_selectedWorkIds.contains(item.id)) {
          _selectedWorkIds.remove(item.id);
        } else {
          _selectedWorkIds.add(item.id);
        }
      });
      return;
    }

    Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => WorkDetailScreen(work: item),
      ),
    ).then((res) {
      if (res == true) _fetchData(showLoading: false);
    });
  }

  // Status Badge matching lines 268-277
  Widget _buildStatusBadge(String status, String lang) {
    switch (status) {
      case 'Completed':
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFE0F2FE),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFBAE6FD)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.check_circle_rounded, size: 12, color: Color(0xFF0284C7)),
              const SizedBox(width: 4),
              Text(
                AppTranslations.getStatus('completed', lang),
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0369A1)),
              ),
            ],
          ),
        );
      case 'InProgress':
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFDBEAFE),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFBFDBFE)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.build_rounded, size: 12, color: Color(0xFF2563EB)),
              const SizedBox(width: 4),
              Text(
                AppTranslations.getStatus('in_progress', lang),
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8)),
              ),
            ],
          ),
        );
      default:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.access_time_rounded, size: 12, color: Color(0xFF64748B)),
              const SizedBox(width: 4),
              Text(
                AppTranslations.getStatus('planned', lang),
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
              ),
            ],
          ),
        );
    }
  }

  // Create Work Modal matching WorkHistory.tsx lines 625-715
  void _openAddWorkModal() {
    final lang = ref.read(appLanguageProvider);
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final locCtrl = TextEditingController();
    final areaCtrl = TextEditingController();
    final benCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    DateTime? completionDate;
    bool isGeneratingAI = false;
    bool isSaving = false;

    final draft = FormDraftBinding(
      draftKey: 'work_form',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'title': titleCtrl,
        'desc': descCtrl,
        'loc': locCtrl,
        'area': areaCtrl,
        'ben': benCtrl,
        'amt': amtCtrl,
      },
      extraValues: () => {
        'completionDate': completionDate?.toIso8601String(),
      },
      restoreExtra: (extra) {
        final raw = extra['completionDate']?.toString();
        if (raw != null && raw.isNotEmpty) {
          completionDate = DateTime.tryParse(raw);
        }
      },
      hasExtraChanges: () => completionDate != null,
      resetExtra: () => completionDate = null,
    );
    draft.attachAndRestore();
    var modalAlive = true;

    InputDecoration inputDec({String? hint, String? prefixText}) {
      return InputDecoration(
        hintText: hint,
        prefixText: prefixText,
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
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 1. FIXED HEADER
                  AppModalHeader(
                    icon: Icons.handyman_rounded,
                    title: AppTranslations.t('work_history.modal_title', lang: lang),
                    subtitle: AppTranslations.pick(
                      lang,
                      en: 'Record project title, ward location and cost',
                      mr: 'कामाचा तपशील, स्थान व खर्च नोंदवा',
                      hi: 'कार्य का विवरण, स्थान और लागत दर्ज करें',
                    ),
                    onClose: () => Navigator.pop(sheetCtx),
                  ),

                  // 2. SCROLLABLE FORM BODY
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: EdgeInsets.fromLTRB(
                        20,
                        16,
                        20,
                        12 + MediaQuery.of(sheetCtx).viewInsets.bottom,
                      ),
                      children: [
                        DraftStatusBanner(
                          visible: draft.hasDraft,
                          lang: lang,
                          onClear: () => draft.clearDraft(),
                        ),
                        // Project Title *
                        AppFieldLabel(
                          label: AppTranslations.t('work_history.project_title', lang: lang),
                          isRequired: true,
                        ),
                        TextField(
                          controller: titleCtrl,
                          onChanged: (_) => setModalState(() {}),
                          decoration: inputDec(
                            hint: AppTranslations.pick(
                              lang,
                              en: 'Enter project name / tender description...',
                              mr: 'प्रकल्पाचे नाव / कामाचे वर्णन प्रविष्ट करा...',
                              hi: 'परियोजना का नाम / कार्य विवरण दर्ज करें...',
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Description + AI Auto-Draft
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            AppFieldLabel(
                              label: AppTranslations.t('work_history.description', lang: lang),
                              isRequired: false,
                            ),
                            TextButton.icon(
                              onPressed: isGeneratingAI || titleCtrl.text.trim().isEmpty
                                  ? null
                                  : () async {
                                      setModalState(() => isGeneratingAI = true);
                                      await Future.delayed(const Duration(milliseconds: 500));
                                      final titleText = titleCtrl.text.trim();
                                      descCtrl.text = AppTranslations.pick(
                                        lang,
                                        en: 'Under $titleText, development work will be completed on schedule using high-quality materials for citizens.',
                                        mr: '$titleText अंतर्गत नागरिकांसाठी दर्जेदार साहित्याचा वापर करून विकास काम वेळेत पूर्ण केले जाईल.',
                                        hi: '$titleText के अंतर्गत नागरिकों के लिए उच्च गुणवत्ता वाली सामग्री का उपयोग करके विकास कार्य समय पर पूरा किया जाएगा।',
                                      );
                                      if (stCtx.mounted) setModalState(() => isGeneratingAI = false);
                                    },
                              icon: isGeneratingAI
                                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                  : const Icon(Icons.auto_awesome, size: 14, color: Color(0xFF0284C7)),
                              label: Text(
                                isGeneratingAI
                                    ? AppTranslations.pick(lang, en: 'Generating...', mr: 'तयार होत आहे...', hi: 'तैयार हो रहा है...')
                                    : AppTranslations.pick(lang, en: 'Auto-Generate', mr: 'AI द्वारे तयार करा', hi: 'AI से बनाएं'),
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF0284C7)),
                              ),
                            ),
                          ],
                        ),
                        TextField(
                          controller: descCtrl,
                          maxLines: 3,
                          decoration: inputDec(
                            hint: AppTranslations.pick(
                              lang,
                              en: 'Detailed scope of civil work...',
                              mr: 'कामाचा विस्तृत तपशील, आवश्यकता किंवा उद्दिष्ट...',
                              hi: 'विकास कार्य का विस्तृत विवरण...',
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          AppTranslations.t('work_history.auto_draft_hint', lang: lang),
                          style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                        ),
                        const SizedBox(height: 14),

                        // Side-by-side: Location & Area
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppFieldLabel(
                                    label: AppTranslations.t('work_history.location', lang: lang),
                                    isRequired: false,
                                  ),
                                  TextField(
                                    controller: locCtrl,
                                    decoration: inputDec(
                                      hint: AppTranslations.pick(lang, en: 'Landmark / Chowk...', mr: 'उदा. मुख्य चौक, मंदिर परिसर', hi: 'उदा. मुख्य चौक, मंदिर परिसर'),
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
                                    label: AppTranslations.t('work_history.area_locality', lang: lang),
                                    isRequired: false,
                                  ),
                                  TextField(
                                    controller: areaCtrl,
                                    decoration: inputDec(
                                      hint: AppTranslations.formatDigits(
                                        AppTranslations.pick(lang, en: 'e.g. Sector 5, Prabhag 12...', mr: 'उदा. सेक्टर 5, प्रभाग 12', hi: 'उदा. सेक्टर 5, वार्ड 12'),
                                        lang,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Side-by-side: Completion Date & People Benefited
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppFieldLabel(
                                    label: AppTranslations.t('work_history.completion_date', lang: lang),
                                    isRequired: false,
                                  ),
                                  InkWell(
                                    onTap: () async {
                                      final picked = await showThemedDatePicker(
                                        context: sheetCtx,
                                        initialDate: completionDate ?? DateTime.now(),
                                        firstDate: DateTime(2015),
                                        lastDate: DateTime(2035),
                                      );
                                      if (picked != null) {
                                        setModalState(() => completionDate = picked);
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
                                              completionDate != null
                                                  ? AppTranslations.formatDate(completionDate!, lang, pattern: 'dd MMM yyyy')
                                                  : AppTranslations.pick(lang, en: 'Select date', mr: 'तारीख निवडा', hi: 'तिथि चुनें'),
                                              style: TextStyle(
                                                fontSize: 13,
                                                color: completionDate != null ? const Color(0xFF0F172A) : const Color(0xFF94A3B8),
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          if (completionDate != null)
                                            GestureDetector(
                                              onTap: () {
                                                setModalState(() => completionDate = null);
                                                draft.notifyChanged();
                                              },
                                              child: const Icon(Icons.close_rounded, size: 15, color: Color(0xFF64748B)),
                                            ),
                                        ],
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
                                  AppFieldLabel(
                                    label: AppTranslations.t('work_history.people_benefited', lang: lang),
                                    isRequired: false,
                                  ),
                                  TextField(
                                    controller: benCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: inputDec(
                                      hint: AppTranslations.t('work_history.people_benefited_placeholder', lang: lang),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Total Amount Spent
                        AppFieldLabel(
                          label: AppTranslations.t('work_history.total_amount_spent', lang: lang),
                          isRequired: false,
                        ),
                        TextField(
                          controller: amtCtrl,
                          keyboardType: TextInputType.number,
                          decoration: inputDec(
                            hint: AppTranslations.t('work_history.amount_placeholder', lang: lang),
                            prefixText: '₹ ',
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Action Buttons (Scrolls together with form)
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  side: const BorderSide(color: Color(0xFFCBD5E1)),
                                ),
                                onPressed: () => Navigator.pop(sheetCtx),
                                child: Text(
                                  AppTranslations.t('work_history.cancel', lang: lang),
                                  style: const TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.bold),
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
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                                icon: isSaving
                                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                    : const Icon(Icons.save_rounded, size: 18),
                                label: Text(
                                  AppTranslations.t('work_history.save_project', lang: lang),
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                ),
                                onPressed: isSaving
                                    ? null
                                    : () async {
                                        final title = titleCtrl.text.trim();
                                        final ok = await validateAndShowRequiredPopup(
                                          sheetCtx,
                                          lang: lang,
                                          fields: [
                                            RequiredFieldCheck(
                                              AppTranslations.t('work_history.project_title', lang: lang),
                                              title.isEmpty,
                                            ),
                                          ],
                                        );
                                        if (!ok) return;

                                        setModalState(() => isSaving = true);
                                        try {
                                          final dateStr = completionDate != null
                                              ? DateFormat('yyyy-MM-dd').format(completionDate!)
                                              : '';
                                          final newWork = WorkHistoryModel(
                                            id: 'work-${DateTime.now().millisecondsSinceEpoch}',
                                            source: 'Manual',
                                            title: title,
                                            description: descCtrl.text.trim(),
                                            location: locCtrl.text.trim(),
                                            area: areaCtrl.text.trim(),
                                            status: 'Planned',
                                            date: dateStr,
                                            peopleBenefited: int.tryParse(AppTranslations.normalizeAsciiDigits(benCtrl.text.trim())),
                                            amount: double.tryParse(AppTranslations.normalizeAsciiDigits(amtCtrl.text.trim())),
                                            feedbackRating: 5.0,
                                            feedbackCount: 0,
                                          );

                                          final repo = ref.read(workHistoryRepoProvider);
                                          await repo.addWork(newWork);
                                          await draft.markSubmitted();
                                          if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                                          await _fetchData(showLoading: false);
                                          if (mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text(AppTranslations.t('work_history.work_added', lang: lang)),
                                                backgroundColor: const Color(0xFF0284C7),
                                              ),
                                            );
                                          }
                                        } catch (e) {
                                          if (mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text('${AppTranslations.t('work_history.work_failed', lang: lang)}: $e'),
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
                          ],
                        ),
                        const SizedBox(height: 10),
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

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final filtered = _filteredItems;
    final dateSuggestions = _buildDateSuggestions(lang);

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
                AppTranslations.getNavTitle('work_history', lang),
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
                    ? 'विकासकामे व प्रगती अहवाल'
                    : (lang == 'hi'
                        ? 'विकास कार्य और प्रगति रिपोर्ट'
                        : 'Civic development works & progress'),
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
              icon: Icon(
                _selectionMode ? Icons.close_rounded : Icons.fact_check_outlined,
                color: Colors.white,
              ),
              tooltip: _selectionMode
                  ? AppTranslations.pick(lang, en: 'Cancel Selection', mr: 'निवड रद्द करा', hi: 'चयन रद्द करें')
                  : (lang == 'mr' ? 'अहवाल तयार करा' : (lang == 'hi' ? 'अहवाल बनाएं' : 'Generate Ahwal')),
              onPressed: _toggleSelectionMode,
            ),
          ],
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
                  setState(() => _viewMode = isLeft ? 'grid' : 'report'),
            ),

            // Pinned Search & Filter Section matching Letters screen
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Column(
                children: [
                  // Row 1: Search Input + Status Dropdown + PDF Icon Button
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
                                en: 'Search works, description or location...',
                                mr: 'कामे, वर्णन किंवा ठिकाण शोधा...',
                                hi: 'कार्य, विवरण या स्थान खोजें...',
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
                              AppTranslations.pick(lang, en: 'All Status', mr: 'सर्व स्थिती', hi: 'सभी स्थिति'),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'Planned',
                            child: Text(
                              AppTranslations.getStatus('planned', lang),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'InProgress',
                            child: Text(
                              AppTranslations.getStatus('in_progress', lang),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'Completed',
                            child: Text(
                              AppTranslations.getStatus('completed', lang),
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
                        tooltip: lang == 'mr' ? 'अहवाल' : (lang == 'hi' ? 'रिपोर्ट' : 'Download Report'),
                        onPressed: () {
                          WorkReportGenerator.generateAndPrintWorkReport(
                            works: filtered,
                            areaFilter: _areaSearchCtrl.text.isNotEmpty
                                ? _areaSearchCtrl.text
                                : 'All Areas',
                            lang: lang,
                          );
                        },
                      ),
                    ],
                  ),

                  const SizedBox(height: 8),

                  // Row 2: Area Picker Pill & Date Picker Pill
                  Row(
                    children: [
                      Expanded(
                        child: AppFilterPickerButton(
                          icon: Icons.location_on_outlined,
                          placeholder: AppTranslations.pick(
                            lang,
                            en: 'Search area...',
                            mr: 'परिसर शोधा...',
                            hi: 'क्षेत्र खोजें...',
                          ),
                          value: _areaSearchCtrl.text.isEmpty ? null : _areaSearchCtrl.text,
                          lang: lang,
                          translateDynamic: true,
                          onTap: () => _openAreaPicker(lang),
                          onClear: () => setState(() {
                            _areaSearchCtrl.clear();
                            _displayedLimit = 20;
                          }),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AppFilterPickerButton(
                          icon: Icons.calendar_today_outlined,
                          placeholder: AppTranslations.pick(
                            lang,
                            en: 'Filter date...',
                            mr: 'तारीख फिल्टर...',
                            hi: 'तिथि फ़िल्टर...',
                          ),
                          value: _dateSearchCtrl.text.isEmpty ? null : _dateSearchCtrl.text,
                          lang: lang,
                          onTap: () => _openDatePicker(lang, dateSuggestions),
                          onClear: () => setState(() {
                            _dateSearchCtrl.clear();
                            _displayedLimit = 20;
                          }),
                        ),
                      ),
                    ],
                  ),

                  // Active filter chips bar
                  if (_areaSearchCtrl.text.isNotEmpty ||
                      _dateSearchCtrl.text.isNotEmpty ||
                      _statusFilter != 'All' ||
                      _searchCtrl.text.isNotEmpty) ...[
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
                              label: _statusLabel(_statusFilter, lang),
                              lang: lang,
                              onDelete: () => setState(() {
                                _statusFilter = 'All';
                                _displayedLimit = 20;
                              }),
                            ),
                          if (_areaSearchCtrl.text.isNotEmpty)
                            AppActiveFilterChip(
                              label: _areaSearchCtrl.text,
                              prefix: '${AppTranslations.pick(lang, en: "Area", mr: "परिसर", hi: "क्षेत्र")}: ',
                              translateDynamic: true,
                              lang: lang,
                              onDelete: () => setState(() {
                                _areaSearchCtrl.clear();
                                _displayedLimit = 20;
                              }),
                            ),
                          if (_dateSearchCtrl.text.isNotEmpty)
                            AppActiveFilterChip(
                              label: _dateSearchCtrl.text,
                              prefix: '${AppTranslations.pick(lang, en: "Date", mr: "तारीख", hi: "तिथि")}: ',
                              lang: lang,
                              onDelete: () => setState(() {
                                _dateSearchCtrl.clear();
                                _displayedLimit = 20;
                              }),
                            ),
                          InkWell(
                            onTap: _clearAllFilters,
                            borderRadius: BorderRadius.circular(12),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              child: Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'Clear all',
                                  mr: 'सर्व साफ करा',
                                  hi: 'सभी साफ़ करें',
                                ),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF0284C7),
                                  fontWeight: FontWeight.w600,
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

            const Divider(height: 1, thickness: 1, color: Color(0xFFE2E8F0)),

            // Pinned Ahwal Selection Banner when active
            if (_selectionMode)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0F9FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFBAE6FD)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          color: Color(0xFF0284C7),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          AppTranslations.formatDigits('${_selectedWorkIds.length}', lang),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              lang == 'mr'
                                  ? 'कामे निवडली (Ahwal)'
                                  : (lang == 'hi' ? 'कार्य चयनित (Ahwal)' : 'Works Selected'),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            Text(
                              lang == 'mr'
                                  ? 'अहवालात समाविष्ट करण्यासाठी कामे निवडा'
                                  : (lang == 'hi'
                                      ? 'अहवाल में शामिल करने के लिए कार्य चुनें'
                                      : 'Select works to include in Ahwal report.'),
                              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: _toggleSelectionMode,
                        child: Text(
                          lang == 'mr' ? 'रद्द' : (lang == 'hi' ? 'रद्द करें' : 'Cancel'),
                          style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                        ),
                      ),
                      AppPdfButton.icon(
                        tooltip: lang == 'mr' ? 'अहवाल पहा' : (lang == 'hi' ? 'पूर्वावलोकन' : 'Preview'),
                        onPressed: _selectedWorkIds.isEmpty
                            ? null
                            : () {
                                final selected = _items
                                    .where((w) => _selectedWorkIds.contains(w.id))
                                    .toList();
                                AhwalReportGenerator.generateAndPrintAhwal(
                                  selectedWorks: selected,
                                  lang: lang,
                                );
                              },
                      ),
                    ],
                  ),
                ),
              ),

            // Main Scrollable Body
            Expanded(
              child: _loading
                  ? const AppShimmerList(count: 6)
                  : filtered.isEmpty
                      ? _buildEmptyState(lang)
                      : RefreshIndicator(
                          onRefresh: _fetchData,
                          color: const Color(0xFF0284C7),
                          child: ListView(
                            padding: const EdgeInsets.only(top: 12),
                            children: [
                              if (_viewMode == 'report')
                                _buildReportTableView(lang, _visibleWorks)
                              else
                                _buildCardsGridView(lang, _visibleWorks),
                              AppLoadMoreFooter(
                                currentCount: _visibleWorks.length,
                                totalCount: filtered.length,
                                pageSize: 20,
                                onLoadMore: () {
                                  setState(() => _displayedLimit += 20);
                                },
                                label: lang == 'mr'
                                    ? 'कामे'
                                    : (lang == 'hi' ? 'कार्य' : 'works'),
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
          onPressed: _openAddWorkModal,
          icon: const Icon(Icons.add_rounded, size: 22),
          label: Text(
            lang == 'mr' ? 'नवीन काम नोंदवा' : (lang == 'hi' ? 'नया कार्य जोड़ें' : 'Add Work'),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }

  String _statusLabel(String status, String lang) {
    switch (status) {
      case 'Planned':
        return AppTranslations.getStatus('planned', lang);
      case 'InProgress':
        return AppTranslations.getStatus('in_progress', lang);
      case 'Completed':
        return AppTranslations.getStatus('completed', lang);
      default:
        return AppTranslations.pick(lang, en: 'All', mr: 'सर्व', hi: 'सभी');
    }
  }

  void _clearAllFilters() {
    setState(() {
      _searchCtrl.clear();
      _areaSearchCtrl.clear();
      _dateSearchCtrl.clear();
      _statusFilter = 'All';
      _displayedLimit = 20;
    });
  }

  void _openAreaPicker(String lang) {
    final areas = _areaSuggestions
        .map((a) => MapEntry(a['area'] as String, a['count'] as int))
        .toList();
    AppAreaPickerSheet.show(
      context: context,
      initialArea: _areaSearchCtrl.text,
      areas: areas,
      lang: lang,
      onSelect: (val) {
        setState(() {
          if (val == null || val.isEmpty) {
            _areaSearchCtrl.clear();
          } else {
            _areaSearchCtrl.text = val;
          }
          _displayedLimit = 20;
        });
      },
    );
  }

  void _openDatePicker(String lang, List<Map<String, dynamic>> dateSuggestions) {
    final dates = dateSuggestions
        .map((d) => MapEntry(d['label'] as String, d['count'] as int))
        .toList();
    AppDateFilterSheet.show(
      context: context,
      initialDate: _dateSearchCtrl.text,
      dates: dates,
      lang: lang,
      onPickCalendar: () => _openCalendarPicker(lang),
      onSelect: (val) {
        setState(() {
          if (val == null || val.isEmpty) {
            _dateSearchCtrl.clear();
          } else {
            _dateSearchCtrl.text = val;
          }
          _displayedLimit = 20;
        });
      },
    );
  }

  Future<void> _openCalendarPicker(String lang) async {
    final picked = await showThemedDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (picked != null && mounted) {
      setState(() {
        _dateSearchCtrl.text = AppTranslations.formatDate(
          picked,
          lang,
          pattern: 'MMM d, yyyy',
        );
        _displayedLimit = 20;
      });
    }
  }

  Widget _buildEmptyState(String lang) {
    final hasFilters = _searchCtrl.text.isNotEmpty ||
        _areaSearchCtrl.text.isNotEmpty ||
        _dateSearchCtrl.text.isNotEmpty ||
        _statusFilter != 'All';

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(
                Icons.engineering_outlined,
                size: 48,
                color: Color(0xFF94A3B8),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              AppTranslations.pick(
                lang,
                en: 'No Works Found',
                mr: 'कोणतेही काम आढळले नाही',
                hi: 'कोई कार्य नहीं मिला',
              ),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              AppTranslations.pick(
                lang,
                en: 'Try adjusting your search or filter criteria, or add a new work.',
                mr: 'कृपया शोध किंवा फिल्टर बदला, किंवा नवीन काम नोंदवा.',
                hi: 'कृपया खोज या फ़िल्टर बदलें, या नया कार्य जोड़ें।',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 16),
            if (hasFilters)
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
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0284C7),
                  side: const BorderSide(color: Color(0xFF0284C7)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // Cards Grid View matching lines 542-621
  Widget _buildCardsGridView(String lang, List<WorkHistoryModel> items) {
    if (items.isEmpty) {
      return Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.engineering_outlined, size: 48, color: Color(0xFF94A3B8)),
            const SizedBox(height: 12),
            Text(
              lang == 'mr'
                  ? 'कोणतेही काम आढळले नाही'
                  : (lang == 'hi' ? 'कोई कार्य नहीं मिला' : 'No work projects found'),
              style: const TextStyle(fontSize: 14, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (ctx, idx) {
          final item = items[idx];
          final isSelected = _selectedWorkIds.contains(item.id);

          return InkWell(
            onTap: () => _handleCardClick(item),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: item.status == 'Completed'
                    ? const Color(0xFFF0F9FF)
                    : item.status == 'InProgress'
                        ? const Color(0xFFF8FAFC)
                        : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected
                      ? const Color(0xFF0284C7)
                      : item.status == 'Completed'
                          ? const Color(0xFFBAE6FD)
                          : item.status == 'InProgress'
                              ? const Color(0xFFCBD5E1)
                              : const Color(0xFFE2E8F0),
                  width: isSelected ? 2 : 1,
                ),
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
                  // Top Row: Status badge & Source badge with Checkbox in Selection Mode
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildStatusBadge(item.status, lang),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.build_outlined, size: 12, color: Color(0xFF2563EB)),
                                const SizedBox(width: 4),
                                Text(
                                  item.source == 'Manual'
                                      ? (lang == 'mr' ? 'मॅन्युअल' : (lang == 'hi' ? 'मैनुअल' : 'Manual'))
                                      : item.source,
                                  style: const TextStyle(fontSize: 11, color: Color(0xFF475569)),
                                ),
                              ],
                            ),
                          ),
                          if (_selectionMode) ...[
                            const SizedBox(width: 8),
                            Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: isSelected ? const Color(0xFF0284C7) : Colors.white,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: isSelected ? const Color(0xFF0284C7) : const Color(0xFFCBD5E1)),
                              ),
                              child: isSelected ? const Icon(Icons.check, size: 14, color: Colors.white) : null,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Title matching line 577
                  Row(
                    children: [
                      Expanded(
                        child: AppTranslatedText(item.title,
                          targetLanguage: lang,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      const Icon(Icons.chevron_right, size: 20, color: Color(0xFF94A3B8)),
                    ],
                  ),
                  const SizedBox(height: 4),

                  // Description matching line 581
                  AppTranslatedText(item.description,
                    targetLanguage: lang,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
                  ),
                  const SizedBox(height: 12),

                  // Feedback rating banner matching lines 584-589
                  if (item.feedbackCount > 0) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F9FF),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFBAE6FD)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${AppTranslations.formatDigits('${item.feedbackCount}', lang)} ${lang == 'mr' ? "नागरिक अभिप्राय" : (lang == 'hi' ? "नागरिक प्रतिक्रिया" : "Feedbacks")}',
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                          ),
                          Text(
                            AppTranslations.formatDigits('${item.feedbackRating} ★', lang),
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const Divider(height: 1, thickness: 1, color: Color(0xFFE2E8F0)),
                  const SizedBox(height: 10),

                  // Bottom info: Date, Location, Beneficiaries, Amount spent
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.access_time_rounded, size: 13, color: Color(0xFF64748B)),
                          const SizedBox(width: 4),
                          Text(
                            _formatWorkDate(item.date, lang),
                            style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                          ),
                        ],
                      ),
                      if (item.amount != null)
                        Text(
                          AppTranslations.formatDigits('₹ ${item.amount!.toStringAsFixed(0)}', lang),
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                        ),
                    ],
                  ),
                  if (item.location.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.location_on_outlined, size: 13, color: Color(0xFF64748B)),
                        const SizedBox(width: 4),
                        Expanded(
                          child: AppTranslatedText(
                            '${item.location}${item.area.isNotEmpty ? " (${item.area})" : ""}',
                            targetLanguage: lang,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // Report Table View matching lines 460-540
  Widget _buildReportTableView(String lang, List<WorkHistoryModel> items) {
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
      child: Column(
        children: [
          // Table Header Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  AppTranslations.formatDigits(
                    '${lang == "mr" ? "अहवाल तक्ता" : (lang == "hi" ? "रिपोर्ट तालिका" : "Report View")} (${items.length})',
                    lang,
                  ),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A)),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFE2E8F0)),

          // Horizontally Scrollable Data Table matching exactly lines 464-472
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
              columnSpacing: 20,
              columns: [
                DataColumn(label: Text(AppTranslations.getReportColumn('sr_no', lang), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                DataColumn(label: Text(AppTranslations.getReportColumn('work_title', lang), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                DataColumn(label: Text(AppTranslations.getReportColumn('location', lang), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                DataColumn(label: Text(AppTranslations.getReportColumn('status', lang), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                DataColumn(label: Text(lang == 'mr' ? 'स्रोत' : (lang == 'hi' ? 'स्रोत' : 'Source'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                DataColumn(label: Text(AppTranslations.getReportColumn('date', lang), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                DataColumn(label: Text(AppTranslations.getReportColumn('amount', lang), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
              ],
              rows: items.asMap().entries.map((entry) {
                final idx = entry.key;
                final item = entry.value;
                return DataRow(
                  onSelectChanged: (_) => _handleCardClick(item),
                  cells: [
                    DataCell(Text(AppTranslations.formatDigits('${idx + 1}', lang), style: const TextStyle(fontSize: 12))),
                    DataCell(
                      SizedBox(
                        width: 170,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppTranslatedText(item.title,
                              targetLanguage: lang,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                            AppTranslatedText(item.description,
                              targetLanguage: lang,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ),
                    ),
                    DataCell(
                      SizedBox(
                        width: 130,
                        child: AppTranslatedText(
                          '${item.location}${item.area.isNotEmpty ? " (${item.area})" : ""}',
                          targetLanguage: lang,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    DataCell(_buildStatusBadge(item.status, lang)),
                    DataCell(
                      Row(
                        children: [
                          const Icon(Icons.build_outlined, size: 12, color: Color(0xFF2563EB)),
                          const SizedBox(width: 4),
                          item.source == 'Manual'
                              ? Text(
                                  AppTranslations.pick(lang, en: 'Manual', mr: 'मॅन्युअल', hi: 'मैनुअल'),
                                  style: const TextStyle(fontSize: 11.5),
                                )
                              : AppTranslatedText(
                                  item.source,
                                  targetLanguage: lang,
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                        ],
                      ),
                    ),
                    DataCell(
                      Text(_formatWorkDate(item.date, lang), style: const TextStyle(fontSize: 12)),
                    ),
                    DataCell(
                      Text(
                        item.amount != null
                            ? AppTranslations.formatDigits('₹ ${item.amount!.toStringAsFixed(0)}', lang)
                            : '--',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}