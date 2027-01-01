import '../../../../core/theme/app_colors.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/form_draft_service.dart';
import '../../../../core/services/realtime_sync_service.dart';
import '../../../../core/services/translation_service.dart';
import '../../../providers/language_provider.dart';
import '../../../providers/tenant_provider.dart';
import '../../common/desktop_modal_dialog.dart';
import '../../common/desktop_overview_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../data/models/survey_model.dart';
import '../../../../data/repositories/surveys_repository.dart';
import '../../../screens/surveys/survey_report_generator.dart';
import '../../../widgets/app_dropdown.dart';
import '../../../widgets/app_load_more_footer.dart';
import '../../../widgets/app_required_fields_dialog.dart';
import '../../../widgets/draft_status_banner.dart';

class DesktopSurveysView extends ConsumerStatefulWidget {
  const DesktopSurveysView({super.key});

  @override
  ConsumerState<DesktopSurveysView> createState() => _DesktopSurveysViewState();
}

class _DesktopSurveysViewState extends ConsumerState<DesktopSurveysView>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['surveys', 'survey_responses'];

  @override
  void onRealtimeSync() => _fetchSurveys(showLoading: false);
  bool _loading = true;
  List<SurveyModel> _surveys = [];
  String _searchTerm = '';
  String _areaFilter = 'All';
  List<String> _availableAreas = [];
  int _totalResponses = 0;
  int _displayedLimit = 20;

  List<SurveyModel> get _visibleSurveys =>
      _filteredSurveys.take(_displayedLimit).toList();

  @override
  void initState() {
    super.initState();
    _fetchSurveys();
  }

  Future<void> _fetchSurveys({bool showLoading = true}) async {
    if (showLoading) setState(() => _loading = true);
    try {
      final repo = ref.read(surveysRepoProvider);
      final list = await repo.getSurveys();
      final stats = await repo.getStats();

      if (mounted) {
        final areas = list.map((s) => s.area ?? '').where((a) => a.isNotEmpty).toSet().toList();
        setState(() {
          _surveys = list;
          _availableAreas = ['All', ...areas];
          _totalResponses = stats['totalResponses'] ?? 0;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _surveys = [];
          _loading = false;
        });
      }
    }
  }

  List<SurveyModel> get _filteredSurveys {
    final q = AppTranslations.normalizeAsciiDigits(_searchTerm).toLowerCase().trim();
    return _surveys.where((s) {
      final matchesSearch = q.isEmpty ||
          AppTranslations.normalizeAsciiDigits(s.title).toLowerCase().contains(q) ||
          AppTranslations.normalizeAsciiDigits(s.description).toLowerCase().contains(q) ||
          AppTranslations.normalizeAsciiDigits(s.area ?? '').toLowerCase().contains(q);

      final matchesArea = _areaFilter == 'All' || (s.area ?? '').toLowerCase() == _areaFilter.toLowerCase();

      return matchesSearch && matchesArea;
    }).toList();
  }

  void _showAddSurveyModal({SurveyModel? item}) {
    final titleController = TextEditingController(text: item?.title ?? '');
    final descController = TextEditingController(text: item?.description ?? '');
    final areaController = TextEditingController(text: item?.area ?? '');
    final status = item?.status ?? 'Active';
    bool isSaving = false;

    final List<_DesktopSurveyQuestionDraft> draftQuestions = [];

    late FormDraftBinding draft;

    void attachDraftListeners(_DesktopSurveyQuestionDraft qDraft) {
      qDraft.textController.addListener(() => draft.notifyChanged());
      for (final optCtrl in qDraft.optionControllers) {
        optCtrl.addListener(() => draft.notifyChanged());
      }
    }

    void resetQuestionsToInitial() {
      for (final q in draftQuestions) {
        q.textController.dispose();
        for (final o in q.optionControllers) {
          o.dispose();
        }
      }
      draftQuestions.clear();
      if (item != null && item.questions.isNotEmpty) {
        for (final q in item.questions) {
          final qDraft = _DesktopSurveyQuestionDraft(
            id: q.id,
            textController: TextEditingController(text: q.text),
            type: q.type,
            optionControllers: q.options
                .map((o) => TextEditingController(text: o))
                .toList(),
          );
          attachDraftListeners(qDraft);
          draftQuestions.add(qDraft);
        }
      } else {
        final qDraft = _DesktopSurveyQuestionDraft(
          id: 'q_${DateTime.now().millisecondsSinceEpoch}',
          textController: TextEditingController(),
          type: SurveyQuestionType.mcq,
          optionControllers: [
            TextEditingController(text: 'Option 1'),
            TextEditingController(text: 'Option 2'),
            TextEditingController(text: 'Option 3'),
            TextEditingController(text: 'Option 4'),
          ],
        );
        attachDraftListeners(qDraft);
        draftQuestions.add(qDraft);
      }
    }

    String serializeDraftQuestions() {
      return draftQuestions
          .map((q) => '${q.type.name}::${q.textController.text}::${q.optionControllers.map((o) => o.text).join('|')}')
          .join(';;');
    }

    draft = FormDraftBinding(
      draftKey: item == null ? 'survey_form' : 'survey_edit_${item.id}',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'title': titleController,
        'desc': descController,
        'area': areaController,
      },
      extraValues: () => {
        'questions': draftQuestions
            .map((q) => {
                  'id': q.id,
                  'text': q.textController.text,
                  'type': q.type.name,
                  'options': q.optionControllers.map((c) => c.text).toList(),
                })
            .toList(),
      },
      restoreExtra: (data) {
        final rawQuestions = data['questions'];
        if (rawQuestions is List && rawQuestions.isNotEmpty) {
          for (final q in draftQuestions) {
            q.textController.dispose();
            for (final o in q.optionControllers) {
              o.dispose();
            }
          }
          draftQuestions.clear();
          for (int i = 0; i < rawQuestions.length; i++) {
            final qItem = rawQuestions[i];
            if (qItem is Map) {
              final typeName = qItem['type']?.toString() ?? 'mcq';
              final type = SurveyQuestionType.values.firstWhere(
                (t) => t.name == typeName,
                orElse: () => SurveyQuestionType.mcq,
              );
              final opts = (qItem['options'] is List)
                  ? (qItem['options'] as List)
                      .map((e) => TextEditingController(text: e.toString()))
                      .toList()
                  : <TextEditingController>[];
              final qDraft = _DesktopSurveyQuestionDraft(
                id: qItem['id']?.toString() ?? 'q_${i + 1}',
                textController: TextEditingController(text: qItem['text']?.toString() ?? ''),
                type: type,
                optionControllers: opts,
              );
              attachDraftListeners(qDraft);
              draftQuestions.add(qDraft);
            }
          }
        }
      },
      hasExtraChanges: () => false,
      resetExtra: resetQuestionsToInitial,
    );
    resetQuestionsToInitial();
    final initialSerializedQuestions = serializeDraftQuestions();
    final draftWithCompare = FormDraftBinding(
      draftKey: item == null ? 'survey_form' : 'survey_edit_${item.id}',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'title': titleController,
        'desc': descController,
        'area': areaController,
      },
      extraValues: () => {
        'questions': draftQuestions
            .map((q) => {
                  'id': q.id,
                  'text': q.textController.text,
                  'type': q.type.name,
                  'options': q.optionControllers.map((c) => c.text).toList(),
                })
            .toList(),
      },
      restoreExtra: (data) {
        final rawQuestions = data['questions'];
        if (rawQuestions is List && rawQuestions.isNotEmpty) {
          for (final q in draftQuestions) {
            q.textController.dispose();
            for (final o in q.optionControllers) {
              o.dispose();
            }
          }
          draftQuestions.clear();
          for (int i = 0; i < rawQuestions.length; i++) {
            final qItem = rawQuestions[i];
            if (qItem is Map) {
              final typeName = qItem['type']?.toString() ?? 'mcq';
              final type = SurveyQuestionType.values.firstWhere(
                (t) => t.name == typeName,
                orElse: () => SurveyQuestionType.mcq,
              );
              final opts = (qItem['options'] is List)
                  ? (qItem['options'] as List)
                      .map((e) => TextEditingController(text: e.toString()))
                      .toList()
                  : <TextEditingController>[];
              final qDraft = _DesktopSurveyQuestionDraft(
                id: qItem['id']?.toString() ?? 'q_${i + 1}',
                textController: TextEditingController(text: qItem['text']?.toString() ?? ''),
                type: type,
                optionControllers: opts,
              );
              for (final optCtrl in qDraft.optionControllers) {
                optCtrl.addListener(() => draft.notifyChanged());
              }
              qDraft.textController.addListener(() => draft.notifyChanged());
              draftQuestions.add(qDraft);
            }
          }
        }
      },
      hasExtraChanges: () => serializeDraftQuestions() != initialSerializedQuestions,
      resetExtra: resetQuestionsToInitial,
    );
    draft = draftWithCompare;
    draft.attachAndRestore();
    var modalAlive = true;

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => ValueListenableBuilder<String>(
        valueListenable: appLanguageValueNotifier,
        builder: (ctx, lang, _) => StatefulBuilder(
          builder: (ctx, setModalState) {
            draft.onChanged = () {
              if (modalAlive && ctx.mounted) setModalState(() {});
            };
            return DesktopModalDialog(
              title: item == null
                  ? AppTranslations.pick(
                      lang,
                      en: 'Create New Survey',
                      mr: 'नवीन सर्व्हे तयार करा',
                      hi: 'नया सर्वेक्षण बनाएं',
                    )
                  : AppTranslations.pick(
                      lang,
                      en: 'Edit Survey',
                      mr: 'सर्व्हे संपादित करा',
                      hi: 'सर्वेक्षण संपादित करें',
                    ),
              subtitle: AppTranslations.pick(
                lang,
                en: 'Design opinion polls and ward feedback questionnaires',
                mr: 'जनमत चाचणी आणि प्रभाग अभिप्राय प्रश्नावली तयार करा',
                hi: 'जनमत सर्वेक्षण और वार्ड प्रतिक्रिया प्रश्नावली तैयार करें',
              ),
              icon: Icons.poll_rounded,
              width: 660,
              onClose: () => Navigator.pop(ctx),
              actions: [
                DesktopModalDialog.cancelButton(ctx),
                const SizedBox(width: 12),
                DesktopModalDialog.primaryButton(
                  text: isSaving
                      ? AppTranslations.pick(lang, en: 'Saving...', mr: 'जतन होत आहे...', hi: 'सहेजा जा रहा है...')
                      : item == null
                          ? AppTranslations.pick(
                              lang,
                              en: 'Create Survey',
                              mr: 'सर्व्हे तयार करा',
                              hi: 'सर्वेक्षण बनाएं',
                            )
                          : AppTranslations.pick(
                              lang,
                              en: 'Update Survey',
                              mr: 'सर्व्हे अपडेट करा',
                              hi: 'सर्वेक्षण अपडेट करें',
                            ),
                  onPressed: isSaving
                      ? () {}
                      : () async {
                          final title = titleController.text.trim();
                          final checks = <RequiredFieldCheck>[
                            RequiredFieldCheck(
                              AppTranslations.pick(lang, en: 'Survey Title', mr: 'सर्व्हेचे शीर्षक', hi: 'सर्वेक्षण शीर्षक'),
                              title.isEmpty,
                            ),
                            RequiredFieldCheck(
                              AppTranslations.pick(lang, en: 'Questions (At least 1)', mr: 'प्रश्न (किमान १)', hi: 'प्रश्न (कम से कम १)'),
                              draftQuestions.isEmpty,
                            ),
                          ];
                          for (int i = 0; i < draftQuestions.length; i++) {
                            if (draftQuestions[i].textController.text.trim().isEmpty) {
                              checks.add(
                                RequiredFieldCheck(
                                  AppTranslations.pick(
                                    lang,
                                    en: 'Question ${i + 1}',
                                    mr: 'प्रश्न ${AppTranslations.formatDigits(i + 1, lang)}',
                                    hi: 'प्रश्न ${AppTranslations.formatDigits(i + 1, lang)}',
                                  ),
                                  true,
                                ),
                              );
                            }
                          }
                          final ok = await validateAndShowRequiredPopup(
                            ctx,
                            lang: lang,
                            fields: checks,
                          );
                          if (!ok) return;

                          final questions = <SurveyQuestionModel>[];
                          for (int i = 0; i < draftQuestions.length; i++) {
                            final qDraft = draftQuestions[i];
                            final qText = qDraft.textController.text.trim();
                            final opts = qDraft.type == SurveyQuestionType.mcq
                                ? qDraft.optionControllers
                                    .map((c) => c.text.trim())
                                    .where((o) => o.isNotEmpty)
                                    .toList()
                                : <String>[];
                            questions.add(
                              SurveyQuestionModel(
                                id: qDraft.id.isNotEmpty ? qDraft.id : 'q_${i + 1}',
                                text: qText,
                                type: qDraft.type,
                                options: opts,
                              ),
                            );
                          }

                          setModalState(() => isSaving = true);
                          try {
                            final newSurvey = SurveyModel(
                              id: item?.id ?? '',
                              title: title,
                              description: descController.text.trim(),
                              area: areaController.text.trim(),
                              targetSampleSize: item?.targetSampleSize ?? 100,
                              status: status,
                              questions: questions,
                              createdAt: item?.createdAt ?? DateTime.now(),
                            );

                            final repo = ref.read(surveysRepoProvider);
                            if (item == null) {
                              await repo.addSurvey(newSurvey);
                            } else {
                              await repo.updateSurvey(newSurvey);
                            }
                            await draft.markSubmitted();
                            if (ctx.mounted) Navigator.pop(ctx);
                            await _fetchSurveys();
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    item == null
                                        ? AppTranslations.pick(
                                            lang,
                                            en: 'Survey created successfully!',
                                            mr: 'सर्व्हे यशस्वीरित्या तयार झाला!',
                                            hi: 'सर्वेक्षण सफलतापूर्वक बनाया गया!',
                                          )
                                        : AppTranslations.pick(
                                            lang,
                                            en: 'Survey updated successfully!',
                                            mr: 'सर्व्हे माहिती अद्यतनित केली!',
                                            hi: 'सर्वेक्षण अपडेट किया गया!',
                                          ),
                                  ),
                                  backgroundColor: const Color(0xFF0284C7),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          } catch (e) {
                            if (ctx.mounted) setModalState(() => isSaving = false);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Failed to save survey: $e'),
                                  backgroundColor: const Color(0xFFDC2626),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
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
                  if (draft.hasDraft) const SizedBox(height: 12),
                  // 1. Survey Title *
                  Text(
                    AppTranslations.pick(
                      lang,
                      en: 'Survey Title *',
                      mr: 'सर्व्हेचे शीर्षक *',
                      hi: 'सर्वेक्षण शीर्षक *',
                    ),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: titleController,
                    decoration: InputDecoration(
                      hintText: AppTranslations.pick(
                        lang,
                        en: 'e.g. Sanitation & Water Supply Feedback...',
                        mr: 'उदा. स्वच्छता आणि पाणी पुरवठा अभिप्राय...',
                        hi: 'उदा. स्वच्छता एवं जल आपूर्ति प्रतिक्रिया...',
                      ),
                      hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                      focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10)), borderSide: BorderSide(color: AppColors.brand600, width: 1.5)),
                      fillColor: const Color(0xFFF8FAFC),
                      filled: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 2. Description (Optional)
                  Text(
                    AppTranslations.pick(
                      lang,
                      en: 'Description (Optional)',
                      mr: 'वर्णन (ऐच्छिक)',
                      hi: 'विवरण (वैकल्पिक)',
                    ),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: descController,
                    maxLines: 2,
                    decoration: InputDecoration(
                      hintText: AppTranslations.pick(
                        lang,
                        en: 'Objectives and instructions...',
                        mr: 'उद्दिष्टे आणि सूचना...',
                        hi: 'उद्देश्य और निर्देश...',
                      ),
                      hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                      focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10)), borderSide: BorderSide(color: AppColors.brand600, width: 1.5)),
                      fillColor: const Color(0xFFF8FAFC),
                      filled: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 3. Ward / Area (Optional)
                  Text(
                    AppTranslations.pick(
                      lang,
                      en: 'Ward / Area',
                      mr: 'प्रभाग / परिसर',
                      hi: 'वार्ड / क्षेत्र',
                    ),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: areaController,
                    decoration: InputDecoration(
                      hintText: AppTranslations.pick(
                        lang,
                        en: 'e.g. Ward 12, Shaniwar Peth',
                        mr: 'उदा. प्रभाग १२, शनिवार पेठ',
                        hi: 'उदा. वार्ड १२, शनिवार पेठ',
                      ),
                      hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.slate200)),
                      focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10)), borderSide: BorderSide(color: AppColors.brand600, width: 1.5)),
                      fillColor: const Color(0xFFF8FAFC),
                      filled: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 4. Questions Builder matching Web CreateSurvey.tsx
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${AppTranslations.pick(lang, en: 'Questions', mr: 'प्रश्न', hi: 'प्रश्न')} (${AppTranslations.formatDigits(draftQuestions.length, lang)}) *',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          setModalState(() {
                            final qDraft = _DesktopSurveyQuestionDraft(
                              id: 'q_${DateTime.now().millisecondsSinceEpoch}_${draftQuestions.length + 1}',
                              textController: TextEditingController(),
                              type: SurveyQuestionType.mcq,
                              optionControllers: [
                                TextEditingController(text: 'Option 1'),
                                TextEditingController(text: 'Option 2'),
                                TextEditingController(text: 'Option 3'),
                                TextEditingController(text: 'Option 4'),
                              ],
                            );
                            attachDraftListeners(qDraft);
                            draftQuestions.add(qDraft);
                          });
                          draft.notifyChanged();
                        },
                        icon: const Icon(Icons.add_circle_outline, size: 16, color: Color(0xFF0284C7)),
                        label: Text(
                          AppTranslations.pick(lang, en: 'Add Question', mr: 'प्रश्न जोडा', hi: 'प्रश्न जोड़ें'),
                          style: const TextStyle(color: Color(0xFF0284C7), fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  ...draftQuestions.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final qDraft = entry.value;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 26,
                                height: 26,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFFCBD5E1)),
                                ),
                                child: Text(
                                  AppTranslations.formatDigits(idx + 1, lang),
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF0F172A)),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: qDraft.textController,
                                  decoration: InputDecoration(
                                    hintText: AppTranslations.pick(lang, en: 'Enter question...', mr: 'प्रश्न प्रविष्ट करा...', hi: 'प्रश्न दर्ज करें...'),
                                    hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                                    fillColor: Colors.white,
                                    filled: true,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: AppColors.slate200)),
                                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: AppColors.slate200)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              SizedBox(
                                width: 150,
                                child: AppDropdown<SurveyQuestionType>(
                                  value: qDraft.type,
                                  height: 40,
                                  backgroundColor: Colors.white,
                                  borderColor: const Color(0xFFE2E8F0),
                                  items: [
                                    DropdownMenuItem(value: SurveyQuestionType.mcq, child: Text(AppTranslations.pick(lang, en: 'MCQ', mr: 'बहुपर्यायी (MCQ)', hi: 'MCQ'))),
                                    DropdownMenuItem(value: SurveyQuestionType.yesNo, child: Text(AppTranslations.pick(lang, en: 'Yes / No', mr: 'होय / नाही', hi: 'हाँ / नहीं'))),
                                    DropdownMenuItem(value: SurveyQuestionType.rating, child: Text(AppTranslations.pick(lang, en: 'Rating', mr: 'रेटिंग', hi: 'रेटिंग'))),
                                  ],
                                  onChanged: (val) {
                                    if (val != null) {
                                      setModalState(() {
                                        qDraft.type = val;
                                        if (val == SurveyQuestionType.mcq && qDraft.optionControllers.isEmpty) {
                                          final defaults = [
                                            TextEditingController(text: 'Option 1'),
                                            TextEditingController(text: 'Option 2'),
                                            TextEditingController(text: 'Option 3'),
                                            TextEditingController(text: 'Option 4'),
                                          ];
                                          for (final optCtrl in defaults) {
                                            optCtrl.addListener(() => draft.notifyChanged());
                                          }
                                          qDraft.optionControllers.addAll(defaults);
                                        }
                                      });
                                      draft.notifyChanged();
                                    }
                                  },
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 18, color: Color(0xFFDC2626)),
                                tooltip: AppTranslations.pick(lang, en: 'Delete Question', mr: 'प्रश्न हटवा', hi: 'प्रश्न हटाएं'),
                                onPressed: () {
                                  if (draftQuestions.length <= 1) return;
                                  setModalState(() => draftQuestions.removeAt(idx));
                                  draft.notifyChanged();
                                },
                              ),
                            ],
                          ),
                          if (qDraft.type == SurveyQuestionType.mcq) ...[
                            const SizedBox(height: 10),
                            Padding(
                              padding: const EdgeInsets.only(left: 36),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ...qDraft.optionControllers.asMap().entries.map((optEntry) {
                                    final optIdx = optEntry.key;
                                    final optCtrl = optEntry.value;
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: Row(
                                        children: [
                                          const Icon(Icons.radio_button_unchecked, size: 14, color: Color(0xFF94A3B8)),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: TextField(
                                              controller: optCtrl,
                                              decoration: InputDecoration(
                                                hintText: '${AppTranslations.pick(lang, en: 'Option', mr: 'पर्याय', hi: 'विकल्प')} ${optIdx + 1}',
                                                fillColor: Colors.white,
                                                filled: true,
                                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                                isDense: true,
                                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: AppColors.slate200)),
                                                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: AppColors.slate200)),
                                              ),
                                            ),
                                          ),
                                          if (qDraft.optionControllers.length > 2)
                                            IconButton(
                                              icon: const Icon(Icons.close, size: 15, color: Color(0xFF94A3B8)),
                                              onPressed: () {
                                                setModalState(() => qDraft.optionControllers.removeAt(optIdx));
                                                draft.notifyChanged();
                                              },
                                            ),
                                        ],
                                      ),
                                    );
                                  }),
                                  TextButton.icon(
                                    onPressed: () {
                                      setModalState(() {
                                        final newOpt = TextEditingController(
                                          text: 'Option ${qDraft.optionControllers.length + 1}',
                                        );
                                        newOpt.addListener(() => draft.notifyChanged());
                                        qDraft.optionControllers.add(newOpt);
                                      });
                                      draft.notifyChanged();
                                    },
                                    icon: const Icon(Icons.add, size: 14),
                                    label: Text(AppTranslations.pick(lang, en: 'Add Option', mr: 'पर्याय जोडा', hi: 'विकल्प जोड़ें'), style: const TextStyle(fontSize: 12)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  }),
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

  void _showDeleteConfirm(SurveyModel item) {
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => ValueListenableBuilder<String>(
        valueListenable: appLanguageValueNotifier,
        builder: (ctx, lang, _) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            AppTranslations.pick(
              lang,
              en: 'Delete Survey',
              mr: 'सर्व्हे हटवा',
              hi: 'सर्वेक्षण हटाएं',
            ),
          ),
          content: AppTranslatedText(
            item.title,
            targetLanguage: lang,
            builder: (ctx, translatedTitle) => Text(
              AppTranslations.pick(
                lang,
                en: 'Are you sure you want to delete "$translatedTitle"?',
                mr: 'तुम्हाला खात्री आहे की तुम्ही "$translatedTitle" हा सर्व्हे हटवू इच्छिता?',
                hi: 'क्या आप वाकई "$translatedTitle" सर्वेक्षण को हटाना चाहते हैं?',
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                AppTranslations.pick(lang, en: 'Cancel', mr: 'रद्द करा', hi: 'रद्द करें'),
              ),
            ),
            ElevatedButton(
              onPressed: () async {
                try {
                  final repo = ref.read(surveysRepoProvider);
                  await repo.deleteSurvey(item.id);
                  if (ctx.mounted) Navigator.pop(ctx);
                  await _fetchSurveys();
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Failed to delete survey: $e'),
                        backgroundColor: const Color(0xFFDC2626),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
              child: Text(
                AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'हटाएं'),
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(desktopLanguageProvider);
    final filtered = _filteredSurveys;
    final visible = _visibleSurveys;
    final activeCount = _surveys.where((s) => s.status == 'Active').length;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          _buildHeader(filtered.length, lang),
          const SizedBox(height: 20),

          // Stats Widgets Row
          _buildStatsRow(activeCount, lang),
          const SizedBox(height: 24),

          DesktopOverviewCard(
            title: AppTranslations.pick(
              lang,
              en: 'Surveys Overview',
              mr: 'सर्व्हे आढावा',
              hi: 'सर्वेक्षण अवलोकन',
            ),
            count: filtered.length,
            lang: lang,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Search and Filters Bar
                _buildFiltersBar(lang),
                const SizedBox(height: 24),

                // Content Grid
                if (_loading)
                  _buildLoadingGrid()
                else
                  _buildSurveyTable(visible, lang),

                if (!_loading && filtered.isNotEmpty)
                  AppLoadMoreFooter(
                    currentCount: visible.length,
                    totalCount: filtered.length,
                    pageSize: 20,
                    onLoadMore: () {
                      setState(() => _displayedLimit += 20);
                    },
                    label: AppTranslations.pick(
                      lang,
                      en: 'surveys',
                      mr: 'सर्व्हे',
                      hi: 'सर्वेक्षण',
                    ),
                    isMarathi: lang == 'mr',
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(int count, String lang) {
    final locCount = AppTranslations.formatDigits(count, lang);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.ballot_outlined, size: 26, color: Color(0xFF0369A1)),
                const SizedBox(width: 10),
                Text(
                  AppTranslations.getNavTitle('surveys', lang),
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF0F172A), letterSpacing: -0.5),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0F9FF),
                    borderRadius: BorderRadius.circular(100),
                    border: Border.all(color: const Color(0xFFBAE6FD)),
                  ),
                  child: Text(
                    AppTranslations.pick(
                      lang,
                      en: 'Total: $locCount',
                      mr: 'एकूण: $locCount',
                      hi: 'कुल: $locCount',
                    ),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0369A1)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              AppTranslations.pick(
                lang,
                en: 'Public opinion, citizen feedback, and ward issue sample surveys',
                mr: 'जनमत, नागरिक अभिप्राय आणि प्रभाग समस्या नमुना सर्वेक्षणे',
                hi: 'जनमत, नागरिक प्रतिक्रिया और वार्ड समस्या नमूना सर्वेक्षण',
              ),
              style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
            ),
          ],
        ),

        // Actions Row matching SurveyDashboard.tsx
        Row(
          children: [
            // Download Report
            OutlinedButton.icon(
              onPressed: () {
                SurveyReportGenerator.generateAndPrintReport(
                  context: context,
                  surveys: _filteredSurveys,
                  responseCounts: {for (var s in _filteredSurveys) s.id: s.targetSampleSize},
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

            // Add Survey Action
            ElevatedButton(
              onPressed: () => _showAddSurveyModal(),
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
                      en: 'Create Survey',
                      mr: 'सर्व्हे तयार करा',
                      hi: 'सर्वेक्षण बनाएं',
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

  Widget _buildStatsRow(int activeCount, String lang) {
    return Row(
      children: [
        Expanded(
          child: _buildMetricCard(
            AppTranslations.pick(
              lang,
              en: 'Total Surveys',
              mr: 'एकूण सर्व्हे',
              hi: 'कुल सर्वेक्षण',
            ),
            AppTranslations.formatDigits(_surveys.length, lang),
            Icons.assignment_outlined,
            const Color(0xFF0284C7),
            const Color(0xFFF0F9FF),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildMetricCard(
            AppTranslations.pick(
              lang,
              en: 'Active Polls',
              mr: 'सक्रिय सर्व्हे',
              hi: 'सक्रिय सर्वेक्षण',
            ),
            AppTranslations.formatDigits(activeCount, lang),
            Icons.check_circle_outline_rounded,
            const Color(0xFF0284C7),
            const Color(0xFFF0F9FF),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildMetricCard(
            AppTranslations.pick(
              lang,
              en: 'Responses',
              mr: 'प्रतिसाद',
              hi: 'प्रतिक्रियाएं',
            ),
            AppTranslations.formatDigits(_totalResponses, lang),
            Icons.record_voice_over_outlined,
            const Color(0xFF0284C7),
            const Color(0xFFF0F9FF),
          ),
        ),
      ],
    );
  }

  Widget _buildMetricCard(String title, String value, IconData icon, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [BoxShadow(color: Color(0x04000000), blurRadius: 4, offset: Offset(0, 1))],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text(value, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
            ],
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
            child: Icon(icon, color: color, size: 24),
          ),
        ],
      ),
    );
  }

  Widget _buildFiltersBar(String lang) {
    return Row(
      children: [
        // Main Search
        Expanded(
          flex: 3,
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
                hintText: AppTranslations.pick(
                  lang,
                  en: 'Search survey by title or topic...',
                  mr: 'शीर्षक किंवा विषयानुसार सर्व्हे शोधा...',
                  hi: 'शीर्षक या विषय के अनुसार सर्वेक्षण खोजें...',
                ),
                hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF94A3B8)),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),

        // Area Filter
        AppDropdown<String>(
          value: _areaFilter,
          height: 40,
          width: 180,
          prefixIcon: const Icon(Icons.location_on_outlined, size: 16, color: Color(0xFF94A3B8)),
          backgroundColor: Colors.white,
          borderColor: const Color(0xFFE2E8F0),
          items: _availableAreas.map((a) {
            return DropdownMenuItem(
              value: a,
              child: Text(
                a == 'All'
                    ? AppTranslations.pick(lang, en: 'All Areas', mr: 'सर्व भाग', hi: 'सभी क्षेत्र')
                    : AppTranslations.getAreaName(a, lang),
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() {
                _areaFilter = val;
                _displayedLimit = 20;
              });
            }
          },
        ),
      ],
    );
  }

  Widget _buildSurveyTable(List<SurveyModel> items, String lang) {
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
            const Icon(Icons.assignment_outlined, size: 48, color: Color(0xFFCBD5E1)),
            const SizedBox(height: 12),
            Text(
              AppTranslations.pick(
                lang,
                en: 'No surveys found',
                mr: 'कोणतेही सर्व्हे आढळले नाहीत',
                hi: 'कोई सर्वेक्षण नहीं मिला',
              ),
              style: const TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w500),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [BoxShadow(color: Color(0x05000000), blurRadius: 4, offset: Offset(0, 1))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: DesktopFullWidthTable(
          child: DataTable(
          headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
          dataRowMinHeight: 56,
          dataRowMaxHeight: double.infinity,
          columnSpacing: 24,
          horizontalMargin: 20,
          columns: [
            DataColumn(
              label: Text(
                AppTranslations.pick(
                  lang,
                  en: 'Survey & Area',
                  mr: 'सर्व्हे आणि परिसर',
                  hi: 'सर्वेक्षण और क्षेत्र',
                ),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)),
              ),
            ),
            DataColumn(
              label: Text(
                AppTranslations.pick(lang, en: 'Status', mr: 'स्थिती', hi: 'स्थिति'),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)),
              ),
            ),
            DataColumn(
              label: Text(
                AppTranslations.pick(lang, en: 'Questions', mr: 'प्रश्न', hi: 'प्रश्न'),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)),
              ),
            ),
            DataColumn(
              label: Text(
                AppTranslations.pick(
                  lang,
                  en: 'Date Launched',
                  mr: 'सुरू केल्याची तारीख',
                  hi: 'शुरू करने की तिथि',
                ),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)),
              ),
            ),
            DataColumn(
              label: Text(
                AppTranslations.pick(lang, en: 'Actions', mr: 'कृती', hi: 'कार्रवाई'),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)),
              ),
            ),
          ],
          rows: items.map((item) {
            final formattedDate = AppTranslations.formatDate(
              item.createdAt,
              lang,
              pattern: 'dd/MM/yyyy',
            );
            final isActive = item.status == 'Active';
            final qCount = AppTranslations.formatDigits(item.questions.length, lang);

            return DataRow(
              cells: [
                DataCell(
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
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
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A)),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (item.area != null && item.area!.isNotEmpty) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(color: const Color(0xFFF0F9FF), borderRadius: BorderRadius.circular(4)),
                                  child: AppTranslatedText(
                                    AppTranslations.getAreaName(item.area!, lang),
                                    targetLanguage: lang,
                                    style: const TextStyle(fontSize: 10, color: Color(0xFF0369A1), fontWeight: FontWeight.bold),
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],
                              Flexible(
                                child: AppTranslatedText(
                                  item.description,
                                  targetLanguage: lang,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B), height: 1.35),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                DataCell(
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isActive ? const Color(0xFFE0F2FE) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: Text(
                      AppTranslations.getStatus(item.status, lang),
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isActive ? const Color(0xFF0369A1) : const Color(0xFF64748B)),
                    ),
                  ),
                ),
                DataCell(
                  Text(
                    AppTranslations.pick(
                      lang,
                      en: '$qCount Questions',
                      mr: '$qCount प्रश्न',
                      hi: '$qCount प्रश्न',
                    ),
                    style: const TextStyle(fontSize: 12, color: Color(0xFF334155)),
                  ),
                ),
                DataCell(Text(formattedDate, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)))),
                DataCell(
                  Row(
                    children: [
                      ElevatedButton.icon(
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: AppTranslatedText(
                                item.title,
                                targetLanguage: lang,
                                builder: (ctx, translatedTitle) => Text(
                                  AppTranslations.pick(
                                    lang,
                                    en: 'Survey link generated for $translatedTitle',
                                    mr: '$translatedTitle साठी सर्व्हे लिंक तयार केली आहे',
                                    hi: '$translatedTitle के लिए सर्वेक्षण लिंक तैयार की गई है',
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.send_rounded, size: 12, color: Colors.white),
                        label: Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Share on WhatsApp',
                            mr: 'व्हॉट्सॲपवर शेअर करा',
                            hi: 'व्हाट्सएप पर शेयर करें',
                          ),
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                          elevation: 0,
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        tooltip: AppTranslations.pick(lang, en: 'Edit', mr: 'संपादित करा', hi: 'संपादित करें'),
                        onPressed: () => _showAddSurveyModal(item: item),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 16, color: Color(0xFFDC2626)),
                        tooltip: AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'हटाएं'),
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
      ),
    );
  }

  Widget _buildLoadingGrid() {
    return Container(
      height: 240,
      alignment: Alignment.center,
      child: const CircularProgressIndicator(strokeWidth: 2.5),
    );
  }
}

class _DesktopSurveyQuestionDraft {
  final String id;
  final TextEditingController textController;
  SurveyQuestionType type;
  final List<TextEditingController> optionControllers;

  _DesktopSurveyQuestionDraft({
    required this.id,
    required this.textController,
    required this.type,
    required this.optionControllers,
  });
}
