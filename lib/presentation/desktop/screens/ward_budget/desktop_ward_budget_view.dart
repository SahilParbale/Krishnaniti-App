import 'package:flutter/material.dart';
import 'package:nagarsevak_mobile/core/services/form_draft_service.dart';
import 'package:nagarsevak_mobile/presentation/providers/tenant_provider.dart';
import 'package:nagarsevak_mobile/presentation/widgets/draft_status_banner.dart';
import '../../../../core/services/ward_setup_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/realtime_sync_service.dart';
import '../../../../core/services/translation_service.dart';
import '../../../providers/language_provider.dart';
import '../../../../data/models/ward_budget_model.dart';
import '../../../../data/repositories/ward_budget_repository.dart';
import '../../common/desktop_modal_dialog.dart';
import '../../common/desktop_overview_card.dart';
import '../../common/desktop_responsive.dart';
import '../../../screens/ward_budget/ward_budget_report_generator.dart';
import '../../../widgets/app_dropdown.dart';
import '../../../widgets/app_load_more_footer.dart';
import '../../../widgets/app_required_fields_dialog.dart';

class DesktopWardBudgetView extends ConsumerStatefulWidget {
  const DesktopWardBudgetView({super.key});

  @override
  ConsumerState<DesktopWardBudgetView> createState() => _DesktopWardBudgetViewState();
}

