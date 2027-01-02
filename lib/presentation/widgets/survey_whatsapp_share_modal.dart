import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/localization/app_translations.dart';
import '../../core/services/baileys_bot_service.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/translation_service.dart';
import '../../data/models/survey_model.dart';
import '../../data/models/voter_model.dart';
import '../../data/repositories/voters_repository.dart';
import '../providers/language_provider.dart';
import '../providers/tenant_provider.dart';

/// Reusable WhatsApp Share Modal with Voter Selection for Sample Surveys.
/// Dispatches interactively via Desktop-linked Baileys Bot (`/api/send-survey`)
/// across both Desktop and Mobile, falling back to `wa.me` links if offline.
class SurveyWhatsAppShareModal extends ConsumerStatefulWidget {
  final SurveyModel survey;
  final VotersRepository votersRepo;
  final bool useDesktopLanguage;

  const SurveyWhatsAppShareModal({
    super.key,
    required this.survey,
    required this.votersRepo,
    this.useDesktopLanguage = false,
  });

  static Future<void> showSheet(
    BuildContext context, {
    required SurveyModel survey,
    required VotersRepository votersRepo,
    bool useDesktopLanguage = false,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SurveyWhatsAppShareModal(
        survey: survey,
        votersRepo: votersRepo,
        useDesktopLanguage: useDesktopLanguage,
      ),
    );
  }

  @override
  ConsumerState<SurveyWhatsAppShareModal> createState() =>
      _SurveyWhatsAppShareModalState();
}

