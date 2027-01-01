import 'package:flutter/material.dart';
import 'package:nagarsevak_mobile/core/services/form_draft_service.dart';
import 'package:nagarsevak_mobile/presentation/providers/tenant_provider.dart';
import 'package:nagarsevak_mobile/presentation/widgets/draft_status_banner.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/models/improvement_model.dart';
import '../../../data/repositories/improvements_repository.dart';
import '../../navigation/app_drawer.dart';
import '../../../core/localization/app_translations.dart';
import '../../../core/services/realtime_sync_service.dart';
import '../../../core/services/translation_service.dart';
import '../../providers/language_provider.dart';
import '../../widgets/app_modal_sheet.dart';
import '../../widgets/app_required_fields_dialog.dart';
import '../../widgets/app_date_picker.dart';
import '../../widgets/app_pdf_button.dart';
import '../../widgets/app_load_more_footer.dart';
import '../../widgets/app_shimmer_card.dart';
import 'improvement_detail_screen.dart';
import 'improvement_report_generator.dart';
import '../../widgets/app_dropdown.dart';
import '../../widgets/app_filter_pickers.dart';

/// PossibleImprovements Screen matching EXACTLY the web page:
/// Nagarsevak-Managment/src/pages/ward/PossibleImprovements.tsx
class PossibleImprovementsScreen extends ConsumerStatefulWidget {
  const PossibleImprovementsScreen({super.key});

  @override
  ConsumerState<PossibleImprovementsScreen> createState() => _PossibleImprovementsScreenState();
}