class _DesktopWardBudgetViewState extends ConsumerState<DesktopWardBudgetView>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['ward_provisions'];

  @override
  void onRealtimeSync() => _loadBudgets(showLoading: false);
  String _year = '2024-2025';
  bool _loading = true;
  List<WardBudgetModel> _budgets = [];
  String _searchTerm = '';
  String _selectedArea = 'All';
  int _displayedLimit = 20;

  List<WardBudgetModel> get _visibleBudgets =>
      _filteredBudgets.take(_displayedLimit).toList();

  List<String> get _uniqueAreas {
    final areas = _budgets
        .map((b) => (b.area).trim())
        .where((a) => a.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return ['All', ...areas];
  }

  @override
  void initState() {
    super.initState();
    _loadBudgets();
  }

  Future<void> _loadBudgets({bool showLoading = true}) async {
    if (showLoading) setState(() => _loading = true);
    try {
      final repo = ref.read(wardBudgetRepoProvider);
      final data = await repo.getBudgets(year: _year);
      if (mounted) {
        setState(() {
          _budgets = data;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _budgets = [];
          _loading = false;
        });
      }
    }
  }

  double get _totalAllocated => _budgets.fold(0.0, (sum, b) => sum + b.totalAllocation);
  double get _totalUtilized => _budgets.fold(0.0, (sum, b) => sum + b.utilizedAmount);
  double get _totalRemaining => (_totalAllocated - _totalUtilized).clamp(0.0, double.infinity);
  double get _utilizationRate => _totalAllocated > 0 ? (_totalUtilized / _totalAllocated) * 100 : 0.0;

  String _formatCurrency(double amount, String lang) {
    final format = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
    return AppTranslations.formatDigits(format.format(amount), lang);
  }

  List<WardBudgetModel> get _filteredBudgets {
    final q = AppTranslations.normalizeAsciiDigits(_searchTerm.trim()).toLowerCase();
    return _budgets.where((b) {
      final matchesSearch = q.isEmpty ||
          AppTranslations.normalizeAsciiDigits(b.category).toLowerCase().contains(q) ||
          AppTranslations.normalizeAsciiDigits(b.area).toLowerCase().contains(q);

      final matchesArea = _selectedArea == 'All' ||
          b.area.toLowerCase().trim() == _selectedArea.toLowerCase().trim();

      return matchesSearch && matchesArea;
    }).toList();
  }

  void _showAddBudgetModal() {
    final catController = TextEditingController();
    final totalController = TextEditingController();
    final utilizedController = TextEditingController(text: '0');
    final areaController = TextEditingController();
    String selectedYear = (_year == '2024-2025' || _year == '2023-2024' || _year == '2022-2023') ? _year : '2024-2025';
    bool isSaving = false;

    final initialYear = selectedYear;
    final draft = FormDraftBinding(
      draftKey: 'ward_budget_form',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'cat': catController,
        'alloc': totalController,
        'util': utilizedController,
        'area': areaController,
      },
      extraValues: () => {'fy': selectedYear},
      restoreExtra: (extra) {
        if (extra['fy'] is String && extra['fy'].toString().isNotEmpty) {
          selectedYear = extra['fy'].toString();
        }
      },
      hasExtraChanges: () => selectedYear != initialYear,
      resetExtra: () => selectedYear = initialYear,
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
              return DesktopModalDialog(
                title: AppTranslations.t('budget.new_allocation_title', lang: lang),
                subtitle: AppTranslations.pick(
                  lang,
                  en: 'Sanction and track municipal budget allocations across ward sectors',
                  mr: 'प्रभाग क्षेत्रांमधील महापालिका बजेट वाटप मंजूर करा आणि ट्रॅक करा',
                  hi: 'वार्ड क्षेत्रों में नगर निगम बजट आवंटन स्वीकृत और ट्रैक करें',
                ),
                icon: Icons.account_balance_wallet_rounded,
                width: 540,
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
                            final category = catController.text.trim();
                            final alloc = double.tryParse(
                              AppTranslations.normalizeAsciiDigits(totalController.text.trim()),
                            );
                            final ok = await validateAndShowRequiredPopup(
                              ctx,
                              lang: lang,
                              fields: [
                                RequiredFieldCheck(
                                  AppTranslations.t('budget.category_head', lang: lang),
                                  category.isEmpty,
                                ),
                                RequiredFieldCheck(
                                  AppTranslations.t('budget.amount', lang: lang),
                                  alloc == null || alloc < 0,
                                ),
                              ],
                            );
                            if (!ok || alloc == null) return;

                            setModalState(() => isSaving = true);
                            try {
                              final newBudget = WardBudgetModel(
                                id: 'budget-${DateTime.now().millisecondsSinceEpoch}',
                                financialYear: selectedYear,
                                category: category,
                                totalAllocation: alloc,
                                utilizedAmount: double.tryParse(
                                      AppTranslations.normalizeAsciiDigits(utilizedController.text.trim()),
                                    ) ??
                                    0,
                                area: areaController.text.trim(),
                                status: 'Active',
                                createdAt: DateTime.now().toIso8601String(),
                                updatedAt: DateTime.now().toIso8601String(),
                              );

                              final repo = ref.read(wardBudgetRepoProvider);
                              await repo.addBudget(newBudget);
                              await draft.markSubmitted();
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      AppTranslations.pick(
                                        lang,
                                        en: 'Budget allocation added successfully',
                                        mr: 'बजेट तरतूद यशस्वीरित्या जोडली गेली',
                                        hi: 'बजट आवंटन सफलतापूर्वक जोड़ा गया',
                                      ),
                                    ),
                                    backgroundColor: const Color(0xFF0284C7),
                                  ),
                                );
                              }
                              _loadBudgets();
                            } catch (e) {
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Failed to add budget: $e'),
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
                    // 1. Financial Year (matching BudgetDashboard.tsx lines 408-419)
                    Text(
                      AppTranslations.t('budget.financial_year', lang: lang),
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
                        DropdownMenuItem(value: '2022-2023', child: Text('2022-2023')),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() => selectedYear = val);
                          draft.notifyChanged();
                        }
                      },
                    ),
                    const SizedBox(height: 14),

                    // 2. Category Head *
                    Text(
                      '${AppTranslations.t('budget.category_head', lang: lang)} *',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: catController,
                      decoration: desktopInputDecoration(
                        hintText: AppTranslations.t('budget.category_placeholder', lang: lang),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 3. Area / Location
                    Text(
                      AppTranslations.t('budget.area', lang: lang),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: areaController,
                      decoration: desktopInputDecoration(
                        hintText: AppTranslations.t('budget.area_placeholder', lang: lang),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 4. Budget Amount * & Initial Utilized Amount
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${AppTranslations.t('budget.amount', lang: lang)} *',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: totalController,
                                keyboardType: TextInputType.number,
                                decoration: desktopInputDecoration(
                                  hintText: '0',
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
                                AppTranslations.pick(
                                  lang,
                                  en: 'Initial utilized amount (₹)',
                                  mr: 'प्रारंभिक खर्च रक्कम (₹)',
                                  hi: 'प्रारंभिक उपयोग की गई राशि (₹)',
                                ),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: utilizedController,
                                keyboardType: TextInputType.number,
                                decoration: desktopInputDecoration(
                                  hintText: '0',
                                  prefixIcon: const Padding(
                                    padding: EdgeInsets.only(left: 14, right: 6),
                                    child: Text('₹ ', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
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

  void _showUpdateUtilizationModal(WardBudgetModel item) {
    final controller = TextEditingController(text: item.utilizedAmount.toInt().toString());
    bool isSaving = false;

    final utilDraft = FormDraftBinding(
      draftKey: 'ward_budget_util_${item.id}',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {'util': controller},
    );
    utilDraft.attachAndRestore();
    var utilAlive = true;

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => Consumer(
        builder: (ctx, modalRef, _) {
          final lang = modalRef.watch(desktopLanguageProvider);
          return StatefulBuilder(
            builder: (ctx, setModalState) {
              utilDraft.onChanged = () {
                if (utilAlive && ctx.mounted) setModalState(() {});
              };
              return DesktopModalDialog(
                title: AppTranslations.t('budget.update_utilization_title', lang: lang),
                subtitle: item.category,
                icon: Icons.edit_note_rounded,
                width: 480,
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
                            final val = double.tryParse(
                              AppTranslations.normalizeAsciiDigits(controller.text.trim()),
                            );
                            final ok = await validateAndShowRequiredPopup(
                              ctx,
                              lang: lang,
                              fields: [
                                RequiredFieldCheck(
                                  AppTranslations.t('budget.new_utilized', lang: lang),
                                  val == null || val < 0,
                                ),
                              ],
                            );
                            if (!ok || val == null) return;
                            setModalState(() => isSaving = true);
                            try {
                              final repo = ref.read(wardBudgetRepoProvider);
                              await repo.updateUtilization(item.id, val);
                              await utilDraft.markSubmitted();
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      AppTranslations.pick(
                                        lang,
                                        en: 'Utilization updated successfully',
                                        mr: 'खर्च यशस्वीरित्या अद्ययावत केला',
                                        hi: 'व्यय सफलतापूर्वक अपडेट किया गया',
                                      ),
                                    ),
                                    backgroundColor: const Color(0xFF0284C7),
                                  ),
                                );
                              }
                              _loadBudgets();
                            } catch (e) {
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Failed to update utilization: $e'),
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
                      visible: utilDraft.hasDraft,
                      lang: lang,
                      onClear: () => utilDraft.clearDraft(),
                    ),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppTranslations.t('budget.current_utilized', lang: lang).toUpperCase(),
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF64748B)),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _formatCurrency(item.utilizedAmount, lang),
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${AppTranslations.pick(lang, en: 'Total Sanctioned', mr: 'एकूण मंजूर', hi: 'कुल स्वीकृत')}: ${_formatCurrency(item.totalAllocation, lang)}',
                            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '${AppTranslations.t('budget.new_utilized', lang: lang)} *',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: controller,
                      keyboardType: TextInputType.number,
                      decoration: desktopInputDecoration(
                        hintText: AppTranslations.pick(
                          lang,
                          en: 'Enter new amount',
                          mr: 'नवीन रक्कम प्रविष्ट करा',
                          hi: 'नई राशि दर्ज करें',
                        ),
                        prefixIcon: const Padding(
                          padding: EdgeInsets.only(left: 14, right: 6),
                          child: Text('₹ ', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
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
      utilAlive = false;
      utilDraft.dispose();
    });
  }

  void _showDeleteConfirm(WardBudgetModel item) {
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => Consumer(
        builder: (ctx, modalRef, _) {
          final lang = modalRef.watch(desktopLanguageProvider);
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text(
              AppTranslations.pick(
                lang,
                en: 'Delete Budget Provision',
                mr: 'बजेट तरतूद हटवा',
                hi: 'बजेट प्रावधान हटाएं',
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppTranslations.pick(
                    lang,
                    en: 'Are you sure you want to delete this budget provision?',
                    mr: 'तुम्हाला ही बजेट तरतूद नक्की हटवायची आहे का?',
                    hi: 'क्या आप वाकई इस बजट प्रावधान को हटाना चाहते हैं?',
                  ),
                ),
                const SizedBox(height: 6),
                AppTranslatedText(
                  '"${item.category}"',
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
                  final repo = ref.read(wardBudgetRepoProvider);
                  await repo.deleteBudget(item.id);
                  if (ctx.mounted) Navigator.pop(ctx);
                  _loadBudgets();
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
    final filtered = _filteredBudgets;
    final visible = _visibleBudgets;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          _buildHeader(lang),
          const SizedBox(height: 24),

          // 4 Stat Cards
          _buildStatCards(lang),
          const SizedBox(height: 24),

          DesktopOverviewCard(
            title: AppTranslations.pick(
              lang,
              en: 'Ward Budget Overview',
              mr: 'प्रभाग निधी आढावा',
              hi: 'वार्ड बजट अवलोकन',
            ),
            count: filtered.length,
            lang: lang,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Filters Row
                _buildFilterRow(lang),
                const SizedBox(height: 24),

                // Content Table (matching web BudgetDashboard.tsx)
                if (_loading)
                  _buildLoadingGrid()
                else
                  _buildBudgetTable(visible, lang),

                if (!_loading && filtered.isNotEmpty)
                  AppLoadMoreFooter(
                    currentCount: visible.length,
                    totalCount: filtered.length,
                    pageSize: 20,
                    onLoadMore: () {
                      setState(() => _displayedLimit += 20);
                    },
                    label: AppTranslations.pick(lang, en: 'provisions', mr: 'तरतुदी', hi: 'प्रावधान'),
                    isMarathi: lang == 'mr',
                  ),
              ],
            ),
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
                  const Icon(Icons.account_balance_wallet_outlined, size: 26, color: Color(0xFF0369A1)),
                  const SizedBox(width: 10),
                  Text(
                    AppTranslations.getNavTitle('budget', lang),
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
                  en: 'Municipal budget allocation, expenditure and remaining fund tracking',
                  mr: 'प्रभाग विकास निधी वाटप, खर्च आणि शिल्लक निधी व्यवस्थापन',
                  hi: 'वार्ड विकास निधि आवंटन, व्यय और शेष निधि प्रबंधन',
                ),
                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),

        // Actions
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
                  _loadBudgets();
                }
              },
            ),
            const SizedBox(width: 12),

            // Download Report
            OutlinedButton.icon(
              onPressed: () {
                WardBudgetReportGenerator.generateAndPrintBudgetReport(
                  context: context,
                  budgets: _filteredBudgets,
                  year: _year,
                  areaFilter: _selectedArea,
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

            // Add Budget Allocation (ns-btn-primary matching BudgetDashboard.tsx)
            ElevatedButton(
              onPressed: _showAddBudgetModal,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.add, size: 16, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(
                    AppTranslations.pick(
                      lang,
                      en: 'Add Budget Provision',
                      mr: 'नवीन तरतूद जोडा',
                      hi: 'नई निधि जोड़ें',
                    ),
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

  Widget _buildStatCards(String lang) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth > 900
            ? 4
            : (constraints.maxWidth > 520 ? 2 : 1);

        return GridView(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            mainAxisExtent: 128,
          ),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            // Card 1: Total Allocated
            _statCard(
              title: AppTranslations.t('budget.allocated', lang: lang),
              value: _formatCurrency(_totalAllocated, lang),
              subtitle: AppTranslations.pick(lang, en: 'Ward No 12', mr: 'प्रभाग क्र. १२', hi: 'वार्ड नं. १२'),
              icon: Icons.account_balance_wallet_outlined,
              iconColor: const Color(0xFF0284C7),
              iconBgColor: const Color(0xFFF0F9FF),
            ),

            // Card 2: Total Utilized
            _statCard(
              title: AppTranslations.t('budget.utilized', lang: lang),
              value: _formatCurrency(_totalUtilized, lang),
              subtitle: AppTranslations.pick(
                lang,
                en: 'Ongoing and completed works',
                mr: 'प्रगतीपथावर आणि पूर्ण झालेली कामे',
                hi: 'जारी और पूर्ण हुए कार्य',
              ),
              icon: Icons.trending_up,
              iconColor: const Color(0xFF0284C7),
              iconBgColor: const Color(0xFFF0F9FF),
            ),

            // Card 3: Remaining Balance
            _statCard(
              title: AppTranslations.t('budget.remaining', lang: lang),
              value: _formatCurrency(_totalRemaining, lang),
              subtitle: AppTranslations.pick(
                lang,
                en: 'Available for planned works',
                mr: 'नियोजित कामांसाठी उपलब्ध',
                hi: 'योजनाबद्ध कार्यों के लिए उपलब्ध',
              ),
              icon: Icons.currency_rupee,
              iconColor: const Color(0xFF475569),
              iconBgColor: const Color(0xFFF8FAFC),
            ),

            // Card 4: Utilization Rate
            _statCard(
              title: AppTranslations.pick(lang, en: 'Utilization Rate', mr: 'वापर दर', hi: 'उपयोग दर'),
              value: AppTranslations.formatDigits('${_utilizationRate.toStringAsFixed(1)}%', lang),
              icon: Icons.pie_chart_outline,
              iconColor: const Color(0xFF0284C7),
              iconBgColor: const Color(0xFFE0F2FE),
              footer: ClipRRect(
                borderRadius: BorderRadius.circular(100),
                child: LinearProgressIndicator(
                  value: (_utilizationRate / 100).clamp(0.0, 1.0),
                  backgroundColor: const Color(0xFFF1F5F9),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    _utilizationRate >= 80
                        ? const Color(0xFF16A34A)
                        : (_utilizationRate >= 50 ? const Color(0xFFCA8A04) : const Color(0xFFDC2626)),
                  ),
                  minHeight: 6,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _statCard({
    required String title,
    required String value,
    String? subtitle,
    Widget? footer,
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [BoxShadow(color: Color(0x04000000), blurRadius: 4, offset: Offset(0, 1))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: iconBgColor, borderRadius: BorderRadius.circular(8)),
                child: Icon(icon, size: 16, color: iconColor),
              ),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F172A),
                letterSpacing: -0.6,
                height: 1.1,
              ),
            ),
          ),
          footer ??
              Text(
                subtitle ?? '',
                style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
        ],
      ),
    );
  }

  Widget _buildFilterRow(String lang) {
    return Row(
      children: [
        // Category Search (Col 8)
        Expanded(
          flex: 8,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: TextField(
              onChanged: (val) => setState(() {
                _searchTerm = val;
                _displayedLimit = 20;
              }),
              decoration: InputDecoration(
                hintText: AppTranslations.t('budget.search_placeholder', lang: lang),
                hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF94A3B8)),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),

        // Area Filter (Col 4)
        Expanded(
          flex: 4,
          child: AppDropdown<String>(
            value: _selectedArea,
            height: 44,
            prefixIcon: const Icon(Icons.location_on_outlined, size: 18, color: Color(0xFF94A3B8)),
            backgroundColor: Colors.white,
            borderColor: const Color(0xFFE2E8F0),
            items: {
              ..._uniqueAreas,
              ...ref.watch(wardSetupProvider).wardNumbers,
              ...ref.watch(wardSetupProvider).wardAreas,
            }.map((area) {
              final label = area == 'All'
                  ? AppTranslations.getAllAreas(lang)
                  : AppTranslations.getAreaName(area, lang);
              return DropdownMenuItem(
                value: area,
                child: Text(label, overflow: TextOverflow.ellipsis),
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
    );
  }

  Widget _buildBudgetTable(List<WardBudgetModel> items, String lang) {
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
            const Icon(Icons.account_balance_outlined, size: 48, color: Color(0xFFCBD5E1)),
            const SizedBox(height: 12),
            Text(
              AppTranslations.pick(
                lang,
                en: 'No budget allocations found',
                mr: 'कोणतीही तरतूद सापडली नाही',
                hi: 'कोई बजट आवंटन नहीं मिला',
              ),
              style: const TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w500),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: DesktopFullWidthTable(
          child: DataTable(
            headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
            columnSpacing: 24,
            horizontalMargin: 20,
            dataRowMinHeight: 64,
            dataRowMaxHeight: 72,
            columns: [
              DataColumn(
                label: Text(
                  AppTranslations.pick(lang, en: 'CATEGORY', mr: 'प्रकार / विभाग', hi: 'श्रेणी'),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF64748B)),
                ),
              ),
              DataColumn(
                label: Text(
                  AppTranslations.t('budget.allocated', lang: lang).toUpperCase(),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF64748B)),
                ),
              ),
              DataColumn(
                label: Text(
                  AppTranslations.t('budget.utilized', lang: lang).toUpperCase(),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF64748B)),
                ),
              ),
              DataColumn(
                label: Text(
                  AppTranslations.pick(lang, en: 'PROGRESS', mr: 'प्रगती', hi: 'प्रगति'),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF64748B)),
                ),
              ),
              DataColumn(
                label: Text(
                  AppTranslations.pick(lang, en: 'ACTIONS', mr: 'कृती', hi: 'कार्रवाई'),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF64748B)),
                ),
              ),
            ],
            rows: items.map((item) {
              final pct = item.utilizationPercentage;
              return DataRow(
                cells: [
                  DataCell(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AppTranslatedText(
                          item.category,
                          targetLanguage: lang,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                        ),
                        if (item.area.trim().isNotEmpty) ...[
                          const SizedBox(height: 2),
                          AppTranslatedText(
                            AppTranslations.getAreaName(item.area, lang),
                            targetLanguage: lang,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                          ),
                        ],
                      ],
                    ),
                  ),
                  DataCell(
                    Text(
                      _formatCurrency(item.totalAllocation, lang),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                    ),
                  ),
                  DataCell(
                    Text(
                      _formatCurrency(item.utilizedAmount, lang),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                    ),
                  ),
                  DataCell(
                    SizedBox(
                      width: 140,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(100),
                            child: LinearProgressIndicator(
                              value: (pct / 100).clamp(0.0, 1.0),
                              backgroundColor: const Color(0xFFE2E8F0),
                              valueColor: AlwaysStoppedAnimation<Color>(item.progressColor),
                              minHeight: 8,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            AppTranslations.formatDigits('${pct.toStringAsFixed(0)}%', lang),
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  DataCell(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => _showUpdateUtilizationModal(item),
                          icon: const Icon(Icons.edit_outlined, size: 14, color: Color(0xFF0284C7)),
                          label: Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Update Utilized',
                              mr: 'खर्च अद्ययावत करा',
                              hi: 'व्यय अपडेट करें',
                            ),
                            style: const TextStyle(fontSize: 12, color: Color(0xFF0284C7), fontWeight: FontWeight.w600),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFFBAE6FD)),
                            backgroundColor: const Color(0xFFF0F9FF),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, size: 18, color: Color(0xFFDC2626)),
                          onPressed: () => _showDeleteConfirm(item),
                          tooltip: AppTranslations.getCommon('delete', lang),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = DesktopResponsive.adaptiveGridColumns(
          constraints.maxWidth,
          targetCardWidth: 285,
          spacing: 20,
          minColumns: 2,
          maxColumns: 7,
        );
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 6,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 20,
            mainAxisSpacing: 20,
            mainAxisExtent: 260,
          ),
          itemBuilder: (_, __) => Container(
            decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(20)),
          ),
        );
      },
    );
  }
}
