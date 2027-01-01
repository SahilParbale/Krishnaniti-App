import 'package:flutter/material.dart';
import 'package:nagarsevak_mobile/core/services/form_draft_service.dart';
import 'package:nagarsevak_mobile/presentation/providers/tenant_provider.dart';
import 'package:nagarsevak_mobile/presentation/widgets/draft_status_banner.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../data/models/diary_task_model.dart';
import '../../../data/models/staff_model.dart';
import '../../../data/repositories/complaints_repository.dart';
import '../../../data/repositories/diary_tasks_repository.dart';
import '../../../core/localization/app_translations.dart';
import '../../../core/services/realtime_sync_service.dart';
import '../../../core/services/translation_service.dart';
import '../../providers/language_provider.dart';
import '../../navigation/app_drawer.dart';
import '../../widgets/app_modal_sheet.dart';
import '../../widgets/app_required_fields_dialog.dart';
import '../../widgets/app_dropdown.dart';
import '../../widgets/app_pdf_button.dart';
import '../../widgets/app_date_picker.dart';
import '../../widgets/app_load_more_footer.dart';
import '../../widgets/app_shimmer_card.dart';
import 'diary_detail_screen.dart';
import 'diary_report_generator.dart';

class DiaryScreen extends ConsumerStatefulWidget {
  const DiaryScreen({super.key});

  @override
  ConsumerState<DiaryScreen> createState() => _DiaryScreenState();
}