class _PossibleImprovementsScreenState extends ConsumerState<PossibleImprovementsScreen>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['improvements'];

  @override
  void onRealtimeSync() => _fetchData(showLoading: false);
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _areaSearchCtrl = TextEditingController();
  final TextEditingController _dateSearchCtrl = TextEditingController();

  String _viewMode = 'grid'; // 'grid' | 'report' matching PossibleImprovements.tsx line 41
  String _statusFilter = 'All'; // 'All' | 'Pending' | 'Planned' | 'In Progress' | 'Complete'

  bool _loading = true;
  List<ImprovementModel> _improvements = [];
  int _displayedLimit = 20;

  List<ImprovementModel> get _visibleImprovements =>
      _filteredImprovements.take(_displayedLimit).toList();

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
    final repo = ref.read(improvementsRepoProvider);
    final items = await repo.getImprovements();
    if (mounted) {
      setState(() {
        _improvements = items;
        _loading = false;
        _displayedLimit = 20;
      });
    }
  }

  // Area suggestions with count matching PossibleImprovements.tsx lines 62-70
  List<Map<String, dynamic>> get _areaSuggestions {
    final Map<String, int> stats = {};
    for (final item in _improvements) {
      if (item.area.isNotEmpty) {
        stats[item.area] = (stats[item.area] ?? 0) + 1;
      }
    }
    final list = stats.entries.map((e) => {'area': e.key, 'count': e.value}).toList();
    list.sort((a, b) => (b['count'] as int).compareTo(a['count'] as int));
    return list;
  }

  // Date suggestions with count matching PossibleImprovements.tsx lines 73-82
  List<Map<String, dynamic>> get _dateSuggestions {
    final Map<String, int> stats = {};
    final Map<String, DateTime?> dtMap = {};
    for (final item in _improvements) {
      if (item.createdAt.isNotEmpty) {
        String dateStr;
        DateTime? parsed;
        try {
          parsed = DateTime.parse(item.createdAt);
          dateStr = AppTranslations.formatDate(parsed, 'en', pattern: 'MMM d, yyyy');
        } catch (_) {
          dateStr = item.createdAt;
        }
        stats[dateStr] = (stats[dateStr] ?? 0) + 1;
        dtMap[dateStr] = parsed;
      }
    }
    final list = stats.entries
        .map((e) => {'date': e.key, 'dt': dtMap[e.key], 'count': e.value})
        .toList();
    list.sort((a, b) => b['date'].toString().compareTo(a['date'].toString()));
    return list;
  }

  // Filtered improvements matching lines 84-99
  List<ImprovementModel> get _filteredImprovements {
    final search = _searchCtrl.text.trim().toLowerCase();
    final areaSearch = _areaSearchCtrl.text.trim().toLowerCase();
    final normArea = AppTranslations.normalizeAsciiDigits(areaSearch);
    final dateSearch = _dateSearchCtrl.text.trim().toLowerCase();
    final normDate = AppTranslations.normalizeAsciiDigits(dateSearch);

    return _improvements.where((item) {
      final matchesSearch = search.isEmpty ||
          item.title.toLowerCase().contains(search) ||
          item.description.toLowerCase().contains(search) ||
          item.location.toLowerCase().contains(search);

      final areaLower = item.area.toLowerCase();
      final matchesArea = areaSearch.isEmpty ||
          areaLower.contains(areaSearch) ||
          AppTranslations.normalizeAsciiDigits(areaLower).contains(normArea);

      String formattedDateEn = item.createdAt;
      String formattedDateMr = item.createdAt;
      String formattedDateHi = item.createdAt;
      try {
        final dt = DateTime.parse(item.createdAt);
        formattedDateEn = AppTranslations.formatDate(dt, 'en', pattern: 'MMM d, yyyy');
        formattedDateMr = AppTranslations.normalizeAsciiDigits(
          AppTranslations.formatDate(dt, 'mr', pattern: 'MMM d, yyyy'),
        );
        formattedDateHi = AppTranslations.normalizeAsciiDigits(
          AppTranslations.formatDate(dt, 'hi', pattern: 'MMM d, yyyy'),
        );
      } catch (_) {}

      final matchesDate = dateSearch.isEmpty ||
          formattedDateEn.toLowerCase().contains(normDate) ||
          formattedDateMr.toLowerCase().contains(normDate) ||
          formattedDateHi.toLowerCase().contains(normDate) ||
          item.createdAt.toLowerCase().contains(dateSearch);

      final matchesStatus = _statusFilter == 'All' ||
          item.status.toLowerCase() == _statusFilter.toLowerCase();

      return matchesSearch && matchesArea && matchesDate && matchesStatus;
    }).toList();
  }

  Future<void> _handleVote(ImprovementModel imp) async {
    final lang = ref.read(appLanguageProvider);
    final repo = ref.read(improvementsRepoProvider);
    final newVotes = await repo.voteImprovement(imp.id);
    if (mounted) {
      setState(() {
        final idx = _improvements.indexWhere((i) => i.id == imp.id);
        if (idx != -1) {
          _improvements[idx] = _improvements[idx].copyWith(votes: newVotes);
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppTranslations.pick(
              lang,
              en: 'Vote registered successfully!',
              mr: 'तुमचे मत यशस्वीरित्या नोंदवले गेले!',
              hi: 'आपका मत सफलतापूर्वक दर्ज किया गया!',
            ),
          ),
          backgroundColor: const Color(0xFF0284C7),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Widget _buildStatusBadge(String status, String lang) {
    Color bg;
    Color text;
    Color border;
    String label;

    switch (status) {
      case 'Complete':
        bg = const Color(0xFFF0F9FF);
        text = const Color(0xFF0369A1);
        border = const Color(0xFFBAE6FD);
        label = AppTranslations.pick(lang, en: 'Complete', mr: 'पूर्ण', hi: 'पूर्ण');
        break;
      case 'In Progress':
        bg = const Color(0xFFEFF6FF);
        text = const Color(0xFF1D4ED8);
        border = const Color(0xFFBFDBFE);
        label = AppTranslations.pick(lang, en: 'In Progress', mr: 'सुरू', hi: 'प्रगति पर');
        break;
      case 'Planned':
        bg = const Color(0xFFF0F9FF);
        text = const Color(0xFF0369A1);
        border = const Color(0xFFBAE6FD);
        label = AppTranslations.pick(lang, en: 'Planned', mr: 'नियोजित', hi: 'नियोजित');
        break;
      default:
        bg = const Color(0xFFF8FAFC);
        text = const Color(0xFF0369A1);
        border = const Color(0xFFF1F5F9);
        label = AppTranslations.pick(lang, en: 'Pending', mr: 'प्रलंबित', hi: 'लंबित');
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: text,
        ),
      ),
    );
  }

  // Add Improvement Modal matching PossibleImprovements.tsx lines 524-642
  void _openAddModal() {
    final lang = ref.read(appLanguageProvider);
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final locCtrl = TextEditingController();
    final areaCtrl = TextEditingController();
    final benCtrl = TextEditingController();
    DateTime? completionDate;
    String status = 'Pending';
    bool isGeneratingAI = false;
    bool isSaving = false;

    final draft = FormDraftBinding(
      draftKey: 'improvement_form',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'title': titleCtrl,
        'desc': descCtrl,
        'loc': locCtrl,
        'area': areaCtrl,
        'ben': benCtrl,
      },
      extraValues: () => {
        'completionDate': completionDate?.toIso8601String(),
        'status': status,
      },
      restoreExtra: (extra) {
        final d = extra['completionDate']?.toString();
        if (d != null && d.isNotEmpty) completionDate = DateTime.tryParse(d);
        if (extra['status'] is String && extra['status'].toString().isNotEmpty) {
          status = extra['status'].toString();
        }
      },
      hasExtraChanges: () => completionDate != null || status != 'Pending',
      resetExtra: () {
        completionDate = null;
        status = 'Pending';
      },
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
                children: [
                  // 1. FIXED HEADER
                  AppModalHeader(
                    icon: Icons.lightbulb_rounded,
                    title: AppTranslations.t('improvements.modal_title', lang: lang),
                    subtitle: AppTranslations.pick(
                      lang,
                      en: 'Submit infrastructure or civic improvement proposals',
                      mr: 'प्रभागातील नवीन कामे व सुधारणांचे प्रस्ताव नोंदवा',
                      hi: 'वार्ड में नए कार्य व सुधार प्रस्ताव दर्ज करें',
                    ),
                    onClose: () => Navigator.pop(sheetCtx),
                  ),

                  // 2. SCROLLABLE FORM BODY & SUBMIT BUTTON
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        18,
                        14,
                        18,
                        MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
                      ),
                      children: [
                        DraftStatusBanner(
                          visible: draft.hasDraft,
                          lang: lang,
                          onClear: () => draft.clearDraft(),
                        ),
                        // 1. Title *
                        AppFieldLabel(
                          label: AppTranslations.t('improvements.form_title', lang: lang),
                          isRequired: true,
                        ),
                        TextField(
                          controller: titleCtrl,
                          onChanged: (_) => setModalState(() {}),
                          decoration: inputDec(
                            hint: AppTranslations.t('improvements.form_title_placeholder', lang: lang),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // 2. Description * + AI Auto-Draft
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: AppFieldLabel(
                                label: AppTranslations.t('improvements.form_desc', lang: lang),
                                isRequired: true,
                              ),
                            ),
                            const SizedBox(width: 8),
                            TextButton.icon(
                              onPressed: isGeneratingAI || titleCtrl.text.trim().isEmpty
                                  ? null
                                  : () async {
                                      setModalState(() => isGeneratingAI = true);
                                      await Future.delayed(const Duration(milliseconds: 500));
                                      final topic = titleCtrl.text.trim();
                                      descCtrl.text = AppTranslations.pick(
                                        lang,
                                        en: 'Under $topic, community infrastructure will improve significantly for citizens.',
                                        mr: '$topic अंतर्गत नागरिकांसाठी सामुदायिक पायाभूत सुविधांमध्ये लक्षणीय सुधारणा होईल.',
                                        hi: '$topic के अंतर्गत नागरिकों के लिए सामुदायिक बुनियादी ढांचे में उल्लेखनीय सुधार होगा।',
                                      );
                                      if (stCtx.mounted) setModalState(() => isGeneratingAI = false);
                                    },
                              icon: isGeneratingAI
                                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                  : const Icon(Icons.auto_awesome, size: 14, color: Color(0xFF0284C7)),
                              label: Text(
                                isGeneratingAI
                                    ? AppTranslations.pick(lang, en: 'Generating...', mr: 'तयार करत आहे...', hi: 'तैयार हो रहा है...')
                                    : AppTranslations.pick(lang, en: 'Auto-Generate', mr: 'AI ने तयार करा', hi: 'AI से तैयार करें'),
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF0284C7)),
                              ),
                            ),
                          ],
                        ),
                        TextField(
                          controller: descCtrl,
                          maxLines: 3,
                          decoration: inputDec(
                            hint: AppTranslations.t('improvements.form_desc_placeholder', lang: lang),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          AppTranslations.t('improvements.auto_draft_hint', lang: lang),
                          style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                        ),
                        const SizedBox(height: 14),

                        // 3. Location * & Area / Locality side-by-side
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppFieldLabel(
                                    label: AppTranslations.t('improvements.form_location', lang: lang),
                                    isRequired: true,
                                  ),
                                  TextField(
                                    controller: locCtrl,
                                    decoration: inputDec(
                                      hint: AppTranslations.t('improvements.form_location_placeholder', lang: lang),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppFieldLabel(
                                    label: AppTranslations.t('improvements.area_locality', lang: lang),
                                  ),
                                  TextField(
                                    controller: areaCtrl,
                                    decoration: inputDec(
                                      hint: AppTranslations.pick(
                                        lang,
                                        en: 'e.g. Sector 5, Shivaji Nagar...',
                                        mr: 'उदा. सेक्टर ५, शिवाजी नगर...',
                                        hi: 'उदा. सेक्टर ५, शिवाजी नगर...',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // 4. Completion Date & People Benefited side-by-side
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppFieldLabel(
                                    label: AppTranslations.t('improvements.completion_date_label', lang: lang),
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
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppFieldLabel(
                                    label: AppTranslations.t('improvements.people_benefited', lang: lang),
                                  ),
                                  TextField(
                                    controller: benCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: inputDec(
                                      hint: AppTranslations.t('improvements.people_benefited_placeholder', lang: lang),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // 5. Status (Full Width Dropdown - matching PossibleImprovements.tsx lines 613-623)
                        AppDropdownFormField<String>(
                          label: AppTranslations.t('improvements.status', lang: lang),
                          value: status,
                          items: [
                            DropdownMenuItem(value: 'Pending', child: Text(AppTranslations.t('improvements.status_pending', lang: lang))),
                            DropdownMenuItem(value: 'Planned', child: Text(AppTranslations.t('improvements.status_planned', lang: lang))),
                            DropdownMenuItem(value: 'In Progress', child: Text(AppTranslations.t('improvements.status_in_progress', lang: lang))),
                            DropdownMenuItem(value: 'Complete', child: Text(AppTranslations.t('improvements.status_complete', lang: lang))),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              setModalState(() => status = val);
                              draft.notifyChanged();
                            }
                          },
                        ),
                        const SizedBox(height: 22),

                        // Scrollable Submit Button
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0284C7),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: isSaving
                                ? null
                                : () async {
                                    final title = titleCtrl.text.trim();
                                    final desc = descCtrl.text.trim();
                                    final loc = locCtrl.text.trim();
                                    final ok = await validateAndShowRequiredPopup(
                                      sheetCtx,
                                      lang: lang,
                                      fields: [
                                        RequiredFieldCheck(
                                          AppTranslations.t('improvements.form_title', lang: lang),
                                          title.isEmpty,
                                        ),
                                        RequiredFieldCheck(
                                          AppTranslations.t('improvements.form_desc', lang: lang),
                                          desc.isEmpty,
                                        ),
                                        RequiredFieldCheck(
                                          AppTranslations.t('improvements.form_location', lang: lang),
                                          loc.isEmpty,
                                        ),
                                      ],
                                    );
                                    if (!ok) return;

                                    setModalState(() => isSaving = true);
                                    try {
                                      final dateStr = completionDate != null
                                          ? '${completionDate!.year}-${completionDate!.month.toString().padLeft(2, '0')}-${completionDate!.day.toString().padLeft(2, '0')}'
                                          : null;
                                      final newImp = ImprovementModel(
                                        id: 'imp-${DateTime.now().millisecondsSinceEpoch}',
                                        title: title,
                                        description: desc,
                                        location: loc,
                                        area: areaCtrl.text.trim(),
                                        status: status,
                                        votes: 0,
                                        completionDate: dateStr,
                                        peopleBenefited: int.tryParse(AppTranslations.normalizeAsciiDigits(benCtrl.text.trim())),
                                        createdAt: DateTime.now().toIso8601String(),
                                      );

                                      final repo = ref.read(improvementsRepoProvider);
                                      await repo.addImprovement(newImp);
                                      await draft.markSubmitted();
                                      if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                                      await _fetchData(showLoading: false);
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(AppTranslations.t('improvements.success_add', lang: lang)),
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
                            child: isSaving
                                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                : Text(
                                    AppTranslations.t('improvements.submit', lang: lang),
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 12),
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
    final filtered = _filteredImprovements;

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
                  en: 'Possible Improvements',
                  mr: 'संभाव्य सुधारणा',
                  hi: 'संभावित सुधार',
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
                  en: 'Citizen proposals, ideas & future project plans',
                  mr: 'नागरिकांच्या सूचना व पायाभूत सुविधांचे प्रस्ताव',
                  hi: 'नागरिकों के सुझाव व बुनियादी ढांचे के प्रस्ताव',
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
                            onChanged: (_) =>
                                setState(() => _displayedLimit = 20),
                            style: const TextStyle(fontSize: 13),
                            decoration: InputDecoration(
                              hintText: AppTranslations.pick(
                                lang,
                                en: 'Search improvements, description or location...',
                                mr: 'सुधारणा, वर्णन किंवा ठिकाण शोधा...',
                                hi: 'सुधार, विवरण या स्थान खोजें...',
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
                              AppTranslations.pick(
                                lang,
                                en: 'Pending',
                                mr: 'प्रलंबित',
                                hi: 'लंबित',
                              ),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'Planned',
                            child: Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Planned',
                                mr: 'नियोजित',
                                hi: 'नियोजित',
                              ),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'In Progress',
                            child: Text(
                              AppTranslations.pick(
                                lang,
                                en: 'In Progress',
                                mr: 'सुरू',
                                hi: 'प्रगति पर',
                              ),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'Complete',
                            child: Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Complete',
                                mr: 'पूर्ण',
                                hi: 'पूर्ण',
                              ),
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
                          ImprovementReportGenerator
                              .generateAndPrintImprovementReport(
                            improvements: filtered,
                            areaFilter: _areaSearchCtrl.text.isNotEmpty
                                ? _areaSearchCtrl.text
                                : 'All Areas',
                            statusFilter: _statusFilter,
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
                          value: _areaSearchCtrl.text.isEmpty
                              ? null
                              : _areaSearchCtrl.text,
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
                          value: _dateSearchCtrl.text.isEmpty
                              ? null
                              : _dateSearchCtrl.text,
                          lang: lang,
                          onTap: () => _openDatePicker(lang),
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
                              prefix:
                                  '${AppTranslations.pick(lang, en: "Area", mr: "परिसर", hi: "क्षेत्र")}: ',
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
                              prefix:
                                  '${AppTranslations.pick(lang, en: "Date", mr: "तारीख", hi: "तिथि")}: ',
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
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 3,
                              ),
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
                                _buildReportTableView(lang, _visibleImprovements)
                              else
                                _buildCardsGridView(lang, _visibleImprovements),
                              AppLoadMoreFooter(
                                currentCount: _visibleImprovements.length,
                                totalCount: filtered.length,
                                pageSize: 20,
                                onLoadMore: () =>
                                    setState(() => _displayedLimit += 20),
                                label: AppTranslations.pick(
                                  lang,
                                  en: 'improvements',
                                  mr: 'सुधारणा',
                                  hi: 'सुधार',
                                ),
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
              en: 'Propose Improvement',
              mr: 'नवीन प्रस्ताव',
              hi: 'सुधार प्रस्तावित करें',
            ),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }

  String _statusLabel(String status, String lang) {
    switch (status) {
      case 'Pending':
        return AppTranslations.pick(lang, en: 'Pending', mr: 'प्रलंबित', hi: 'लंबित');
      case 'Planned':
        return AppTranslations.pick(lang, en: 'Planned', mr: 'नियोजित', hi: 'नियोजित');
      case 'In Progress':
        return AppTranslations.pick(lang, en: 'In Progress', mr: 'सुरू', hi: 'प्रगति पर');
      case 'Complete':
        return AppTranslations.pick(lang, en: 'Complete', mr: 'पूर्ण', hi: 'पूर्ण');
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

  void _openDatePicker(String lang) {
    final dates = _dateSuggestions.map((item) {
      final dt = item['dt'] as DateTime?;
      final displayDate = dt != null
          ? AppTranslations.formatDate(dt, lang, pattern: 'MMM d, yyyy')
          : AppTranslations.formatDigits(item['date'] as String, lang);
      return MapEntry(displayDate, item['count'] as int);
    }).toList();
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
                Icons.lightbulb_outline_rounded,
                size: 48,
                color: Color(0xFF94A3B8),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              AppTranslations.pick(
                lang,
                en: 'No Improvements Found',
                mr: 'कोणतेही सुधारणा प्रस्ताव आढळले नाहीत',
                hi: 'कोई सुधार प्रस्ताव नहीं मिला',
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
                en: 'Try adjusting your search or filter criteria, or propose a new improvement.',
                mr: 'कृपया शोध किंवा फिल्टर बदला, किंवा नवीन सुधारणा प्रस्ताव नोंदवा.',
                hi: 'कृपया खोज या फ़िल्टर बदलें, या नया सुधार प्रस्तावित करें।',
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

  // Cards Grid View matching PossibleImprovements.tsx lines 445-521
  Widget _buildCardsGridView(String lang, List<ImprovementModel> items) {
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
            const Icon(Icons.lightbulb_outline_rounded, size: 48, color: Color(0xFF94A3B8)),
            const SizedBox(height: 12),
            Text(
              AppTranslations.pick(
                lang,
                en: 'No proposals found for this filter',
                mr: 'कोणताही प्रस्ताव आढळला नाही',
                hi: 'इस फ़िल्टर के लिए कोई प्रस्ताव नहीं मिला',
              ),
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
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (ctx, idx) {
          final item = items[idx];
          final parsedDate = item.createdAt.isNotEmpty ? DateTime.tryParse(item.createdAt) : null;
          final dateDisplay = parsedDate != null
              ? AppTranslations.formatDate(parsedDate, lang, pattern: 'dd MMM yyyy')
              : AppTranslations.formatDigits(item.createdAt.split('T').first, lang);

          return InkWell(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ImprovementDetailScreen(improvement: item),
                ),
              ).then((res) { if (res == true) _fetchData(showLoading: false); });
            },
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.all(16),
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
              child: Stack(
                children: [
                  // Subtle Lightbulb Background Watermark matching line 464
                  Positioned(
                    top: -10,
                    right: -10,
                    child: Opacity(
                      opacity: 0.06,
                      child: const Icon(
                        Icons.lightbulb,
                        size: 90,
                        color: Color(0xFF0284C7),
                      ),
                    ),
                  ),

                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Top Row: Status badge & Date matching lines 468-482
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildStatusBadge(item.status, lang),
                          Row(
                            children: [
                              const Icon(Icons.calendar_today_outlined, size: 12, color: Color(0xFF64748B)),
                              const SizedBox(width: 4),
                              Text(
                                dateDisplay,
                                style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Title matching line 485
                      AppTranslatedText(
                        item.title,
                        targetLanguage: lang,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 4),

                      // Description matching line 486
                      AppTranslatedText(
                        item.description,
                        targetLanguage: lang,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
                      ),
                      const SizedBox(height: 10),

                      // Location & Beneficiaries matching lines 489-502
                      if (item.location.isNotEmpty) ...[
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
                      if (item.peopleBenefited != null) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(Icons.people_outline, size: 13, color: Color(0xFF0284C7)),
                            const SizedBox(width: 4),
                            Text(
                              '${AppTranslations.formatDigits('${item.peopleBenefited}', lang)} ${AppTranslations.pick(lang, en: "People Benefited", mr: "नागरिकांना लाभ", hi: "लाभार्थी नागरिक")}',
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                            ),
                          ],
                        ),
                      ],

                      const SizedBox(height: 12),
                      const Divider(height: 1, thickness: 1, color: Color(0xFFF1F5F9)),
                      const SizedBox(height: 10),

                      // Bottom Vote Row matching lines 504-516
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Text(
                                AppTranslations.formatDigits('${item.votes}', lang),
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0284C7),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'VOTES',
                                  mr: 'नागरिक मते',
                                  hi: 'नागरिक मत',
                                ),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF64748B),
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),

                          // Vote button
                          InkWell(
                            onTap: () => _handleVote(item),
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFCBD5E1)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.thumb_up_alt_outlined, size: 14, color: Color(0xFF0284C7)),
                                  const SizedBox(width: 5),
                                  Text(
                                    AppTranslations.pick(
                                      lang,
                                      en: 'Vote',
                                      mr: 'मत द्या',
                                      hi: 'मत दें',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0284C7),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // Report Table View matching PossibleImprovements.tsx lines 385-443
  Widget _buildReportTableView(String lang, List<ImprovementModel> items) {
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
                  '${AppTranslations.pick(lang, en: "Report View", mr: "अहवाल तक्ता", hi: "रिपोर्ट तालिका")} (${AppTranslations.formatDigits('${items.length}', lang)})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A)),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFE2E8F0)),

          // Horizontally Scrollable Data Table matching exactly lines 390-396
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
              columnSpacing: 20,
              columns: [
                DataColumn(label: Text(AppTranslations.pick(lang, en: 'Sr No', mr: 'क्र.', hi: 'क्र.'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                DataColumn(label: Text(AppTranslations.pick(lang, en: 'Improvement Title', mr: 'प्रस्ताव शीर्षक', hi: 'प्रस्ताव शीर्षक'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                DataColumn(label: Text(AppTranslations.pick(lang, en: 'Location / Area', mr: 'ठिकाण व परिसर', hi: 'स्थान व क्षेत्र'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                DataColumn(label: Text(AppTranslations.pick(lang, en: 'Status', mr: 'स्थिती', hi: 'स्थिति'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                DataColumn(label: Text(AppTranslations.pick(lang, en: 'Votes', mr: 'मते', hi: 'मत'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                DataColumn(label: Text(AppTranslations.pick(lang, en: 'Date', mr: 'तारीख', hi: 'तारीख'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
              ],
              rows: items.asMap().entries.map((entry) {
                final idx = entry.key;
                final item = entry.value;
                final parsedDate = item.createdAt.isNotEmpty ? DateTime.tryParse(item.createdAt) : null;
                final dateDisplay = parsedDate != null
                    ? AppTranslations.formatDate(parsedDate, lang, pattern: 'dd MMM yyyy')
                    : AppTranslations.formatDigits(item.createdAt.split('T').first, lang);
                return DataRow(
                  onSelectChanged: (_) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ImprovementDetailScreen(improvement: item),
                      ),
                    ).then((res) { if (res == true) _fetchData(showLoading: false); });
                  },
                  cells: [
                    DataCell(Text(AppTranslations.formatDigits('${idx + 1}', lang), style: const TextStyle(fontSize: 12))),
                    DataCell(
                      SizedBox(
                        width: 170,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppTranslatedText(
                              item.title,
                              targetLanguage: lang,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                            AppTranslatedText(
                              item.description,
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
                      Text(
                        AppTranslations.formatDigits('${item.votes}', lang),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                      ),
                    ),
                    DataCell(
                      Text(
                        dateDisplay,
                        style: const TextStyle(fontSize: 12),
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
