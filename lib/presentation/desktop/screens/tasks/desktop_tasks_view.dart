import 'package:flutter/material.dart';
import 'package:nagarsevak_mobile/core/services/form_draft_service.dart';
import 'package:nagarsevak_mobile/presentation/providers/tenant_provider.dart';
import 'package:nagarsevak_mobile/presentation/widgets/draft_status_banner.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../common/desktop_overview_card.dart';
import '../../common/desktop_responsive.dart';
import 'package:intl/intl.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/realtime_sync_service.dart';
import '../../../../core/services/translation_service.dart';
import '../../../providers/language_provider.dart';
import 'package:nagarsevak_mobile/core/theme/app_colors.dart';
import 'package:nagarsevak_mobile/data/models/diary_task_model.dart';
import 'package:nagarsevak_mobile/data/models/staff_model.dart';
import 'package:nagarsevak_mobile/data/repositories/complaints_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/diary_tasks_repository.dart';
import 'package:nagarsevak_mobile/presentation/desktop/common/desktop_modal_dialog.dart';
import 'package:nagarsevak_mobile/presentation/screens/diary/diary_report_generator.dart';
import 'package:nagarsevak_mobile/presentation/widgets/app_date_picker.dart';
import 'package:nagarsevak_mobile/presentation/widgets/app_dropdown.dart';
import 'package:nagarsevak_mobile/presentation/widgets/app_load_more_footer.dart';
import 'package:nagarsevak_mobile/presentation/widgets/app_required_fields_dialog.dart';

/// Desktop Tasks View matching Tasks.tsx verbatim:
/// - Sticky Header: Title + Found Counter + Help + Scan Doc + New Task
/// - 12-Column Search & Filter Bar (Search 6 cols, Area 3 cols, Date 3 cols)
/// - View Mode & Date Navigator Bar (Timeline vs Grid vs Report)
/// - 3x3 Layout Grid View (3 columns of cards matching lines 878-960)
/// - Vertical Timeline View with time indicator dots (matching lines 746-820)
/// - Tabular Report View (matching lines 663-740)
class DesktopTasksView extends ConsumerStatefulWidget {
  const DesktopTasksView({super.key});

  @override
  ConsumerState<DesktopTasksView> createState() => _DesktopTasksViewState();
}