class _DiaryScreenState extends ConsumerState<DiaryScreen>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['tasks', 'staff'];

  @override
  void onRealtimeSync() => _fetchTasks(showLoading: false);
  // Primary Tabs matching Complaints & Requests pattern:
  // 'timeline' (Today's Schedule), 'all' (All Tasks), 'completed' (Completed)
  String _activeTab = 'timeline';

  DateTime _selectedTimelineDate = DateTime.now();
  String _selectedPriority = 'All';
  String _areaQuery = '';
  String _dateQuery = '';

  final TextEditingController _searchCtrl = TextEditingController();
  bool _isLoading = true;

  int _displayedLimit = 20;

  List<DiaryTaskModel> _allTasks = [];
  List<StaffModel>? _staffListData = [];
  List<StaffModel> get _staffList => _staffListData ?? const [];

  @override
  void initState() {
    super.initState();
    _fetchTasks();
    _loadStaff();
  }

  Future<void> _loadStaff() async {
    try {
      final list = await ref.read(complaintsRepoProvider).getStaffList();
      if (mounted) {
        setState(() => _staffListData = list);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchTasks({bool showLoading = true}) async {
    if (showLoading) setState(() => _isLoading = true);
    try {
      final repo = ref.read(diaryTasksRepoProvider);
      final list = await repo.getTasks();
      if (mounted) {
        setState(() {
          _allTasks = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<String> get _uniqueAreas {
    final set = <String>{};
    for (final t in _allTasks) {
      if (t.address != null && t.address!.trim().isNotEmpty) {
        set.add(t.address!.trim());
      }
      if (t.officeName != null && t.officeName!.trim().isNotEmpty) {
        set.add(t.officeName!.trim());
      }
    }
    final list = set.toList();
    list.sort();
    return list;
  }

  List<String> get _uniqueDates {
    final seen = <String, DateTime>{};
    for (final t in _allTasks) {
      if (t.dueDate != null) {
        final d = t.dueDate!;
        final key = DateFormat('MMM d, yyyy').format(d);
        seen.putIfAbsent(key, () => DateTime(d.year, d.month, d.day));
      }
    }
    final list = seen.keys.toList();
    list.sort((a, b) {
      final da = seen[a] ?? DateTime(1970);
      final db = seen[b] ?? DateTime(1970);
      return db.compareTo(da);
    });
    return list;
  }

  bool get _hasActiveFilters =>
      _searchCtrl.text.trim().isNotEmpty ||
      _areaQuery.trim().isNotEmpty ||
      (_activeTab != 'timeline' && _dateQuery.trim().isNotEmpty) ||
      _selectedPriority != 'All';

  void _clearAllFilters() {
    _searchCtrl.clear();
    setState(() {
      _areaQuery = '';
      _dateQuery = '';
      _selectedPriority = 'All';
      _displayedLimit = 20;
    });
  }

  String _formatDateSearchDisplay(String rawDate, String lang) {
    final parsed = DateFormat('MMM d, yyyy').tryParse(rawDate);
    if (parsed != null) {
      return AppTranslations.formatDate(parsed, lang, pattern: 'MMM d, yyyy');
    }
    return AppTranslations.formatDigits(rawDate, lang);
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  List<DiaryTaskModel> get _filteredTasks {
    final lang = ref.read(appLanguageProvider);
    final rawQuery = _searchCtrl.text.trim();
    final query = AppTranslations.normalizeAsciiDigits(rawQuery).toLowerCase();

    return _allTasks.where((task) {
      // Primary Tab Filtering
      if (_activeTab == 'timeline') {
        if (task.dueDate == null) return false;
        if (!_isSameDay(task.dueDate!, _selectedTimelineDate)) return false;
      } else if (_activeTab == 'completed') {
        if (!task.isCompleted) return false;
      }

      // Search Query
      if (query.isNotEmpty) {
        final titleLocalized = DynamicTranslationService.getCachedTranslation(task.title, lang);
        final titleMatch = AppTranslations.normalizeAsciiDigits(task.title).toLowerCase().contains(query) ||
            (titleLocalized != null &&
                AppTranslations.normalizeAsciiDigits(titleLocalized).toLowerCase().contains(query));
        final descMatch = task.description != null &&
            AppTranslations.normalizeAsciiDigits(task.description!).toLowerCase().contains(query);
        final addrMatch = task.address != null &&
            AppTranslations.normalizeAsciiDigits(task.address!).toLowerCase().contains(query);
        final officeMatch = task.officeName != null &&
            AppTranslations.normalizeAsciiDigits(task.officeName!).toLowerCase().contains(query);
        final personMatch = task.meetPersonName != null &&
            AppTranslations.normalizeAsciiDigits(task.meetPersonName!).toLowerCase().contains(query);
        final staffMatch = task.assignedStaffName != null &&
            AppTranslations.normalizeAsciiDigits(task.assignedStaffName!).toLowerCase().contains(query);
        if (!titleMatch && !descMatch && !addrMatch && !officeMatch && !personMatch && !staffMatch) {
          return false;
        }
      }

      // Priority Filter
      if (_selectedPriority != 'All' && task.priority.toLowerCase() != _selectedPriority.toLowerCase()) {
        return false;
      }

      // Area / Office Filter (matching Web Tasks.tsx areaSearch)
      if (_areaQuery.trim().isNotEmpty) {
        final aq = AppTranslations.normalizeAsciiDigits(_areaQuery.trim()).toLowerCase();
        final addrRaw = task.address != null
            ? AppTranslations.normalizeAsciiDigits(task.address!).toLowerCase()
            : '';
        final addrLoc = task.address != null
            ? AppTranslations.normalizeAsciiDigits(AppTranslations.getAreaName(task.address!, lang)).toLowerCase()
            : '';
        final officeRaw = task.officeName != null
            ? AppTranslations.normalizeAsciiDigits(task.officeName!).toLowerCase()
            : '';
        if (!addrRaw.contains(aq) && !addrLoc.contains(aq) && !officeRaw.contains(aq)) {
          return false;
        }
      }

      // Date Filter (for All Tasks / Completed matching Web Tasks.tsx dateSearch)
      if (_activeTab != 'timeline' && _dateQuery.trim().isNotEmpty) {
        final d = task.dueDate;
        if (d == null) return false;
        final dq = AppTranslations.normalizeAsciiDigits(_dateQuery.trim()).toLowerCase();
        final candidates = [
          DateFormat('MMM d, yyyy').format(d),
          DateFormat('dd MMM yyyy').format(d),
          DateFormat('dd/MM/yyyy').format(d),
          DateFormat('yyyy-MM-dd').format(d),
          AppTranslations.formatDate(d, lang, pattern: 'MMM d, yyyy'),
          AppTranslations.formatDate(d, lang, pattern: 'dd MMM yyyy'),
          AppTranslations.formatDate(d, lang, pattern: 'dd/MM/yyyy'),
        ];
        final matchesDate = candidates.any(
          (c) => AppTranslations.normalizeAsciiDigits(c).toLowerCase().contains(dq),
        );
        if (!matchesDate) return false;
      }

      return true;
    }).toList()
      ..sort((a, b) {
        // Timeline sorted by time
        if (_activeTab == 'timeline') {
          final tA = a.dueTime ?? '23:59';
          final tB = b.dueTime ?? '23:59';
          return tA.compareTo(tB);
        }
        // Others sorted by date descending
        final dA = a.dueDate ?? DateTime(2000);
        final dB = b.dueDate ?? DateTime(2000);
        return dB.compareTo(dA);
      });
  }

  List<DiaryTaskModel> get _visibleTasks =>
      _filteredTasks.take(_displayedLimit).toList();

  void _changeTimelineDate(int days) {
    setState(() {
      _selectedTimelineDate = _selectedTimelineDate.add(Duration(days: days));
      _displayedLimit = 20;
    });
  }

  void _jumpToToday() {
    setState(() {
      _selectedTimelineDate = DateTime.now();
      _displayedLimit = 20;
    });
  }

  Future<void> _toggleTaskStatus(DiaryTaskModel task) async {
    final repo = ref.read(diaryTasksRepoProvider);
    final isDone = task.isCompleted;
    final updated = task.copyWith(status: isDone ? 'Pending' : 'Completed');

    setState(() {
      final index = _allTasks.indexWhere((t) => t.id == task.id);
      if (index != -1) {
        _allTasks[index] = updated;
      }
    });

    try {
      await repo.toggleStatus(task.id, isDone);
    } catch (_) {}
  }

  String _formatTaskTime(DiaryTaskModel task, String lang) {
    if (task.dueTime == null || task.dueTime!.isEmpty) return '';
    try {
      final parts = task.dueTime!.split(':');
      if (parts.length >= 2) {
        final hour = int.parse(parts[0]);
        final min = int.parse(parts[1]);
        return AppTranslations.formatTime(DateTime(2026, 1, 1, hour, min), lang);
      }
    } catch (_) {}
    return AppTranslations.formatDigits(task.formattedTime, lang);
  }

  void _openAddTaskModal() {
    if (_staffListData == null) {
      _loadStaff();
    }
    final lang = ref.read(appLanguageProvider);
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final addrCtrl = TextEditingController();
    final officeCtrl = TextEditingController();
    final personCtrl = TextEditingController();

    DateTime? selectedDate = _activeTab == 'timeline' ? _selectedTimelineDate : null;
    TimeOfDay? selectedTime;
    String selectedPriority = 'Medium';
    String? selectedStaffId;

    final initialDateIso = selectedDate?.toIso8601String();
    const initialPriority = 'Medium';
    final draft = FormDraftBinding(
      draftKey: 'diary_task_form',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'title': titleCtrl,
        'desc': descCtrl,
        'addr': addrCtrl,
        'office': officeCtrl,
        'person': personCtrl,
      },
      extraValues: () => {
        'selectedDate': selectedDate?.toIso8601String(),
        'hour': selectedTime?.hour,
        'minute': selectedTime?.minute,
        'priority': selectedPriority,
        'staffId': selectedStaffId,
      },
      restoreExtra: (extra) {
        final d = extra['selectedDate']?.toString();
        if (d != null && d.isNotEmpty) {
          selectedDate = DateTime.tryParse(d);
        }
        final h = extra['hour'];
        final m = extra['minute'];
        if (h is num && m is num) {
          selectedTime = TimeOfDay(hour: h.toInt().clamp(0, 23), minute: m.toInt().clamp(0, 59));
        }
        if (extra['priority'] is String && extra['priority'].toString().isNotEmpty) {
          selectedPriority = extra['priority'].toString();
        }
        final sid = extra['staffId']?.toString();
        if (sid != null && sid.isNotEmpty) {
          selectedStaffId = sid;
        }
      },
      hasExtraChanges: () =>
          selectedDate?.toIso8601String() != initialDateIso ||
          selectedTime != null ||
          selectedPriority != initialPriority ||
          selectedStaffId != null,
      resetExtra: () {
        selectedDate = initialDateIso != null ? DateTime.tryParse(initialDateIso) : null;
        selectedTime = null;
        selectedPriority = initialPriority;
        selectedStaffId = null;
      },
    );
    draft.attachAndRestore();
    var modalAlive = true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          draft.onChanged = () {
            if (modalAlive && ctx.mounted) setModalState(() {});
          };
          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.90,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              boxShadow: [
                BoxShadow(color: Colors.black26, blurRadius: 20, offset: Offset(0, -4)),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 1. FIXED HEADER
                AppModalHeader(
                  icon: Icons.event_note_rounded,
                  title: AppTranslations.pick(
                    lang,
                    en: 'New Diary Task / Visit',
                    mr: 'नवीन डायरी कार्य / बैठक नोंद',
                    hi: 'नया डायरी कार्य / भेंट',
                  ),
                  subtitle: AppTranslations.pick(
                    lang,
                    en: 'Schedule daily agenda, officer visits and field work',
                    mr: 'दैनिक नियोजन, बैठका व क्षेत्रीय भेटींची नोंद',
                    hi: 'दैनिक कार्यसूची, बैठकें और क्षेत्रीय दौरे',
                  ),
                  onClose: () => Navigator.pop(ctx),
                ),

                // 2. SCROLLABLE FORM BODY
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      18,
                      14,
                      18,
                      MediaQuery.of(ctx).viewInsets.bottom + 8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DraftStatusBanner(
                          visible: draft.hasDraft,
                          lang: lang,
                          onClear: () => draft.clearDraft(),
                        ),
                        // Task Title
                        AppFieldLabel(
                          label: AppTranslations.pick(
                            lang,
                            en: 'Task / Meeting Title',
                            mr: 'कामाचे नाव / विषय',
                            hi: 'कार्य / बैठक का शीर्षक',
                          ),
                          isRequired: true,
                        ),
                        TextField(
                          controller: titleCtrl,
                          decoration: InputDecoration(
                            hintText: AppTranslations.pick(
                              lang,
                              en: 'e.g. Meeting with Executive Engineer regarding Water pipeline',
                              mr: 'उदा. पाणीपुरवठ्याबाबत कार्यकारी अभियंत्यांसोबत बैठक',
                              hi: 'उदा. जल आपूर्ति के संबंध में कार्यकारी अभियंता के साथ बैठक',
                            ),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),

                        const SizedBox(height: 16),

                        // Date & Time Row
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppFieldLabel(
                                    label: AppTranslations.t('tasks.due_date', lang: lang),
                                  ),
                                  InkWell(
                                    onTap: () async {
                                      final picked = await showThemedDatePicker(
                                        context: context,
                                        initialDate: selectedDate ?? DateTime.now(),
                                        firstDate: DateTime(2020),
                                        lastDate: DateTime(2030),
                                      );
                                      if (picked != null) {
                                        setModalState(() => selectedDate = picked);
                                        draft.notifyChanged();
                                      }
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                      decoration: BoxDecoration(
                                        border: Border.all(color: const Color(0xFFCBD5E1)),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(Icons.calendar_today_outlined, size: 16, color: Color(0xFF0284C7)),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              selectedDate == null
                                                  ? AppTranslations.pick(
                                                      lang,
                                                      en: 'Select Date',
                                                      mr: 'तारीख निवडा',
                                                      hi: 'तिथि चुनें',
                                                    )
                                                  : AppTranslations.formatDate(selectedDate!, lang, pattern: 'dd MMM yyyy'),
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                                color: selectedDate == null ? const Color(0xFF94A3B8) : const Color(0xFF0F172A),
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          if (selectedDate != null)
                                            GestureDetector(
                                              onTap: () {
                                                setModalState(() => selectedDate = null);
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
                                    label: AppTranslations.t('tasks.due_time', lang: lang),
                                  ),
                                  InkWell(
                                    onTap: () async {
                                      final picked = await showTimePicker(
                                        context: context,
                                        initialTime: selectedTime ?? const TimeOfDay(hour: 10, minute: 0),
                                      );
                                      if (picked != null) {
                                        setModalState(() => selectedTime = picked);
                                        draft.notifyChanged();
                                      }
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                      decoration: BoxDecoration(
                                        border: Border.all(color: const Color(0xFFCBD5E1)),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(Icons.access_time_rounded, size: 16, color: Color(0xFF0284C7)),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              selectedTime == null
                                                  ? AppTranslations.pick(
                                                      lang,
                                                      en: 'Select Time',
                                                      mr: 'वेळ निवडा',
                                                      hi: 'समय चुनें',
                                                    )
                                                  : AppTranslations.formatTime(
                                                      DateTime(2026, 1, 1, selectedTime!.hour, selectedTime!.minute),
                                                      lang,
                                                    ),
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                                color: selectedTime == null ? const Color(0xFF94A3B8) : const Color(0xFF0F172A),
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          if (selectedTime != null)
                                            GestureDetector(
                                              onTap: () {
                                                setModalState(() => selectedTime = null);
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
                          ],
                        ),

                        const SizedBox(height: 16),

                        // Priority Dropdown
                        AppDropdownFormField<String>(
                          label: AppTranslations.pick(
                            lang,
                            en: 'Priority Level',
                            mr: 'प्राधान्यता स्तर',
                            hi: 'प्राथमिकता स्तर',
                          ),
                          value: selectedPriority,
                          items: [
                            DropdownMenuItem(value: 'Low', child: Text(AppTranslations.getPriority('Low', lang))),
                            DropdownMenuItem(value: 'Medium', child: Text(AppTranslations.getPriority('Medium', lang))),
                            DropdownMenuItem(value: 'High', child: Text(AppTranslations.getPriority('High', lang))),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              setModalState(() => selectedPriority = val);
                              draft.notifyChanged();
                            }
                          },
                        ),

                        const SizedBox(height: 16),

                        // Address / Location & Office
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppFieldLabel(
                                    label: AppTranslations.pick(
                                      lang,
                                      en: 'Address / Area',
                                      mr: 'पत्ता / परिसर',
                                      hi: 'पता / क्षेत्र',
                                    ),
                                  ),
                                  TextField(
                                    controller: addrCtrl,
                                    decoration: InputDecoration(
                                      hintText: AppTranslations.pick(
                                        lang,
                                        en: 'e.g. Ward Office / Lane 4',
                                        mr: 'उदा. प्रभाग कार्यालय / गल्ली ४',
                                        hi: 'उदा. वार्ड कार्यालय / गली ४',
                                      ),
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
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
                                    label: AppTranslations.pick(
                                      lang,
                                      en: 'Office / Department',
                                      mr: 'कार्यालय / विभाग',
                                      hi: 'कार्यालय / विभाग',
                                    ),
                                  ),
                                  TextField(
                                    controller: officeCtrl,
                                    decoration: InputDecoration(
                                      hintText: AppTranslations.pick(
                                        lang,
                                        en: 'e.g. PMC Water Supply Dept',
                                        mr: 'उदा. मनपा पाणीपुरवठा विभाग',
                                        hi: 'उदा. नगर निगम जल आपूर्ति विभाग',
                                      ),
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 16),

                        // Person to meet & Assigned staff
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
                                      en: 'Person to Meet',
                                      mr: 'भेटायची व्यक्ती',
                                      hi: 'मिलने वाले व्यक्ति',
                                    ),
                                  ),
                                  TextField(
                                    controller: personCtrl,
                                    decoration: InputDecoration(
                                      hintText: AppTranslations.pick(
                                        lang,
                                        en: 'e.g. S. V. Kulkarni',
                                        mr: 'उदा. एस. व्ही. कुलकर्णी',
                                        hi: 'उदा. एस. वी. कुलकर्णी',
                                      ),
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: AppDropdownFormField<String>(
                                label: AppTranslations.t('tasks.assign_staff', lang: lang),
                                value: (selectedStaffId != null &&
                                        _staffList.any((s) => s.id == selectedStaffId))
                                    ? selectedStaffId!
                                    : '',
                                items: [
                                  DropdownMenuItem(
                                    value: '',
                                    child: Text(
                                      AppTranslations.t('tasks.select_staff', lang: lang),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  ..._staffList.map((s) {
                                    final roleLabel = AppTranslations.getRoleName(s.role ?? 'Staff', lang);
                                    return DropdownMenuItem(
                                      value: s.id,
                                      child: Text('${s.name} ($roleLabel)', overflow: TextOverflow.ellipsis),
                                    );
                                  }),
                                ],
                                onChanged: (val) {
                                  setModalState(
                                    () => selectedStaffId = (val == null || val.isEmpty) ? null : val,
                                  );
                                  draft.notifyChanged();
                                },
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 16),

                        // Description / Notes
                        AppFieldLabel(
                          label: AppTranslations.t('tasks.description', lang: lang),
                          isRequired: true,
                        ),
                        TextField(
                          controller: descCtrl,
                          maxLines: 3,
                          decoration: InputDecoration(
                            hintText: AppTranslations.pick(
                              lang,
                              en: 'Agenda points, background, or action items...',
                              mr: 'अजेंडा मुद्दे, पार्श्वभूमी किंवा कार्यवाहीचे मुद्दे...',
                              hi: 'कार्यसूची के बिंदु, पृष्ठभूमि या आवश्यक कार्रवाई...',
                            ),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),

                        const SizedBox(height: 20),

                        // Save Button (Scrolls together with form)
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () async {
                              final title = titleCtrl.text.trim();
                              final desc = descCtrl.text.trim();
                              final ok = await validateAndShowRequiredPopup(
                                ctx,
                                lang: lang,
                                fields: [
                                  RequiredFieldCheck(
                                    AppTranslations.t('tasks.task_title', lang: lang),
                                    title.isEmpty,
                                  ),
                                  RequiredFieldCheck(
                                    AppTranslations.t('tasks.description', lang: lang),
                                    desc.isEmpty,
                                  ),
                                ],
                              );
                              if (!ok) return;

                              await draft.markSubmitted();
                              Navigator.pop(ctx);
                              final String? timeStr = selectedTime == null
                                  ? null
                                  : '${selectedTime!.hour.toString().padLeft(2, '0')}:${selectedTime!.minute.toString().padLeft(2, '0')}';
                              StaffModel? matchedStaff;
                              if (selectedStaffId != null) {
                                for (final s in _staffList) {
                                  if (s.id == selectedStaffId) {
                                    matchedStaff = s;
                                    break;
                                  }
                                }
                              }

                              final newTask = DiaryTaskModel(
                                id: 'TASK-${DateTime.now().millisecondsSinceEpoch % 10000}',
                                title: title,
                                description: desc,
                                priority: selectedPriority,
                                status: 'Pending',
                                dueDate: selectedDate,
                                dueTime: timeStr,
                                address: addrCtrl.text.trim().isEmpty ? null : addrCtrl.text.trim(),
                                officeName: officeCtrl.text.trim().isEmpty ? null : officeCtrl.text.trim(),
                                meetPersonName: personCtrl.text.trim().isEmpty ? null : personCtrl.text.trim(),
                                assignedStaffId: selectedStaffId,
                                assignedStaffName: matchedStaff?.name,
                                createdAt: DateTime.now(),
                              );

                              setState(() {
                                _allTasks.insert(0, newTask);
                              });

                              try {
                                final repo = ref.read(diaryTasksRepoProvider);
                                await repo.addTask(newTask);
                                await _fetchTasks(showLoading: false);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        AppTranslations.pick(
                                          lang,
                                          en: 'Diary task added successfully!',
                                          mr: 'दैनिक नोंद यशस्वीरीत्या जतन झाली!',
                                          hi: 'डायरी कार्य सफलतापूर्वक जोड़ा गया!',
                                        ),
                                      ),
                                      backgroundColor: const Color(0xFF0284C7),
                                    ),
                                  );
                                }
                              } catch (e) {
                                await _fetchTasks(showLoading: false);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Error: $e'),
                                      backgroundColor: const Color(0xFFDC2626),
                                    ),
                                  );
                                }
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0284C7),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            child: Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Save & Schedule',
                                mr: 'जतन करा आणि वेळापत्रक ठरवा',
                                hi: 'सहेजें और शेड्यूल करें',
                              ),
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ),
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
    final filtered = _filteredTasks;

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
                AppTranslations.getNavTitle('diary', lang),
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
                  en: 'Daily visits, meetings and diary itinerary',
                  mr: 'दैनिक नियोजन, बैठका व क्षेत्रीय भेटींची नोंद',
                  hi: 'दैनिक कार्यसूची, बैठकें और क्षेत्रीय दौरे',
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
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _openAddTaskModal,
          backgroundColor: const Color(0xFF0284C7),
          icon: const Icon(Icons.add_rounded, color: Colors.white),
          label: Text(
            AppTranslations.pick(lang, en: 'New Task', mr: 'नवीन नोंद', hi: 'नई प्रविष्टि'),
            style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
          ),
        ),
        body: Column(
          children: [
            // 1. Primary Navigation Tabs (matching Complaints & Requests format)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    // Timeline Tab
                    Expanded(
                      child: _buildPrimaryTab(
                        label: AppTranslations.pick(lang, en: 'Timeline', mr: 'टाइमलाइन', hi: 'समयरेखा'),
                        isActive: _activeTab == 'timeline',
                        icon: Icons.access_time_rounded,
                        onTap: () => setState(() {
                          _activeTab = 'timeline';
                          _displayedLimit = 20;
                        }),
                      ),
                    ),
                    const SizedBox(width: 4),
                    // All Tasks Tab
                    Expanded(
                      child: _buildPrimaryTab(
                        label: AppTranslations.pick(lang, en: 'All Tasks', mr: 'सर्व कामे', hi: 'सभी कार्य'),
                        isActive: _activeTab == 'all',
                        icon: Icons.format_list_bulleted_rounded,
                        onTap: () => setState(() {
                          _activeTab = 'all';
                          _displayedLimit = 20;
                        }),
                      ),
                    ),
                    const SizedBox(width: 4),
                    // Completed Tab
                    Expanded(
                      child: _buildPrimaryTab(
                        label: AppTranslations.getStatus('completed', lang),
                        isActive: _activeTab == 'completed',
                        icon: Icons.check_circle_outline_rounded,
                        onTap: () => setState(() {
                          _activeTab = 'completed';
                          _displayedLimit = 20;
                        }),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 2. Timeline Date Switcher + Web-Matched Search, Area & Date Filters
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_activeTab == 'timeline') ...[
                    Row(
                      children: [
                        // Today Shortcut
                        InkWell(
                          onTap: _jumpToToday,
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: _isSameDay(_selectedTimelineDate, DateTime.now())
                                  ? const Color(0xFFE0F2FE)
                                  : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: _isSameDay(_selectedTimelineDate, DateTime.now())
                                    ? const Color(0xFF0284C7)
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Text(
                              AppTranslations.pick(lang, en: 'Today', mr: 'आज', hi: 'आज'),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: _isSameDay(_selectedTimelineDate, DateTime.now())
                                    ? const Color(0xFF0284C7)
                                    : const Color(0xFF475569),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),

                        // Date Navigator
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.chevron_left_rounded, size: 22, color: Color(0xFF0284C7)),
                                  onPressed: () => _changeTimelineDate(-1),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                ),
                                Flexible(
                                  child: InkWell(
                                    onTap: () async {
                                      final picked = await showThemedDatePicker(
                                        context: context,
                                        initialDate: _selectedTimelineDate,
                                        firstDate: DateTime(2020),
                                        lastDate: DateTime(2030),
                                      );
                                      if (picked != null) {
                                        setState(() {
                                          _selectedTimelineDate = picked;
                                          _displayedLimit = 20;
                                        });
                                      }
                                    },
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.calendar_month_outlined, size: 15, color: Color(0xFF0284C7)),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            AppTranslations.formatDate(_selectedTimelineDate, lang, pattern: 'dd MMM yyyy'),
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.chevron_right_rounded, size: 22, color: Color(0xFF0284C7)),
                                  onPressed: () => _changeTimelineDate(1),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        AppPdfButton.icon(
                          tooltip: AppTranslations.getDownloadReport(lang),
                          onPressed: () {
                            DiaryReportGenerator.generateAndPrintTasksReport(
                              tasks: filtered,
                              filterTitle: '${AppTranslations.pick(lang, en: 'Date', mr: 'दिनांक', hi: 'तिथि')}: ${AppTranslations.formatDate(_selectedTimelineDate, lang, pattern: 'dd MMM yyyy')}',
                              lang: lang,
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],

                  // Search Row (+ PDF button on non-timeline tabs)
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
                                en: 'Search title, address, office...',
                                mr: 'शीर्षक, पत्ता, कार्यालय किंवा व्यक्ती शोधा...',
                                hi: 'शीर्षक, पता, कार्यालय या व्यक्ति खोजें...',
                              ),
                              hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                              prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF94A3B8)),
                              suffixIcon: _searchCtrl.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.close_rounded, size: 16, color: Color(0xFF64748B)),
                                      padding: EdgeInsets.zero,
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
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(color: Color(0xFF0284C7)),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (_activeTab == 'timeline') ...[
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 142,
                          child: _DiaryCompactFilterButton(
                            icon: Icons.location_on_outlined,
                            label: _areaQuery.isNotEmpty
                                ? AppTranslations.getAreaName(_areaQuery, lang)
                                : AppTranslations.pick(lang, en: 'Search Area', mr: 'भाग शोधा', hi: 'क्षेत्र खोजें'),
                            isActive: _areaQuery.isNotEmpty,
                            onTap: () => _openAreaFilterSheet(context, lang),
                            onClear: _areaQuery.isNotEmpty
                                ? () => setState(() {
                                      _areaQuery = '';
                                      _displayedLimit = 20;
                                    })
                                : null,
                          ),
                        ),
                      ] else ...[
                        const SizedBox(width: 8),
                        AppPdfButton.icon(
                          tooltip: AppTranslations.getDownloadReport(lang),
                          onPressed: () {
                            DiaryReportGenerator.generateAndPrintTasksReport(
                              tasks: filtered,
                              filterTitle: 'Tab: $_activeTab | Priority: $_selectedPriority',
                              lang: lang,
                            );
                          },
                        ),
                      ],
                    ],
                  ),

                  // Row 2 on 'All Tasks' & 'Completed': Search Area + Filter by Date (Web Tasks.tsx parity)
                  if (_activeTab != 'timeline') ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _DiaryCompactFilterButton(
                            icon: Icons.location_on_outlined,
                            label: _areaQuery.isNotEmpty
                                ? AppTranslations.getAreaName(_areaQuery, lang)
                                : AppTranslations.pick(lang, en: 'Search Area', mr: 'भाग शोधा', hi: 'क्षेत्र खोजें'),
                            isActive: _areaQuery.isNotEmpty,
                            onTap: () => _openAreaFilterSheet(context, lang),
                            onClear: _areaQuery.isNotEmpty
                                ? () => setState(() {
                                      _areaQuery = '';
                                      _displayedLimit = 20;
                                    })
                                : null,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _DiaryCompactFilterButton(
                            icon: Icons.calendar_today_outlined,
                            label: _dateQuery.isNotEmpty
                                ? _formatDateSearchDisplay(_dateQuery, lang)
                                : AppTranslations.pick(lang, en: 'Filter by Date', mr: 'दिनांक निवडा', hi: 'तिथि चुनें'),
                            isActive: _dateQuery.isNotEmpty,
                            onTap: () => _openDateFilterSheet(context, lang),
                            onClear: _dateQuery.isNotEmpty
                                ? () => setState(() {
                                      _dateQuery = '';
                                      _displayedLimit = 20;
                                    })
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ],

                  // Active Filter Chips
                  if (_areaQuery.isNotEmpty || (_activeTab != 'timeline' && _dateQuery.isNotEmpty)) ...[
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          if (_areaQuery.isNotEmpty)
                            _buildDiaryFilterChip(
                              label: AppTranslations.getAreaName(_areaQuery, lang),
                              prefix: AppTranslations.pick(lang, en: 'Area: ', mr: 'भाग: ', hi: 'क्षेत्र: '),
                              onDelete: () => setState(() {
                                _areaQuery = '';
                                _displayedLimit = 20;
                              }),
                            ),
                          if (_activeTab != 'timeline' && _dateQuery.isNotEmpty) ...[
                            if (_areaQuery.isNotEmpty) const SizedBox(width: 6),
                            _buildDiaryFilterChip(
                              label: _formatDateSearchDisplay(_dateQuery, lang),
                              prefix: AppTranslations.pick(lang, en: 'Date: ', mr: 'तारीख: ', hi: 'तिथि: '),
                              onDelete: () => setState(() {
                                _dateQuery = '';
                                _displayedLimit = 20;
                              }),
                            ),
                          ],
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: _clearAllFilters,
                            child: Text(
                              AppTranslations.pick(lang, en: 'Clear all', mr: 'सर्व साफ करा', hi: 'सभी साफ़ करें'),
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0284C7),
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

            // 3. Main Tasks List / Timeline
            Expanded(
              child: _isLoading
                  ? const AppShimmerList(count: 6)
                  : filtered.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.event_note_outlined, size: 52, color: Color(0xFFCBD5E1)),
                                const SizedBox(height: 12),
                                Text(
                                  _activeTab == 'timeline'
                                      ? AppTranslations.pick(
                                          lang,
                                          en: 'No tasks scheduled for this day',
                                          mr: 'आजच्या तारखेला कोणतीही कामे नाहीत',
                                          hi: 'आज के लिए कोई कार्य निर्धारित नहीं है',
                                        )
                                      : AppTranslations.pick(
                                          lang,
                                          en: 'No diary tasks found',
                                          mr: 'कोणत्याही नोंदी आढळल्या नाहीत',
                                          hi: 'कोई डायरी कार्य नहीं मिला',
                                        ),
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  AppTranslations.pick(
                                    lang,
                                    en: 'Tap "+ New Task" below to record a meeting, visit, or appointment.',
                                    mr: 'नवीन काम किंवा दौरा जोडण्यासाठी खालील "+ नवीन नोंद" वर टॅप करा.',
                                    hi: 'नई प्रविष्टि या दौरा जोड़ने के लिए नीचे "+ नई प्रविष्टि" पर टैप करें।',
                                  ),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                                ),
                                if (_hasActiveFilters) ...[
                                  const SizedBox(height: 12),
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
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: const Color(0xFF0284C7),
                                      side: const BorderSide(color: Color(0xFF0284C7)),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _fetchTasks,
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                            itemCount: _visibleTasks.length + (filtered.isNotEmpty ? 1 : 0),
                            itemBuilder: (ctx, index) {
                              if (index == _visibleTasks.length) {
                                return AppLoadMoreFooter(
                                  currentCount: _visibleTasks.length,
                                  totalCount: filtered.length,
                                  pageSize: 20,
                                  onLoadMore: () => setState(() => _displayedLimit += 20),
                                  label: AppTranslations.pick(lang, en: 'tasks', mr: 'कामे', hi: 'कार्य'),
                                );
                              }
                              final task = _visibleTasks[index];
                              return _buildTaskCard(task, lang);
                            },
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDiaryFilterChip({
    required String label,
    required String prefix,
    required VoidCallback onDelete,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 3, 4, 3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$prefix$label',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onDelete,
            child: const Icon(Icons.cancel_rounded, size: 14, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }

  void _openAreaFilterSheet(BuildContext context, String lang) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (ctx) => _DiarySearchFilterSheet(
        lang: lang,
        icon: Icons.location_on_rounded,
        itemIcon: Icons.location_on_outlined,
        title: AppTranslations.pick(
          lang,
          en: 'Search Area / Office',
          mr: 'भाग / कार्यालय शोधा',
          hi: 'क्षेत्र / कार्यालय खोजें',
        ),
        hintText: AppTranslations.pick(
          lang,
          en: 'Search area or office...',
          mr: 'भाग किंवा कार्यालय शोधा...',
          hi: 'क्षेत्र या कार्यालय खोजें...',
        ),
        allLabel: AppTranslations.getAllAreas(lang),
        emptyLabel: AppTranslations.pick(
          lang,
          en: 'No areas found',
          mr: 'कोणतेही क्षेत्र सापडले नाही',
          hi: 'कोई क्षेत्र नहीं मिला',
        ),
        initialValue: _areaQuery,
        options: _uniqueAreas,
        optionDisplay: (area) => AppTranslations.getAreaName(area, lang),
        optionMatcher: (area, q) {
          final raw = AppTranslations.normalizeAsciiDigits(area).toLowerCase();
          final loc = AppTranslations.normalizeAsciiDigits(
            AppTranslations.getAreaName(area, lang),
          ).toLowerCase();
          return raw.contains(q) || loc.contains(q);
        },
        onSelect: (selected) {
          Navigator.pop(ctx);
          setState(() {
            _areaQuery = selected ?? '';
            _displayedLimit = 20;
          });
        },
      ),
    );
  }

  Future<void> _pickCustomFilterDate(BuildContext context) async {
    final picked = await showThemedDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      setState(() {
        _dateQuery = DateFormat('MMM d, yyyy').format(picked);
        _displayedLimit = 20;
      });
    }
  }

  void _openDateFilterSheet(BuildContext context, String lang) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (ctx) => _DiarySearchFilterSheet(
        lang: lang,
        icon: Icons.calendar_today_rounded,
        itemIcon: Icons.calendar_today_outlined,
        title: AppTranslations.pick(
          lang,
          en: 'Filter by Date',
          mr: 'तारीख निवडा',
          hi: 'तिथि के अनुसार फ़िल्टर करें',
        ),
        hintText: AppTranslations.pick(
          lang,
          en: 'Search date (e.g. Dec 2026)...',
          mr: 'तारीख शोधा...',
          hi: 'तिथि खोजें...',
        ),
        allLabel: AppTranslations.pick(
          lang,
          en: 'All Dates (Clear Date Filter)',
          mr: 'सर्व तारखा (फिल्टर काढा)',
          hi: 'सभी तिथियां (फ़िल्टर हटाएं)',
        ),
        emptyLabel: AppTranslations.pick(
          lang,
          en: 'No dates found',
          mr: 'कोणतीही तारीख सापडली नाही',
          hi: 'कोई तिथि नहीं मिली',
        ),
        initialValue: _dateQuery,
        options: _uniqueDates,
        optionDisplay: (key) => _formatDateSearchDisplay(key, lang),
        optionMatcher: (key, q) {
          if (AppTranslations.normalizeAsciiDigits(key).toLowerCase().contains(q)) {
            return true;
          }
          final parsed = DateFormat('MMM d, yyyy').tryParse(key);
          if (parsed != null) {
            final loc1 = AppTranslations.normalizeAsciiDigits(
              AppTranslations.formatDate(parsed, lang, pattern: 'MMM d, yyyy'),
            ).toLowerCase();
            final loc2 = AppTranslations.normalizeAsciiDigits(
              AppTranslations.formatDate(parsed, lang, pattern: 'dd MMM yyyy'),
            ).toLowerCase();
            return loc1.contains(q) || loc2.contains(q);
          }
          return false;
        },
        onPickCalendar: () async {
          Navigator.pop(ctx);
          await _pickCustomFilterDate(context);
        },
        onSelect: (selected) {
          Navigator.pop(ctx);
          setState(() {
            _dateQuery = selected ?? '';
            _displayedLimit = 20;
          });
        },
      ),
    );
  }

  Widget _buildPrimaryTab({
    required String label,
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
                label,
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

  Widget _buildTaskCard(DiaryTaskModel task, String lang) {
    Color priorityColor;
    Color priorityBg;
    switch (task.priority.toLowerCase()) {
      case 'high':
        priorityColor = const Color(0xFF1E293B);
        priorityBg = const Color(0xFFE2E8F0);
        break;
      case 'medium':
        priorityColor = const Color(0xFF475569);
        priorityBg = const Color(0xFFF8FAFC);
        break;
      default:
        priorityColor = const Color(0xFF0284C7);
        priorityBg = const Color(0xFFF0F9FF);
    }

    final formattedTime = _formatTaskTime(task, lang);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: task.isCompleted ? const Color(0xFFBAE6FD) : const Color(0xFFE2E8F0),
          width: task.isCompleted ? 1.2 : 1.0,
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x06000000), blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => DiaryDetailScreen(
                task: task,
                onTaskUpdated: _fetchTasks,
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
              // Header: Checkbox, Title & Priority
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // One-Tap Status Checkbox
                  InkWell(
                    onTap: () => _toggleTaskStatus(task),
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 10, top: 2),
                      child: Icon(
                        task.isCompleted ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                        color: task.isCompleted ? const Color(0xFF0284C7) : const Color(0xFF94A3B8),
                        size: 22,
                      ),
                    ),
                  ),

                  // Title & Meta
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppTranslatedText(
                          task.title,
                          targetLanguage: lang,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: task.isCompleted ? const Color(0xFF64748B) : const Color(0xFF0F172A),
                            decoration: task.isCompleted ? TextDecoration.lineThrough : null,
                            height: 1.3,
                          ),
                        ),
                        if (task.description != null && task.description!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          AppTranslatedText(
                            task.description!,
                            targetLanguage: lang,
                            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.3),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(width: 8),

                  // Priority Pill
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: priorityBg,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: priorityColor.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      AppTranslations.getPriority(task.priority, lang),
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: priorityColor),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // Badges Row: Time, Location, Office, Person
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (formattedTime.isNotEmpty)
                    _buildPill(
                      Icons.access_time_rounded,
                      formattedTime,
                      const Color(0xFF0284C7),
                      const Color(0xFFF0F9FF),
                    ),
                  if (task.dueDate != null && _activeTab != 'timeline')
                    _buildPill(
                      Icons.calendar_today_outlined,
                      AppTranslations.formatDate(task.dueDate!, lang, pattern: 'MMM d, yyyy'),
                      const Color(0xFF475569),
                      const Color(0xFFF8FAFC),
                    ),
                  if (task.officeName != null && task.officeName!.isNotEmpty)
                    _buildPill(
                      Icons.business_outlined,
                      task.officeName!,
                      const Color(0xFF0369A1),
                      const Color(0xFFF0F9FF),
                      translate: true,
                      lang: lang,
                    ),
                  if (task.address != null && task.address!.isNotEmpty)
                    _buildPill(
                      Icons.location_on_outlined,
                      AppTranslations.getAreaName(task.address!, lang),
                      const Color(0xFF334155),
                      const Color(0xFFF1F5F9),
                      translate: true,
                      lang: lang,
                    ),
                  if (task.meetPersonName != null && task.meetPersonName!.isNotEmpty)
                    _buildPill(
                      Icons.person_outline,
                      task.meetPersonName!,
                      const Color(0xFF0284C7),
                      const Color(0xFFF0F9FF),
                      translate: true,
                      isName: true,
                      lang: lang,
                    ),
                ],
              ),

              const SizedBox(height: 8),

              // Footer: Assigned to & Details link
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (task.assignedStaffName != null && task.assignedStaffName!.isNotEmpty)
                    Expanded(
                      child: Row(
                        children: [
                          const Icon(Icons.badge_outlined, size: 13, color: Color(0xFF64748B)),
                          const SizedBox(width: 4),
                          Flexible(
                            child: AppTranslatedText(
                              task.assignedStaffName!,
                              isName: true,
                              targetLanguage: lang,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    const SizedBox.shrink(),

                  Row(
                    children: [
                      Text(
                        AppTranslations.getDetails(lang),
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

  Widget _buildPill(
    IconData icon,
    String label,
    Color textColor,
    Color bgColor, {
    bool translate = false,
    bool isName = false,
    String? lang,
  }) {
    final textStyle = TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: textColor);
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
          Flexible(
            child: translate
                ? AppTranslatedText(
                    label,
                    isName: isName,
                    targetLanguage: lang,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textStyle,
                  )
                : Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textStyle,
                  ),
          ),
        ],
      ),
    );
  }
}

class _DiaryCompactFilterButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  const _DiaryCompactFilterButton({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: isActive ? const Color(0xFFE0F2FE) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isActive ? const Color(0xFF0284C7) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: const Color(0xFF0284C7)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                  color: isActive ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                ),
              ),
            ),
            if (onClear != null)
              GestureDetector(
                onTap: onClear,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 3),
                  child: Icon(Icons.close_rounded, size: 15, color: Color(0xFF64748B)),
                ),
              ),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: Color(0xFF0284C7)),
          ],
        ),
      ),
    );
  }
}

class _DiarySearchFilterSheet extends StatefulWidget {
  final String lang;
  final IconData icon;
  final IconData itemIcon;
  final String title;
  final String hintText;
  final String allLabel;
  final String emptyLabel;
  final String initialValue;
  final List<String> options;
  final String Function(String option) optionDisplay;
  final bool Function(String option, String query) optionMatcher;
  final VoidCallback? onPickCalendar;
  final ValueChanged<String?> onSelect;

  const _DiarySearchFilterSheet({
    required this.lang,
    required this.icon,
    required this.itemIcon,
    required this.title,
    required this.hintText,
    required this.allLabel,
    required this.emptyLabel,
    required this.initialValue,
    required this.options,
    required this.optionDisplay,
    required this.optionMatcher,
    this.onPickCalendar,
    required this.onSelect,
  });

  @override
  State<_DiarySearchFilterSheet> createState() => _DiarySearchFilterSheetState();
}

class _DiarySearchFilterSheetState extends State<_DiarySearchFilterSheet> {
  late final TextEditingController _searchCtrl = TextEditingController(text: widget.initialValue);

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    final q = AppTranslations.normalizeAsciiDigits(_searchCtrl.text.trim()).toLowerCase();
    final matches = q.isEmpty
        ? widget.options
        : widget.options.where((o) => widget.optionMatcher(o, q)).toList();

    return Material(
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.72),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 12, 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(widget.icon, color: const Color(0xFF0284C7), size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            if (widget.onPickCalendar != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: InkWell(
                  onTap: widget.onPickCalendar,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F9FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBAE6FD)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.calendar_month_rounded, size: 18, color: Color(0xFF0284C7)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Pick any date from calendar',
                              mr: 'कॅलेंडरमधून तारीख निवडा',
                              hi: 'कैलेंडर से कोई भी तिथि चुनें',
                            ),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0284C7),
                            ),
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, size: 20, color: Color(0xFF0284C7)),
                      ],
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (_) => setState(() {}),
                onSubmitted: (val) {
                  final clean = val.trim();
                  widget.onSelect(clean.isEmpty ? null : clean);
                },
                style: const TextStyle(fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: widget.hintText,
                  prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF94A3B8)),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 16),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() {});
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                  ),
                ),
              ),
            ),
            const Divider(height: 1, color: Color(0xFFE2E8F0)),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.fromLTRB(12, 8, 12, MediaQuery.of(context).viewInsets.bottom + 16),
                children: [
                  ListTile(
                    dense: true,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    leading: Icon(
                      Icons.all_inclusive_rounded,
                      size: 18,
                      color: widget.initialValue.isEmpty ? const Color(0xFF0284C7) : const Color(0xFF64748B),
                    ),
                    title: Text(
                      widget.allLabel,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: widget.initialValue.isEmpty ? FontWeight.w700 : FontWeight.w500,
                        color: widget.initialValue.isEmpty ? const Color(0xFF0284C7) : const Color(0xFF1E293B),
                      ),
                    ),
                    trailing: widget.initialValue.isEmpty
                        ? const Icon(Icons.check_rounded, color: Color(0xFF0284C7), size: 18)
                        : null,
                    onTap: () => widget.onSelect(null),
                  ),
                  if (_searchCtrl.text.trim().isNotEmpty)
                    ListTile(
                      dense: true,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      leading: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF0284C7)),
                      title: Text(
                        '${AppTranslations.pick(lang, en: 'Filter by:', mr: 'नुसार गाळा:', hi: 'फ़िल्टर करें:')} "${_searchCtrl.text.trim()}"',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0284C7),
                        ),
                      ),
                      onTap: () => widget.onSelect(_searchCtrl.text.trim()),
                    ),
                  const Divider(height: 8, thickness: 0.5, color: Color(0xFFE2E8F0)),
                  if (matches.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Center(
                        child: Text(
                          widget.emptyLabel,
                          style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                        ),
                      ),
                    )
                  else
                    ...matches.map((item) {
                      final isSelected = widget.initialValue == item;
                      return ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        leading: Icon(
                          widget.itemIcon,
                          size: 18,
                          color: isSelected ? const Color(0xFF0284C7) : const Color(0xFF64748B),
                        ),
                        title: Text(
                          widget.optionDisplay(item),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                            color: isSelected ? const Color(0xFF0284C7) : const Color(0xFF1E293B),
                          ),
                        ),
                        trailing: isSelected
                            ? const Icon(Icons.check_rounded, color: Color(0xFF0284C7), size: 18)
                            : null,
                        onTap: () => widget.onSelect(item),
                      );
                    }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}