class _SurveyWhatsAppShareModalState
    extends ConsumerState<SurveyWhatsAppShareModal> {
  final TextEditingController _searchCtrl = TextEditingController();
  bool _isLoading = true;
  List<VoterModel> _allVoters = [];
  final Set<String> _selectedVoterIds = {};
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _loadVoters();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _activeLang({bool listen = false}) {
    if (widget.useDesktopLanguage) {
      return listen
          ? ref.watch(desktopLanguageProvider)
          : ref.read(desktopLanguageProvider);
    }
    return listen
        ? ref.watch(appLanguageProvider)
        : ref.read(appLanguageProvider);
  }

  Future<void> _loadVoters() async {
    setState(() => _isLoading = true);
    try {
      final voters = await widget.votersRepo.searchVoters(pageSize: 50);
      final withMobile = voters
          .where((v) => v.mobile != null && v.mobile!.trim().isNotEmpty)
          .toList();
      _allVoters = withMobile;
    } catch (_) {
      _allVoters = [];
    }

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  List<VoterModel> get _filteredVoters {
    final lang = _activeLang();
    final q =
        AppTranslations.normalizeAsciiDigits(_searchCtrl.text.trim().toLowerCase());
    if (q.isEmpty) return _allVoters;
    return _allVoters.where((v) {
      final cachedName = (DynamicTranslationService.getCachedTranslation(
                v.displayName,
                lang,
                isName: true,
              ) ??
              '')
          .toLowerCase();
      return v.nameMarathi.toLowerCase().contains(q) ||
          v.nameEnglish.toLowerCase().contains(q) ||
          cachedName.contains(q) ||
          AppTranslations.normalizeAsciiDigits(v.mobile ?? '').contains(q);
    }).toList();
  }

  void _toggleSelectAll() {
    final current = _filteredVoters;
    if (_selectedVoterIds.length == current.length && current.isNotEmpty) {
      setState(() => _selectedVoterIds.clear());
    } else {
      setState(() {
        _selectedVoterIds.addAll(current.map((v) => v.id));
      });
    }
  }

  Future<void> _sendWhatsAppBroadcast() async {
    if (_selectedVoterIds.isEmpty) return;
    final lang = _activeLang();
    setState(() => _isSending = true);

    final selected =
        _allVoters.where((v) => _selectedVoterIds.contains(v.id)).toList();
    final tenant = ref.read(tenantProvider).tenant;
    final tenantId = tenant?.id ?? SupabaseService.instance.activeTenantId;
    final activeTier = ref.read(activeTierProvider);

    bool sentViaBot = false;
    if (tenantId != null && tenantId.isNotEmpty) {
      final botRes = await BaileysBotService.instance.sendSurvey(
        tenantId: tenantId,
        surveyId: widget.survey.id,
        mobiles: selected
            .map((v) => <String, dynamic>{
                  'mobile': v.mobile ?? '',
                  'name': v.nameMarathi.isNotEmpty ? v.nameMarathi : v.displayName,
                  'voterId': v.id,
                })
            .toList(),
      );
      if (botRes.success) {
        sentViaBot = true;
      } else if (!botRes.botOffline && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              botRes.error ??
                  AppTranslations.pick(
                    lang,
                    en: 'Bot could not dispatch survey. Falling back to WhatsApp links...',
                    mr: 'बॉटद्वारे सर्व्हे पाठवता आला नाही. WhatsApp लिंक वापरत आहे...',
                    hi: 'बॉट द्वारा सर्वेक्षण नहीं भेजा जा सका। WhatsApp लिंक का उपयोग किया जा रहा है...',
                  ),
            ),
          ),
        );
      }
    }

    if (!sentViaBot) {
      final tTitle =
          await DynamicTranslationService.translateOrRaw(widget.survey.title, lang);
      final officeName = tenant?.resolvedRepresentativeName(
            lang,
            activeTier: activeTier,
          ) ??
          AppTranslations.pick(
            lang,
            en: 'Public Representative Office',
            mr: 'जनसंपर्क कार्यालय',
            hi: 'जनसंपर्क कार्यालय',
          );

      for (int i = 0; i < selected.length; i++) {
        final voter = selected[i];
        final normalized =
            BaileysBotService.normalizeWhatsAppNumber(voter.mobile!);
        final magicLink =
            'https://krishnaniti.in/s/${widget.survey.id}?v=${voter.id}';
        final tVoterName = await DynamicTranslationService.translateOrRaw(
          voter.displayName,
          lang,
          isName: true,
        );
        final body = AppTranslations.pick(
          lang,
          en: 'Greetings $tVoterName,\n\n'
              'We are conducting this public opinion survey:\n\n'
              '*Topic:* $tTitle\n\n'
              'Please click the link below to record your feedback:\n$magicLink\n\n'
              '- $officeName',
          mr: 'नमस्कार $tVoterName,\n\n'
              'आपला मौल्यवान अभिप्राय जाणून घेण्यासाठी आम्ही हे जनमत सर्व्हेक्षण घेत आहोत:\n\n'
              '*विषय:* $tTitle\n\n'
              'कृपया खालील लिंकवर क्लिक करून आपला अभिप्राय नोंदवा:\n$magicLink\n\n'
              '- $officeName',
          hi: 'नमस्ते $tVoterName,\n\n'
              'जनमत जानने के लिए हम यह सर्वेक्षण आयोजित कर रहे हैं:\n\n'
              '*विषय:* $tTitle\n\n'
              'अपनी प्रतिक्रिया दर्ज करने के लिए नीचे दिए गए लिंक पर क्लिक करें:\n$magicLink\n\n'
              '- $officeName',
        );
        final url = Uri.parse(
          'https://wa.me/$normalized?text=${Uri.encodeComponent(body)}',
        );
        try {
          await launchUrl(url, mode: LaunchMode.externalApplication);
        } catch (_) {}

        if (i < selected.length - 1) {
          await Future.delayed(const Duration(milliseconds: 500));
        }
      }
    }

    if (mounted) {
      setState(() => _isSending = false);
      Navigator.pop(context);
      final cntStr = AppTranslations.formatDigits(selected.length, lang);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            sentViaBot
                ? AppTranslations.pick(
                    lang,
                    en: 'WhatsApp survey started via Bot for $cntStr voters!',
                    mr: '$cntStr मतदारांसाठी WhatsApp बॉटद्वारे सर्व्हेक्षण सुरू केले!',
                    hi: '$cntStr मतदाताओं के लिए WhatsApp बॉट द्वारा सर्वेक्षण शुरू किया गया!',
                  )
                : AppTranslations.pick(
                    lang,
                    en: 'WhatsApp survey link sent to $cntStr voters!',
                    mr: '$cntStr मतदारांना व्हॉट्सॲप सर्व्हेक्षण लिंक पाठवली!',
                    hi: '$cntStr मतदाताओं को व्हाट्सएप सर्वेक्षण लिंक भेजा गया!',
                  ),
          ),
          backgroundColor: const Color(0xFF0284C7),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = _activeLang(listen: true);
    final filtered = _filteredVoters;
    final allSelected =
        filtered.isNotEmpty && _selectedVoterIds.length == filtered.length;
    final filteredCnt = AppTranslations.formatDigits(filtered.length, lang);
    final selCnt = AppTranslations.formatDigits(_selectedVoterIds.length, lang);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.send_rounded, color: Color(0xFF0284C7)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppTranslations.pick(
                          lang,
                          en: 'Send Survey via WhatsApp',
                          mr: 'व्हॉट्सॲपद्वारे सर्व्हेक्षण पाठवा',
                          hi: 'व्हाट्सएप द्वारा सर्वेक्षण भेजें',
                        ),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      AppTranslatedText(
                        widget.survey.title,
                        targetLanguage: lang,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  tooltip: AppTranslations.pick(
                    lang,
                    en: 'Close',
                    mr: 'बंद करा',
                    hi: 'बंद करें',
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: AppTranslations.pick(
                  lang,
                  en: 'Search by name or mobile number...',
                  mr: 'नाव किंवा मोबाईल नंबरने शोधा...',
                  hi: 'नाम या मोबाइल नंबर से खोजें...',
                ),
                hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
                prefixIcon: const Icon(Icons.search, size: 20, color: Color(0xFF0284C7)),
                isDense: true,
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade200),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade200),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: InkWell(
              onTap: _toggleSelectAll,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                child: Row(
                  children: [
                    Checkbox(
                      value: allSelected,
                      activeColor: const Color(0xFF0284C7),
                      onChanged: (_) => _toggleSelectAll(),
                    ),
                    Flexible(
                      child: Text(
                        AppTranslations.pick(
                          lang,
                          en: 'Select All ($filteredCnt voters)',
                          mr: 'सर्व निवडा ($filteredCnt मतदार)',
                          hi: 'सभी चुनें ($filteredCnt मतदाता)',
                        ),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        AppTranslations.pick(
                          lang,
                          en: '$selCnt Selected',
                          mr: '$selCnt निवडले',
                          hi: '$selCnt चयनित',
                        ),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0284C7),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF0284C7)),
                  )
                : filtered.isEmpty
                    ? Center(
                        child: Text(
                          AppTranslations.pick(
                            lang,
                            en: 'No voters with mobile numbers found.',
                            mr: 'मोबाईल नंबर असलेले मतदार आढळले नाहीत.',
                            hi: 'मोबाइल नंबर वाले कोई मतदाता नहीं मिले।',
                          ),
                          style: TextStyle(color: Colors.grey.shade500),
                        ),
                      )
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (ctx, idx) {
                          final v = filtered[idx];
                          final isChecked = _selectedVoterIds.contains(v.id);

                          return InkWell(
                            onTap: () {
                              setState(() {
                                if (isChecked) {
                                  _selectedVoterIds.remove(v.id);
                                } else {
                                  _selectedVoterIds.add(v.id);
                                }
                              });
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 8,
                              ),
                              child: Row(
                                children: [
                                  Checkbox(
                                    value: isChecked,
                                    activeColor: const Color(0xFF0284C7),
                                    onChanged: (val) {
                                      setState(() {
                                        if (val == true) {
                                          _selectedVoterIds.add(v.id);
                                        } else {
                                          _selectedVoterIds.remove(v.id);
                                        }
                                      });
                                    },
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        AppTranslatedText(
                                          v.displayName,
                                          targetLanguage: lang,
                                          isName: true,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Row(
                                          children: [
                                            const Icon(
                                              Icons.phone_iphone,
                                              size: 12,
                                              color: Colors.grey,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              AppTranslations.formatDigits(
                                                '+91 ${v.mobile ?? ""}',
                                                lang,
                                              ),
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: Colors.grey.shade600,
                                              ),
                                            ),
                                            if (v.booth.isNotEmpty) ...[
                                              const SizedBox(width: 8),
                                              Text(
                                                '• ',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: Colors.grey.shade500,
                                                ),
                                              ),
                                              Flexible(
                                                child: AppTranslatedText(
                                                  v.booth,
                                                  targetLanguage: lang,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    color: Colors.grey.shade500,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Colors.grey.shade200)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    AppTranslations.pick(
                      lang,
                      en: 'Cancel',
                      mr: 'रद्द करा',
                      hi: 'रद्द करें',
                    ),
                    style: const TextStyle(color: Colors.grey),
                  ),
                ),
                const Spacer(),
                ElevatedButton.icon(
                  onPressed: _selectedVoterIds.isEmpty || _isSending
                      ? null
                      : _sendWhatsAppBroadcast,
                  icon: _isSending
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(
                          Icons.send_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                  label: Text(
                    _isSending
                        ? AppTranslations.pick(
                            lang,
                            en: 'Sending...',
                            mr: 'पाठवत आहे...',
                            hi: 'भेजा जा रहा है...',
                          )
                        : AppTranslations.pick(
                            lang,
                            en: 'Send link to $selCnt voters',
                            mr: '$selCnt मतदारांना लिंक पाठवा',
                            hi: '$selCnt मतदाताओं को लिंक भेजें',
                          ),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    disabledBackgroundColor: Colors.grey.shade300,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