class _DesktopTasksViewState extends ConsumerState<DesktopTasksView>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['tasks', 'staff'];

  @override
  void onRealtimeSync() => _loadTasks(showLoading: false);
  String _viewMode = 'grid'; // 'timeline' | 'grid' | 'table'
  DateTime _selectedDate = DateTime.now();
  String _searchQuery = '';
  String _selectedArea = 'All';
  String _selectedDateFilter = 'All';
  int _displayedLimit = 20;

  bool _loading = true;
  List<DiaryTaskModel> _tasks = [];
  List<StaffModel>? _staffListData = [];
  List<StaffModel> get _staffList => _staffListData ?? const [];

  List<DiaryTaskModel> get _visibleTasks =>
      _filteredTasks.take(_displayedLimit).toList();

  @override
  void initState() {
    super.initState();
    _loadTasks();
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

  Future<void> _loadTasks({bool showLoading = true}) async {
    if (showLoading) setState(() => _loading = true);
    try {
      final repo = ref.read(diaryTasksRepoProvider);
      final list = await repo.getTasks();
      if (mounted) {
        setState(() {
          _tasks = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<String> get _uniqueAreas {
    final areas = <String>{};
    for (final t in _tasks) {
      if (t.address != null && t.address!.trim().isNotEmpty) {
        areas.add(t.address!.trim());
      } else if (t.officeName != null && t.officeName!.trim().isNotEmpty) {
        areas.add(t.officeName!.trim());
      }
    }
    final sorted = areas.toList()..sort();
    return ['All', ...sorted];
  }

  List<String> get _uniqueDates {
    final dates = <String>{};
    for (final t in _tasks) {
      if (t.dueDate != null) {
        dates.add(DateFormat('yyyy-MM-dd').format(t.dueDate!));
      }
    }
    final sorted = dates.toList()..sort((a, b) => b.compareTo(a));
    return ['All', ...sorted];
  }

  List<DiaryTaskModel> get _filteredTasks {
    return _tasks.where((t) {
      if (_selectedArea != 'All') {
        final matches = (t.address != null && t.address == _selectedArea) ||
            (t.officeName != null && t.officeName == _selectedArea);
        if (!matches) return false;
      }
      if (_selectedDateFilter != 'All') {
        if (t.dueDate == null) return false;
        final formatted = DateFormat('yyyy-MM-dd').format(t.dueDate!);
        if (formatted != _selectedDateFilter) {
          return false;
        }
      }
      if (_searchQuery.trim().isNotEmpty) {
        final q = AppTranslations.normalizeAsciiDigits(_searchQuery).toLowerCase().trim();
        final matchTitle = t.title.toLowerCase().contains(q);
        final matchDesc = (t.description ?? '').toLowerCase().contains(q);
        final matchStaff = (t.assignedStaffName ?? '').toLowerCase().contains(q);
        if (!matchTitle && !matchDesc && !matchStaff) return false;
      }
      return true;
    }).toList();
  }

  List<DiaryTaskModel> get _timelineTasks {
    final selStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
    return _filteredTasks.where((t) {
      if (t.dueDate == null) return false;
      final dStr = DateFormat('yyyy-MM-dd').format(t.dueDate!);
      return dStr == selStr;
    }).toList();
  }

  bool _isToday(DateTime date) {
    final now = DateTime.now();
    return date.year == now.year && date.month == now.month && date.day == now.day;
  }

  void _changeDate(int days) {
    setState(() {
      _selectedDate = _selectedDate.add(Duration(days: days));
    });
  }

  TimeOfDay? _parseDueTime(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final parts = raw.trim().split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1].replaceAll(RegExp(r'[^0-9]'), ''));
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return null;
    }
    return TimeOfDay(hour: h, minute: m);
  }

  void _openNewTaskDialog({DiaryTaskModel? existingTask}) {
    if (_staffListData == null) {
      _loadStaff();
    }
    final titleCtrl = TextEditingController(text: existingTask?.title ?? '');
    final descCtrl = TextEditingController(text: existingTask?.description ?? '');
    final addressCtrl = TextEditingController(text: existingTask?.address ?? '');
    final officeCtrl = TextEditingController(text: existingTask?.officeName ?? '');
    final meetPersonCtrl = TextEditingController(text: existingTask?.meetPersonName ?? '');
    String priority = existingTask?.priority ?? 'Medium';
    if (priority != 'Low' && priority != 'Medium' && priority != 'High') {
      priority = 'Medium';
    }
    DateTime? dueDate = existingTask?.dueDate;
    TimeOfDay? dueTime = _parseDueTime(existingTask?.dueTime);
    String? selectedStaffId = existingTask?.assignedStaffId;
    bool isSaving = false;

    final initialPriority = priority;
    final initialDateIso = dueDate?.toIso8601String();
    final initialHour = dueTime?.hour;
    final initialMinute = dueTime?.minute;
    final initialStaffId = selectedStaffId;
    final draft = FormDraftBinding(
      draftKey: existingTask == null ? 'diary_task_form' : 'diary_task_edit_${existingTask.id}',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'title': titleCtrl,
        'desc': descCtrl,
        'address': addressCtrl,
        'office': officeCtrl,
        'meetPerson': meetPersonCtrl,
      },
      extraValues: () => {
        'priority': priority,
        'dueDate': dueDate?.toIso8601String(),
        'hour': dueTime?.hour,
        'minute': dueTime?.minute,
        'staffId': selectedStaffId,
      },
      restoreExtra: (extra) {
        if (extra['priority'] is String && extra['priority'].toString().isNotEmpty) {
          priority = extra['priority'].toString();
        }
        final d = extra['dueDate']?.toString();
        if (d != null && d.isNotEmpty) dueDate = DateTime.tryParse(d);
        final h = extra['hour'];
        final m = extra['minute'];
        if (h is num && m is num) {
          dueTime = TimeOfDay(hour: h.toInt().clamp(0, 23), minute: m.toInt().clamp(0, 59));
        }
        final sid = extra['staffId']?.toString();
        if (sid != null && sid.isNotEmpty) selectedStaffId = sid;
      },
      hasExtraChanges: () =>
          priority != initialPriority ||
          dueDate?.toIso8601String() != initialDateIso ||
          dueTime?.hour != initialHour ||
          dueTime?.minute != initialMinute ||
          selectedStaffId != initialStaffId,
      resetExtra: () {
        priority = initialPriority;
        dueDate = initialDateIso != null ? DateTime.tryParse(initialDateIso) : null;
        dueTime = (initialHour != null && initialMinute != null)
            ? TimeOfDay(hour: initialHour, minute: initialMinute)
            : null;
        selectedStaffId = initialStaffId;
      },
    );
    draft.attachAndRestore();
    var modalAlive = true;

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => ValueListenableBuilder<String>(
        valueListenable: appLanguageValueNotifier,
        builder: (ctx, dlgLang, _) => StatefulBuilder(
          builder: (ctx, setDlgState) {
            draft.onChanged = () {
              if (modalAlive && ctx.mounted) setDlgState(() {});
            };
            return DesktopModalDialog(
            title: existingTask != null
                ? AppTranslations.t('tasks.edit_task', lang: dlgLang)
                : AppTranslations.t('tasks.create_new_task', lang: dlgLang),
            subtitle: AppTranslations.getNavTitle('diary', dlgLang),
            icon: Icons.assignment_rounded,
            width: 580,
            onClose: () => Navigator.pop(ctx),
            actions: [
              DesktopModalDialog.cancelButton(ctx),
              const SizedBox(width: 12),
              DesktopModalDialog.primaryButton(
                text: existingTask != null
                    ? AppTranslations.t('common.save_changes', lang: dlgLang)
                    : AppTranslations.t('tasks.save_task', lang: dlgLang),
                isLoading: isSaving,
                onPressed: () async {
                  final title = titleCtrl.text.trim();
                  final desc = descCtrl.text.trim();
                  final ok = await validateAndShowRequiredPopup(
                    ctx,
                    lang: dlgLang,
                    fields: [
                      RequiredFieldCheck(
                        AppTranslations.t('tasks.task_title', lang: dlgLang),
                        title.isEmpty,
                      ),
                      RequiredFieldCheck(
                        AppTranslations.t('tasks.description', lang: dlgLang),
                        desc.isEmpty,
                      ),
                    ],
                  );
                  if (!ok) return;

                  setDlgState(() => isSaving = true);
                  try {
                    StaffModel? matchedStaff;
                    if (selectedStaffId != null && selectedStaffId!.isNotEmpty) {
                      for (final s in _staffList) {
                        if (s.id == selectedStaffId) {
                          matchedStaff = s;
                          break;
                        }
                      }
                    }

                    final formattedTime = dueTime != null
                        ? '${dueTime!.hour.toString().padLeft(2, '0')}:${dueTime!.minute.toString().padLeft(2, '0')}'
                        : null;

                    final repo = ref.read(diaryTasksRepoProvider);
                    final model = DiaryTaskModel(
                      id: existingTask?.id ?? '',
                      title: title,
                      description: desc,
                      priority: priority,
                      status: existingTask?.status ?? 'Pending',
                      dueDate: dueDate,
                      dueTime: formattedTime,
                      address: addressCtrl.text.trim(),
                      officeName: officeCtrl.text.trim(),
                      meetPersonName: meetPersonCtrl.text.trim(),
                      assignedStaffId: selectedStaffId,
                      assignedStaffName: matchedStaff?.name ?? existingTask?.assignedStaffName,
                    );

                    if (existingTask != null) {
                      await repo.updateTask(existingTask.id, model.toJson());
                    } else {
                      await repo.addTask(model);
                    }
                    await draft.markSubmitted();
                    if (ctx.mounted) Navigator.pop(ctx);
                    _loadTasks();
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Failed to save diary entry: $e'),
                          backgroundColor: const Color(0xFFDC2626),
                        ),
                      );
                    }
                  } finally {
                    if (ctx.mounted) setDlgState(() => isSaving = false);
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
                  lang: dlgLang,
                  onClear: () => draft.clearDraft(),
                ),
                // 1. Task Title *
                Text(
                  '${AppTranslations.t('tasks.task_title', lang: dlgLang)} *',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: titleCtrl,
                  decoration: desktopInputDecoration(
                    hintText: AppTranslations.pick(
                      dlgLang,
                      en: 'Enter title...',
                      mr: 'शीर्षक लिहा...',
                      hi: 'शीर्षक दर्ज करें...',
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 2. Priority & Due Date
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppTranslations.t('tasks.priority', lang: dlgLang),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                          ),
                          const SizedBox(height: 6),
                          AppDropdownFormField<String>(
                            value: priority,
                            items: ['Low', 'Medium', 'High'].map((p) {
                              return DropdownMenuItem(
                                value: p,
                                child: Text(AppTranslations.getPriority(p, dlgLang)),
                              );
                            }).toList(),
                            onChanged: (v) {
                              if (v != null) {
                                setDlgState(() => priority = v);
                                draft.notifyChanged();
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppTranslations.t('tasks.due_date', lang: dlgLang),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                          ),
                          const SizedBox(height: 6),
                          InkWell(
                            onTap: () async {
                              final picked = await showThemedDatePicker(
                                context: ctx,
                                initialDate: dueDate ?? DateTime.now(),
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2035),
                              );
                              if (picked != null) {
                                setDlgState(() => dueDate = picked);
                                draft.notifyChanged();
                              }
                            },
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFCBD5E1)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.calendar_today_rounded, size: 15, color: Color(0xFF64748B)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      dueDate != null
                                          ? AppTranslations.formatDate(dueDate!, dlgLang, pattern: 'dd/MM/yyyy')
                                          : AppTranslations.pick(dlgLang, en: 'Select date', mr: 'तारीख निवडा', hi: 'तिथि चुनें'),
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: dueDate != null ? const Color(0xFF0F172A) : const Color(0xFF94A3B8),
                                      ),
                                    ),
                                  ),
                                  if (dueDate != null)
                                    GestureDetector(
                                      onTap: () {
                                        setDlgState(() => dueDate = null);
                                        draft.notifyChanged();
                                      },
                                      child: const Icon(Icons.close_rounded, size: 16, color: Color(0xFF94A3B8)),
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

                // 3. Due Time & Address
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppTranslations.t('tasks.due_time', lang: dlgLang),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                          ),
                          const SizedBox(height: 6),
                          InkWell(
                            onTap: () async {
                              final picked = await showTimePicker(
                                context: ctx,
                                initialTime: dueTime ?? TimeOfDay.now(),
                              );
                              if (picked != null) {
                                setDlgState(() => dueTime = picked);
                                draft.notifyChanged();
                              }
                            },
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFCBD5E1)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.access_time_rounded, size: 15, color: Color(0xFF64748B)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      dueTime != null
                                          ? AppTranslations.formatTime(DateTime(2026, 1, 1, dueTime!.hour, dueTime!.minute), dlgLang)
                                          : AppTranslations.pick(dlgLang, en: 'Select time', mr: 'वेळ निवडा', hi: 'समय चुनें'),
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: dueTime != null ? const Color(0xFF0F172A) : const Color(0xFF94A3B8),
                                      ),
                                    ),
                                  ),
                                  if (dueTime != null)
                                    GestureDetector(
                                      onTap: () {
                                        setDlgState(() => dueTime = null);
                                        draft.notifyChanged();
                                      },
                                      child: const Icon(Icons.close_rounded, size: 16, color: Color(0xFF94A3B8)),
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
                          Text(
                            AppTranslations.t('tasks.address', lang: dlgLang),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: addressCtrl,
                            decoration: desktopInputDecoration(
                              hintText: AppTranslations.t('tasks.address_placeholder', lang: dlgLang),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // 4. Office Name & Person to Meet
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppTranslations.t('tasks.office_name', lang: dlgLang),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: officeCtrl,
                            decoration: desktopInputDecoration(
                              hintText: AppTranslations.t('tasks.office_placeholder', lang: dlgLang),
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
                          Text(
                            AppTranslations.t('tasks.meet_person', lang: dlgLang),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: meetPersonCtrl,
                            decoration: desktopInputDecoration(
                              hintText: AppTranslations.t('tasks.person_placeholder', lang: dlgLang),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // 5. Assign to Staff Dropdown (matching Tasks.tsx lines 613-625)
                Text(
                  AppTranslations.t('tasks.assign_staff', lang: dlgLang),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                AppDropdownFormField<String>(
                  value: selectedStaffId ?? '',
                  items: [
                    DropdownMenuItem(
                      value: '',
                      child: Text(AppTranslations.t('tasks.select_staff', lang: dlgLang)),
                    ),
                    ..._staffList.map((s) {
                      final roleLabel = AppTranslations.getRoleName(s.role ?? 'Staff', dlgLang);
                      return DropdownMenuItem(
                        value: s.id,
                        child: Text('${s.name} ($roleLabel)', overflow: TextOverflow.ellipsis),
                      );
                    }),
                  ],
                  onChanged: (v) {
                    setDlgState(() => selectedStaffId = (v == null || v.isEmpty) ? null : v);
                    draft.notifyChanged();
                  },
                ),
                const SizedBox(height: 14),

                // 6. Description * (matching Tasks.tsx line 631)
                Text(
                  '${AppTranslations.t('tasks.description', lang: dlgLang)} *',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: desktopInputDecoration(
                    hintText: AppTranslations.pick(
                      dlgLang,
                      en: 'Enter description...',
                      mr: 'तपशील लिहा...',
                      hi: 'विवरण दर्ज करें...',
                    ),
                  ),
                ),
              ],
            ),
          );
          },
        ),
      ),
    ).whenComplete(() {
      modalAlive = false;
      draft.dispose();
    });
  }

  Future<void> _confirmDeleteTask(DiaryTaskModel task, String lang) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppTranslations.t('common.delete_confirm', lang: lang)),
        content: Text(task.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppTranslations.t('common.cancel', lang: lang)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppTranslations.t('common.delete', lang: lang)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(diaryTasksRepoProvider).deleteTask(task.id);
      _loadTasks();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final items = _viewMode == 'timeline' ? _timelineTasks : _filteredTasks;
    final visibleItems = _viewMode == 'timeline' ? _timelineTasks : _visibleTasks;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Header Row (matching Tasks.tsx lines 361-392)
            _buildHeader(lang),

            const SizedBox(height: 16),

            DesktopOverviewCard(
              title: AppTranslations.pick(
                lang,
                en: 'Diary Overview',
                mr: 'दैनंदिनी आढावा',
                hi: 'डायरी अवलोकन',
              ),
              count: items.length,
              lang: lang,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 2. Filters Grid (matching Tasks.tsx lines 395-468)
                  _buildFilterBar(lang),

                  const SizedBox(height: 16),

                  // 3. View Mode & Date Navigator Bar (matching Tasks.tsx lines 471-525)
                  _buildViewModeBar(lang),

                  const SizedBox(height: 20),

                  // 4. Content Area
                  if (_loading)
                    _buildLoadingGrid()
                  else if (items.isEmpty)
                    _buildEmptyState(lang)
                  else if (_viewMode == 'grid')
                    _build3x3TaskGrid(visibleItems, lang)
                  else if (_viewMode == 'timeline')
                    _buildTimelineView(items, lang)
                  else
                    _buildReportView(visibleItems, lang),

                  // 5. Pagination Load More Footer
                  if (!_loading && items.isNotEmpty && _viewMode != 'timeline')
                    AppLoadMoreFooter(
                      currentCount: visibleItems.length,
                      totalCount: items.length,
                      pageSize: 20,
                      onLoadMore: () {
                        setState(() => _displayedLimit += 20);
                      },
                      label: lang == 'mr' ? 'कामे' : (lang == 'hi' ? 'कार्य' : 'tasks'),
                      isMarathi: lang == 'mr',
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- Header Row ---
  Widget _buildHeader(String lang) {
    final title = AppTranslations.getNavTitle('diary', lang);
    final subtitle = AppTranslations.t('tasks.subtitle', lang: lang);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.check_box_outlined, size: 26, color: Color(0xFF0369A1)),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
            ),
          ],
        ),

        // Actions: Download Report + Scan Doc + New Task
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: () {
                DiaryReportGenerator.generateAndPrintTasksReport(
                  context: context,
                  tasks: _filteredTasks,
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
            const SizedBox(width: 8),

            OutlinedButton.icon(
              onPressed: () {},
              icon: const Icon(Icons.document_scanner_outlined, size: 16, color: Color(0xFF475569)),
              label: Text(
                AppTranslations.t('tasks.scan_doc', lang: lang),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFFE2E8F0)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: _openNewTaskDialog,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.add, size: 16, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(
                    AppTranslations.t('tasks.new_task', lang: lang),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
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

  // --- Filter Bar (12-column layout matching Tasks.tsx lines 395-468) ---
  Widget _buildFilterBar(String lang) {
    final searchHint = lang == 'mr'
        ? 'कार्ये, वर्णन, कर्मचाऱ्यांनुसार शोधा...'
        : (lang == 'hi' ? 'कार्य, विवरण, कर्मचारियों द्वारा खोजें...' : 'Search tasks by title, description, staff...');
    final allAreasLabel = lang == 'mr' ? 'सर्व भाग' : (lang == 'hi' ? 'सभी क्षेत्र' : 'All Areas');
    final allDatesLabel = lang == 'mr' ? 'सर्व तारखा' : (lang == 'hi' ? 'सभी तिथियां' : 'All Dates');

    return Row(
      children: [
        // Main Search (6 cols)
        Expanded(
          flex: 6,
          child: TextField(
            onChanged: (v) => setState(() {
              _searchQuery = v;
              _displayedLimit = 20;
            }),
            decoration: InputDecoration(
              hintText: searchHint,
              hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
              prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF94A3B8)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),

        // Area Dropdown (3 cols)
        Expanded(
          flex: 3,
          child: AppDropdown<String>(
            value: _selectedArea,
            height: 42,
            prefixIcon: const Icon(Icons.location_on_outlined, size: 18, color: Color(0xFF94A3B8)),
            backgroundColor: Colors.white,
            borderColor: const Color(0xFFE2E8F0),
            items: _uniqueAreas.map((area) {
              return DropdownMenuItem(
                value: area,
                child: Text(
                  area == 'All' ? allAreasLabel : AppTranslations.getAreaName(area, lang),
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
        const SizedBox(width: 12),

        // Date Dropdown (3 cols matching Tasks.tsx:441)
        Expanded(
          flex: 3,
          child: AppDropdown<String>(
            value: _selectedDateFilter,
            height: 42,
            prefixIcon: const Icon(Icons.calendar_today_outlined, size: 16, color: Color(0xFF94A3B8)),
            backgroundColor: Colors.white,
            borderColor: const Color(0xFFE2E8F0),
            items: _uniqueDates.map((date) {
              String label;
              if (date == 'All') {
                label = allDatesLabel;
              } else {
                final parsed = DateTime.tryParse(date);
                label = parsed != null
                    ? AppTranslations.formatDate(parsed, lang, pattern: 'MMM d, yyyy')
                    : AppTranslations.formatDigits(date, lang);
              }
              return DropdownMenuItem(
                value: date,
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList(),
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  _selectedDateFilter = val;
                  _displayedLimit = 20;
                });
              }
            },
          ),
        ),
      ],
    );
  }

  // --- View Mode & Date Navigator Bar (matching Tasks.tsx lines 471-525) ---
  Widget _buildViewModeBar(String lang) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // View Toggles: Timeline | Grid | Report
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                _buildViewToggleButton(
                  icon: Icons.schedule_rounded,
                  label: lang == 'mr' ? 'टाइमलाइन' : (lang == 'hi' ? 'समयरेखा' : 'Timeline'),
                  isActive: _viewMode == 'timeline',
                  onTap: () => setState(() => _viewMode = 'timeline'),
                ),
                _buildViewToggleButton(
                  icon: Icons.grid_view_rounded,
                  label: AppTranslations.t('common.grid', lang: lang),
                  isActive: _viewMode == 'grid',
                  onTap: () => setState(() => _viewMode = 'grid'),
                ),
                _buildViewToggleButton(
                  icon: Icons.table_rows_rounded,
                  label: lang == 'mr' ? 'तक्ता' : (lang == 'hi' ? 'तालिका' : 'Table'),
                  isActive: _viewMode == 'table',
                  onTap: () => setState(() => _viewMode = 'table'),
                ),
              ],
            ),
          ),

          // Date Navigator (When Timeline view is active)
          if (_viewMode == 'timeline') ...[
            Row(
              children: [
                InkWell(
                  onTap: () => setState(() => _selectedDate = DateTime.now()),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _isToday(_selectedDate) ? const Color(0xFFE0F2FE) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      lang == 'mr' ? 'आज' : (lang == 'hi' ? 'आज' : 'TODAY'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _isToday(_selectedDate) ? const Color(0xFF0369A1) : const Color(0xFF64748B),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left_rounded, size: 20),
                        onPressed: () => _changeDate(-1),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          children: [
                            const Icon(Icons.calendar_today_rounded, size: 14, color: Color(0xFF0284C7)),
                            const SizedBox(width: 6),
                            Text(
                              AppTranslations.formatDate(_selectedDate, lang, pattern: 'MMM d, yyyy'),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_right_rounded, size: 20),
                        onPressed: () => _changeDate(1),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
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
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
            Icon(icon, size: 15, color: isActive ? const Color(0xFF0369A1) : const Color(0xFF64748B)),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                color: isActive ? const Color(0xFF0369A1) : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- Adaptive Card Grid View ---
  Widget _build3x3TaskGrid(List<DiaryTaskModel> items, String lang) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = DesktopResponsive.adaptiveGridColumns(
          constraints.maxWidth,
          targetCardWidth: 280,
          spacing: 16,
          minColumns: 2,
          maxColumns: 7,
        );
        final cardHeight = DesktopResponsive.adaptiveCardExtent(
          constraints.maxWidth,
          columns: crossAxisCount,
          spacing: 16,
          targetAspectRatio: 1.35,
          minHeight: 220,
          maxHeight: 265,
        );

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            mainAxisExtent: cardHeight,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final task = items[index];
            return _buildTaskCard(task, lang);
          },
        );
      },
    );
  }

  String _formatTaskDate(DiaryTaskModel task, String lang) {
    if (task.dueDate == null) return '-';
    return AppTranslations.formatDate(task.dueDate!, lang, pattern: 'MMM d, yyyy');
  }

  String _formatTaskTime(DiaryTaskModel task, String lang) {
    final raw = task.dueTime;
    if (raw == null || raw.trim().isEmpty) return '';
    final clean = AppTranslations.normalizeAsciiDigits(raw.trim());
    final parts = clean.split(':');
    if (parts.length >= 2) {
      final h = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1].replaceAll(RegExp(r'[^0-9]'), ''));
      if (h != null && m != null && h >= 0 && h <= 23 && m >= 0 && m <= 59) {
        return AppTranslations.formatTime(DateTime(2026, 1, 1, h, m), lang);
      }
    }
    return AppTranslations.formatDigits(task.formattedTime, lang);
  }

  Widget _buildLocalizedLocationText(
    String raw,
    String lang, {
    TextStyle? style,
    TextOverflow? overflow,
  }) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == '-') {
      return Text(raw, style: style, overflow: overflow);
    }
    final mapped = AppTranslations.getAreaName(trimmed, lang);
    final changed = mapped.trim().toLowerCase() != trimmed.toLowerCase() &&
        mapped != AppTranslations.formatDigits(trimmed, lang);
    if (changed || (lang == 'en' && !DynamicTranslationService.containsDevanagari(trimmed))) {
      return Text(mapped, style: style, overflow: overflow);
    }
    return AppTranslatedText(
      trimmed,
      targetLanguage: lang,
      style: style,
      overflow: overflow,
    );
  }

  Widget _buildTaskCard(DiaryTaskModel task, String lang) {
    final isDone = task.isCompleted;
    final dateLabel = _formatTaskDate(task, lang);
    final timeLabel = _formatTaskTime(task, lang);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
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
          // Header: Title & Status badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppTranslatedText(
                  task.title,
                  targetLanguage: lang,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: isDone ? const Color(0xFF94A3B8) : const Color(0xFF0F172A),
                    decoration: isDone ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () async {
                  await ref.read(diaryTasksRepoProvider).toggleStatus(task.id, isDone);
                  _loadTasks();
                },
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isDone ? const Color(0xFFE0F2FE) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: isDone ? const Color(0xFFBAE6FD) : const Color(0xFFCBD5E1)),
                  ),
                  child: Text(
                    isDone ? AppTranslations.getStatus('completed', lang) : AppTranslations.getStatus('pending', lang),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: isDone ? const Color(0xFF0284C7) : const Color(0xFF475569),
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 6),

          // Description
          if (task.description != null && task.description!.isNotEmpty) ...[
            Expanded(
              child: AppTranslatedText(
                task.description!,
                targetLanguage: lang,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.35),
              ),
            ),
          ] else ...[
            const Spacer(),
          ],

          const SizedBox(height: 8),

          // Priority badge
          _buildPriorityBadge(task.priority, lang),

          const SizedBox(height: 8),

          // Date / Time info
          if (task.dueDate != null || (task.dueTime != null && task.dueTime!.isNotEmpty)) ...[
            Row(
              children: [
                const Icon(Icons.calendar_today_rounded, size: 12, color: Color(0xFF94A3B8)),
                const SizedBox(width: 5),
                Text(
                  '$dateLabel${timeLabel.isNotEmpty ? ' • $timeLabel' : ''}',
                  style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                ),
              ],
            ),
            const SizedBox(height: 4),
          ],

          // Location / Office info & Edit/Delete actions
          Row(
            children: [
              Expanded(
                child: ((task.address != null && task.address!.trim().isNotEmpty) ||
                        (task.officeName != null && task.officeName!.trim().isNotEmpty))
                    ? Row(
                        children: [
                          const Icon(Icons.location_on_outlined, size: 13, color: Color(0xFF94A3B8)),
                          const SizedBox(width: 4),
                          Expanded(
                            child: _buildLocalizedLocationText(
                              task.officeName?.trim().isNotEmpty == true
                                  ? task.officeName!
                                  : (task.address ?? ''),
                              lang,
                              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
              InkWell(
                onTap: () => _openNewTaskDialog(existingTask: task),
                borderRadius: BorderRadius.circular(6),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.edit_outlined, size: 16, color: Color(0xFF64748B)),
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                onTap: () => _confirmDeleteTask(task, lang),
                borderRadius: BorderRadius.circular(6),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.delete_outline_rounded, size: 16, color: Color(0xFFDC2626)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPriorityBadge(String priority, String lang) {
    Color bg = const Color(0xFFF1F5F9);
    Color fg = const Color(0xFF475569);
    final pLower = priority.toLowerCase();
    if (pLower == 'high') {
      bg = const Color(0xFFE2E8F0);
        fg = const Color(0xFF1E293B);
    } else if (pLower == 'low') {
      bg = const Color(0xFFE0F2FE);
      fg = const Color(0xFF0284C7);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
      child: Text(
        AppTranslations.getPriority(priority, lang),
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }

  // --- Timeline View (matching Tasks.tsx lines 746-820) ---
  Widget _buildTimelineView(List<DiaryTaskModel> items, String lang) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 20),
        itemBuilder: (context, index) {
          final task = items[index];
          final timeStr = _formatTaskTime(task, lang);
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Time label
              SizedBox(
                width: 90,
                child: Text(
                  timeStr.isNotEmpty ? timeStr : AppTranslations.pick(lang, en: 'Anytime', mr: 'कधीही', hi: 'कभी भी'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF0284C7)),
                ),
              ),
              const SizedBox(width: 12),
              // Dot & Line
              Column(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: task.isCompleted ? const Color(0xFF0284C7) : const Color(0xFF0284C7),
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 16),
              // Card Details
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppTranslatedText(
                        task.title,
                        targetLanguage: lang,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                      ),
                      if (task.description != null && task.description!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        AppTranslatedText(
                          task.description!,
                          targetLanguage: lang,
                          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // --- Report View (matching Tasks.tsx lines 663-740) ---
  Widget _buildReportView(List<DiaryTaskModel> items, String lang) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: DesktopFullWidthTable(
        child: DataTable(
          dataRowMinHeight: 56,
          dataRowMaxHeight: double.infinity,
          columns: [
            DataColumn(label: Text(AppTranslations.getReportColumn('title', lang), style: const TextStyle(fontWeight: FontWeight.w700))),
            DataColumn(label: Text(AppTranslations.getReportColumn('priority', lang), style: const TextStyle(fontWeight: FontWeight.w700))),
            DataColumn(label: Text(AppTranslations.getReportColumn('status', lang), style: const TextStyle(fontWeight: FontWeight.w700))),
            DataColumn(label: Text(AppTranslations.getReportColumn('due_date', lang), style: const TextStyle(fontWeight: FontWeight.w700))),
            DataColumn(label: Text(AppTranslations.getReportColumn('location_area', lang), style: const TextStyle(fontWeight: FontWeight.w700))),
          ],
          rows: items.map((task) {
            final locRaw = task.address ?? task.officeName ?? '-';
            return DataRow(
              cells: [
                DataCell(
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 280),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: AppTranslatedText(
                        task.title,
                        targetLanguage: lang,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
                DataCell(_buildPriorityBadge(task.priority, lang)),
                DataCell(Text(AppTranslations.getStatus(task.status, lang))),
                DataCell(Text(_formatTaskDate(task, lang))),
                DataCell(
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 200),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: _buildLocalizedLocationText(locRaw, lang),
                    ),
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildLoadingGrid() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 60),
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    );
  }

  Widget _buildEmptyState(String lang) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 60),
      alignment: Alignment.center,
      child: Column(
        children: [
          const Icon(Icons.inbox_outlined, size: 48, color: Color(0xFF94A3B8)),
          const SizedBox(height: 12),
          Text(
            AppTranslations.t('tasks.no_tasks', lang: lang),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
          ),
          const SizedBox(height: 4),
          Text(
            lang == 'mr' ? 'कृपया फिल्टर किंवा शोध निकष बदला' : (lang == 'hi' ? 'कृपया फ़िल्टर या खोज मानदंड बदलें' : 'Try adjusting your search criteria'),
            style: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
          ),
        ],
      ),
    );
  }
}
