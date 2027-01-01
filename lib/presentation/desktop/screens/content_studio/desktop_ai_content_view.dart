import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/form_draft_service.dart';
import '../../../../core/services/realtime_sync_service.dart';
import '../../../../core/services/translation_service.dart';
import '../../../../data/models/ai_content_model.dart';
import '../../../../data/repositories/ai_content_repository.dart';
import '../../../providers/language_provider.dart';
import '../../../providers/tenant_provider.dart';
import '../../../screens/content_studio/ai_content_report_generator.dart';
import '../../../widgets/app_dropdown.dart';
import '../../../widgets/app_load_more_footer.dart';
import '../../../widgets/app_required_fields_dialog.dart';
import '../../../widgets/draft_status_banner.dart';

class DesktopAiContentView extends ConsumerStatefulWidget {
  const DesktopAiContentView({super.key});

  @override
  ConsumerState<DesktopAiContentView> createState() => _DesktopAiContentViewState();
}

class _DesktopAiContentViewState extends ConsumerState<DesktopAiContentView>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['ai_history'];

  @override
  void onRealtimeSync() => _loadHistory(showLoading: false);

  final _topicController = TextEditingController();
  final _historySearchController = TextEditingController();

  AiContentType _contentType = AiContentType.speech;
  AiToneType _tone = AiToneType.enthusiastic;
  AiLanguageType _language = AiLanguageType.marathi;

  String _generatedContent = '';
  bool _isGenerating = false;
  bool _historyLoading = true;
  bool _copied = false;
  int _historyLimit = 10;

  List<AiContentHistoryItem> _history = [];
  late final FormDraftBinding _draft;

  @override
  void initState() {
    super.initState();
    _draft = FormDraftBinding(
      draftKey: 'ai_content_studio_form',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {'topic': _topicController},
      extraValues: () => {
        'type': _contentType.id,
        'tone': _tone.name,
        'language': _language.name,
      },
      restoreExtra: (data) {
        final tId = data['type']?.toString();
        if (tId != null) {
          _contentType = AiContentType.values.firstWhere((e) => e.id == tId, orElse: () => AiContentType.speech);
        }
        final toneName = data['tone']?.toString();
        if (toneName != null) {
          _tone = AiToneType.values.firstWhere((e) => e.name == toneName, orElse: () => AiToneType.enthusiastic);
        }
        final langName = data['language']?.toString();
        if (langName != null) {
          _language = AiLanguageType.values.firstWhere((e) => e.name == langName, orElse: () => AiLanguageType.marathi);
        }
      },
      hasExtraChanges: () =>
          _contentType != AiContentType.speech ||
          _tone != AiToneType.enthusiastic ||
          _language != AiLanguageType.marathi,
      resetExtra: () {
        _contentType = AiContentType.speech;
        _tone = AiToneType.enthusiastic;
        _language = AiLanguageType.marathi;
      },
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
    _draft.attachAndRestore();
    _loadHistory();
  }

  Future<void> _loadHistory({bool showLoading = true}) async {
    if (showLoading && mounted) setState(() => _historyLoading = true);
    try {
      final items = await ref.read(aiContentRepoProvider).getHistory();
      if (!mounted) return;
      setState(() {
        _history = items;
        _historyLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _historyLoading = false);
    }
  }

  @override
  void dispose() {
    _draft.dispose();
    _topicController.dispose();
    _historySearchController.dispose();
    super.dispose();
  }

  String _formatHistoryDate(DateTime dt, String lang) {
    return AppTranslations.formatDate(dt, lang, pattern: 'dd MMM yyyy');
  }

  Future<void> _generateContent() async {
    final topic = _topicController.text.trim();
    final lang = ref.read(desktopLanguageProvider);
    final ok = await validateAndShowRequiredPopup(
      context,
      lang: lang,
      fields: [
        RequiredFieldCheck(
          AppTranslations.pick(lang, en: 'Topic / Event Prompt', mr: 'विषय / इव्हेंट प्रॉम्ट', hi: 'विषय / इवेंट प्रॉम्प्ट'),
          topic.isEmpty,
        ),
      ],
    );
    if (!ok) return;

    setState(() => _isGenerating = true);
    try {
      final repo = ref.read(aiContentRepoProvider);
      final created = await repo.generateContent(
        topic: topic,
        type: _contentType,
        tone: _tone,
        language: _language,
      );
      final updatedHistory = await repo.getHistory();
      if (!mounted) return;
      await _draft.markSubmitted();
      setState(() {
        _generatedContent = created.generatedContent;
        _history = updatedHistory.isNotEmpty
            ? updatedHistory
            : [created, ..._history];
        _isGenerating = false;
        _copied = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppTranslations.pick(
              lang,
              en: 'Content generated & saved!',
              mr: 'मजकूर तयार करून जतन केला!',
              hi: 'कंटेंट तैयार कर सहेजा गया!',
            ),
          ),
          backgroundColor: const Color(0xFF0284C7),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isGenerating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppTranslations.pick(
              lang,
              en: 'Failed to generate content: $e',
              mr: 'मजकूर तयार करण्यात अयशस्वी: $e',
              hi: 'कंटेंट बनाने में विफल: $e',
            ),
          ),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  Future<void> _deleteHistoryItem(AiContentHistoryItem item, String lang) async {
    try {
      await ref.read(aiContentRepoProvider).deleteHistoryItem(item.id);
      await _loadHistory(showLoading: false);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppTranslations.pick(
              lang,
              en: 'Failed to delete draft: $e',
              mr: 'मसुदा हटवण्यात अयशस्वी: $e',
              hi: 'ड्राफ्ट हटाने में विफल: $e',
            ),
          ),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  void _copyToClipboard() {
    Clipboard.setData(ClipboardData(text: _generatedContent));
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  void _loadFromHistory(AiContentHistoryItem item) {
    setState(() {
      _topicController.text = item.title;
      _contentType = item.contentType;
      _tone = item.tone;
      _language = item.language;
      _generatedContent = item.generatedContent;
      _copied = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(desktopLanguageProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          _buildHeader(lang),
          const SizedBox(height: 24),

          // Main Dual-Pane Layout
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left Editor Section (65%)
              Expanded(
                flex: 65,
                child: Column(
                  children: [
                    _buildInputCard(lang),
                    if (_generatedContent.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      _buildOutputCard(lang),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 24),

              // Right History Section (35%)
              Expanded(
                flex: 35,
                child: _buildHistoryCard(lang),
              ),
            ],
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
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFBAE6FD)),
                ),
                child: const Icon(Icons.auto_awesome, size: 24, color: Color(0xFF0284C7)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.auto_awesome_rounded, size: 26, color: Color(0xFF0369A1)),
                        const SizedBox(width: 10),
                        Text(
                          AppTranslations.getNavTitle('ai_content', lang),
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF0F172A), letterSpacing: -0.5),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Draft speeches, social media posts, press releases and public notices with AI',
                        mr: 'AI च्या मदतीने भाषणे, सोशल मीडिया पोस्ट आणि पत्रे तयार करा',
                        hi: 'एआई की मदद से भाषण, सोशल मीडिया पोस्ट और पत्र तैयार करें',
                      ),
                      style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),

        // Download Report matching SalesProposalGenerator / Content Studio
        OutlinedButton.icon(
          onPressed: () {
            AiContentReportGenerator.generateDossier(
              context: context,
              items: _history,
              categoryFilter: _contentType.id,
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
      ],
    );
  }

  Widget _buildInputCard(String lang) {
    return Container(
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
            children: [
              const Icon(Icons.edit_note, size: 20, color: Color(0xFF0284C7)),
              const SizedBox(width: 8),
              Text(
                AppTranslations.pick(lang, en: 'Generate Content', mr: 'कंटेंट तयार करा', hi: 'कंटेंट बनाएं'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
              ),
            ],
          ),
          const SizedBox(height: 18),

          DraftStatusBanner(
            visible: _draft.hasDraft,
            lang: lang,
            onClear: () => _draft.clearDraft(),
          ),
          if (_draft.hasDraft) const SizedBox(height: 12),

          // Topic Textarea
          Text(
            AppTranslations.pick(lang, en: 'Topic / Event Prompt *', mr: 'विषय / इव्हेंट प्रॉम्ट *', hi: 'विषय / इवेंट प्रॉम्प्ट *'),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _topicController,
            maxLines: 4,
            decoration: InputDecoration(
              hintText: AppTranslations.pick(
                lang,
                en: 'e.g. Inauguration of Community Center & Library in Ward 12, Main Road concretization...',
                mr: 'उदा. प्रभाग १२ मध्ये समाज मंदिर आणि ग्रंथालय उद्घाटन...',
                hi: 'उदा. वार्ड १२ में सामुदायिक केंद्र एवं पुस्तकालय उद्घाटन...',
              ),
              hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
              contentPadding: const EdgeInsets.all(14),
            ),
          ),
          const SizedBox(height: 18),

          // Type & Tone Dropdowns
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppTranslations.pick(lang, en: 'Content Type', mr: 'कंटेंट प्रकार', hi: 'कंटेंट प्रकार'),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    AppDropdown<AiContentType>(
                      value: _contentType,
                      height: 44,
                      backgroundColor: Colors.white,
                      borderColor: const Color(0xFFE2E8F0),
                      items: AiContentType.values
                          .map((t) => DropdownMenuItem(value: t, child: Text(t.title(lang))))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _contentType = val);
                          _draft.notifyChanged();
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
                      AppTranslations.pick(lang, en: 'Tone / Voice', mr: 'टोन / शैली', hi: 'टोन / शैली'),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    AppDropdown<AiToneType>(
                      value: _tone,
                      height: 44,
                      backgroundColor: Colors.white,
                      borderColor: const Color(0xFFE2E8F0),
                      items: AiToneType.values
                          .map((t) => DropdownMenuItem(value: t, child: Text(t.title(lang))))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _tone = val);
                          _draft.notifyChanged();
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
                      AppTranslations.pick(lang, en: 'Language', mr: 'भाषा', hi: 'भाषा'),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    AppDropdown<AiLanguageType>(
                      value: _language,
                      height: 44,
                      backgroundColor: Colors.white,
                      borderColor: const Color(0xFFE2E8F0),
                      items: AiLanguageType.values
                          .map((l) => DropdownMenuItem(value: l, child: Text(l.labelFor(lang))))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _language = val);
                          _draft.notifyChanged();
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),

          // Generate Button
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: _isGenerating ? null : _generateContent,
              icon: _isGenerating
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.auto_awesome, size: 18, color: Colors.white),
              label: Text(
                _isGenerating
                    ? AppTranslations.pick(lang, en: 'Generating...', mr: 'तयार करत आहे...', hi: 'बना रहा है...')
                    : AppTranslations.pick(lang, en: 'Generate with AI', mr: 'AI सह तयार करा', hi: 'AI से बनाएं'),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOutputCard(String lang) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFBAE6FD)),
        boxShadow: const [BoxShadow(color: Color(0x060284C7), blurRadius: 10, offset: Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.check_circle_outline, size: 18, color: Color(0xFF0284C7)),
                  const SizedBox(width: 8),
                  Text(
                    AppTranslations.pick(lang, en: 'Generated Content', mr: 'तयार केलेला मजकूर', hi: 'तैयार किया गया कंटेंट'),
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: _copyToClipboard,
                icon: Icon(_copied ? Icons.check : Icons.copy, size: 14, color: _copied ? Colors.white : const Color(0xFF0284C7)),
                label: Text(
                  _copied
                      ? AppTranslations.pick(lang, en: 'Copied!', mr: 'कॉपी केले!', hi: 'कॉपी किया गया!')
                      : AppTranslations.pick(lang, en: 'Copy to Clipboard', mr: 'क्लिपबोर्डवर कॉपी करा', hi: 'क्लिपबोर्ड पर कॉपी करें'),
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _copied ? Colors.white : const Color(0xFF0284C7)),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _copied ? const Color(0xFF0284C7) : const Color(0xFFF0F9FF),
                  elevation: 0,
                  side: BorderSide(color: _copied ? const Color(0xFF0284C7) : const Color(0xFFBAE6FD)),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Output Text Box
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: SelectableText(
              _generatedContent,
              style: const TextStyle(fontSize: 14, color: Color(0xFF1E293B), height: 1.6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryCard(String lang) {
    final search = AppTranslations.normalizeAsciiDigits(_historySearchController.text.trim()).toLowerCase();
    final items = _history.where((h) {
      if (search.isEmpty) return true;
      return AppTranslations.normalizeAsciiDigits(h.title).toLowerCase().contains(search) ||
          AppTranslations.normalizeAsciiDigits(h.generatedContent).toLowerCase().contains(search);
    }).toList();
    final visibleItems = items.take(_historyLimit).toList();

    return Container(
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
              Row(
                children: [
                  const Icon(Icons.history, size: 18, color: Color(0xFF64748B)),
                  const SizedBox(width: 8),
                  Text(
                    AppTranslations.pick(lang, en: 'Recent Generations', mr: 'मागील इतिहास', hi: 'पिछला इतिहास'),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(100)),
                child: Text(
                  AppTranslations.formatDigits(items.length, lang),
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // History Search
          Container(
            decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
            child: TextField(
              controller: _historySearchController,
              onChanged: (_) => setState(() => _historyLimit = 10),
              decoration: InputDecoration(
                hintText: AppTranslations.pick(lang, en: 'Search history...', mr: 'इतिहास शोधा...', hi: 'इतिहास खोजें...'),
                hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                prefixIcon: const Icon(Icons.search, size: 16, color: Color(0xFF94A3B8)),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              ),
            ),
          ),
          const SizedBox(height: 16),

          if (_historyLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2.2)),
            )
          else if (visibleItems.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Text(
                  AppTranslations.pick(
                    lang,
                    en: 'No matching drafts found',
                    mr: 'जुळणारा मजकूर आढळला नाही',
                    hi: 'कोई मिलता-जुलता ड्राफ्ट नहीं मिला',
                  ),
                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
              ),
            )
            
          else
            // List of items
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: visibleItems.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final h = visibleItems[index];

                return InkWell(
                  onTap: () => _loadFromHistory(h),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: const Color(0xFFF0F9FF), borderRadius: BorderRadius.circular(4)),
                              child: Text(
                                h.contentType.title(lang),
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _formatHistoryDate(h.createdAt, lang),
                                  style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
                                ),
                                const SizedBox(width: 6),
                                InkWell(
                                  onTap: () => _deleteHistoryItem(h, lang),
                                  borderRadius: BorderRadius.circular(4),
                                  child: const Padding(
                                    padding: EdgeInsets.all(2),
                                    child: Icon(Icons.delete_outline, size: 15, color: Color(0xFF94A3B8)),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        AppTranslatedText(
                          h.title,
                          targetLanguage: lang,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                        ),
                        const SizedBox(height: 4),
                        AppTranslatedText(
                          h.generatedContent,
                          targetLanguage: lang,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), height: 1.3),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          if (items.isNotEmpty)
            AppLoadMoreFooter(
              currentCount: visibleItems.length,
              totalCount: items.length,
              pageSize: 10,
              label: AppTranslations.pick(lang, en: 'drafts', mr: 'मसुदे', hi: 'ड्राफ्ट'),
              isMarathi: lang == 'mr',
              onLoadMore: () {
                setState(() => _historyLimit += 10);
              },
            ),
        ],
      ),
    );
  }
}
