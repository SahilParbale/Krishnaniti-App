import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/utils/server_time_service.dart';
import '../../../../core/services/form_draft_service.dart';
import '../../../../core/services/realtime_sync_service.dart';
import '../../../../core/services/translation_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/conference_meeting_model.dart';
import '../../../../data/models/voter_model.dart';
import '../../../../data/repositories/conference_repository.dart';
import '../../../providers/language_provider.dart';
import '../../../providers/tenant_provider.dart';
import '../../../screens/voice/conference_meeting_report_generator.dart';
import '../../../widgets/app_date_picker.dart';
import '../../../widgets/app_load_more_footer.dart';
import '../../../widgets/app_required_fields_dialog.dart';
import '../../../widgets/draft_status_banner.dart';
import '../../common/desktop_modal_dialog.dart';
import '../../common/desktop_responsive.dart';
import '../../shell/desktop_sidebar.dart';

class DesktopConferenceView extends ConsumerStatefulWidget {
  const DesktopConferenceView({super.key});

  @override
  ConsumerState<DesktopConferenceView> createState() => _DesktopConferenceViewState();
}

class _DesktopConferenceViewState extends ConsumerState<DesktopConferenceView>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['conference_rooms'];

  @override
  void onRealtimeSync() => _fetchMeetings(showLoading: false);
  bool _loadingMeetings = true;
  String _activeTab = 'upcoming'; // 'upcoming' | 'past'
  String _viewMode = 'grid'; // 'grid' | 'report'
  String? _copiedMeetingId;
  int _displayedLimit = 20;
  List<ConferenceMeetingModel> _conferenceMeetings = [];

  @override
  void initState() {
    super.initState();
    _fetchMeetings();
  }

  @override
  void reassemble() {
    super.reassemble();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fetchMeetings();
    });
  }

  Future<void> _fetchMeetings({bool showLoading = true}) async {
    if (showLoading) setState(() => _loadingMeetings = true);
    try {
      final list = await ref.read(conferenceRepoProvider).getMeetings();
      if (mounted) {
        setState(() {
          _conferenceMeetings = list;
          _loadingMeetings = false;
          _displayedLimit = 20;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _conferenceMeetings = [];
          _loadingMeetings = false;
        });
      }
    }
  }

  Future<void> _launchUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _copyLink(String link, String lang, {String? meetingId}) {
    Clipboard.setData(ClipboardData(text: link));
    if (meetingId != null) {
      setState(() => _copiedMeetingId = meetingId);
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted && _copiedMeetingId == meetingId) {
          setState(() => _copiedMeetingId = null);
        }
      });
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppTranslations.pick(
            lang,
            en: 'Meeting link copied to clipboard!',
            mr: 'मीटिंगची लिंक क्लिपबोर्डवर कॉपी केली आहे!',
            hi: 'मीटिंग लिंक क्लिपबोर्ड पर कॉपी हो गया है!',
          ),
        ),
        backgroundColor: const Color(0xFF0284C7),
      ),
    );
  }

  void _openCreateMeetingDialog() {
    final titleCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    DateTime selectedDate = DateTime.now().add(const Duration(hours: 2));
    TimeOfDay selectedTime = TimeOfDay.fromDateTime(selectedDate);
    String step = 'form'; // 'form' | 'link'
    String generatedLink = '';
    bool copiedInDlg = false;
    bool isSaving = false;
    String? titleError;
    String? formError;

    final initialDateStr = selectedDate.toIso8601String().split('T')[0];
    final initialHour = selectedTime.hour;
    final initialMinute = selectedTime.minute;
    final draft = FormDraftBinding(
      draftKey: 'conference_meeting_form',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'title': titleCtrl,
        'notes': notesCtrl,
      },
      extraValues: () => {
        'date': selectedDate.toIso8601String().split('T')[0],
        'hour': selectedTime.hour,
        'minute': selectedTime.minute,
      },
      restoreExtra: (data) {
        final d = DateTime.tryParse(data['date']?.toString() ?? '');
        if (d != null) selectedDate = d;
        final h = data['hour'];
        final m = data['minute'];
        if (h is int && m is int) {
          selectedTime = TimeOfDay(hour: h, minute: m);
        }
      },
      hasExtraChanges: () =>
          selectedDate.toIso8601String().split('T')[0] != initialDateStr ||
          selectedTime.hour != initialHour ||
          selectedTime.minute != initialMinute,
      resetExtra: () {
        selectedDate = DateTime.tryParse(initialDateStr) ?? DateTime.now().add(const Duration(hours: 2));
        selectedTime = TimeOfDay(hour: initialHour, minute: initialMinute);
      },
    );
    draft.attachAndRestore();
    var modalAlive = true;

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => Consumer(
        builder: (ctx, dialogRef, _) {
          final lang = dialogRef.watch(desktopLanguageProvider);
          return StatefulBuilder(
            builder: (ctx, setDlgState) {
              draft.onChanged = () {
                if (modalAlive && ctx.mounted) setDlgState(() {});
              };
              final previewDateTime = DateTime(
                selectedDate.year,
                selectedDate.month,
                selectedDate.day,
                selectedTime.hour,
                selectedTime.minute,
              );

              return DesktopModalDialog(
                title: AppTranslations.pick(
                  lang,
                  en: 'Schedule New Video Meeting',
                  mr: 'नवीन व्हिडिओ बैठक नियोजित करा',
                  hi: 'नई वीडियो बैठक निर्धारित करें',
                ),
                subtitle: step == 'form'
                    ? AppTranslations.pick(
                        lang,
                        en: 'Create virtual conference rooms and invite citizens or karyakartas',
                        mr: 'व्हर्च्युअल कॉन्फरन्स रूम तयार करा आणि नागरिक किंवा कार्यकर्त्यांना आमंत्रित करा',
                        hi: 'वर्चुअल कॉन्फ़्रेंस रूम बनाएं और नागरिकों या कार्यकर्ताओं को आमंत्रित करें',
                      )
                    : AppTranslations.pick(
                        lang,
                        en: 'Review generated meeting link and save room',
                        mr: 'तयार झालेली मीटिंग लिंक तपासा आणि बैठक जतन करा',
                        hi: 'जेनरेट किया गया मीटिंग लिंक जांचें और मीटिंग सहेजें',
                      ),
                icon: Icons.video_call_rounded,
                width: 560,
                onClose: isSaving ? () {} : () => Navigator.pop(ctx),
                actions: step == 'form'
                    ? [
                        DesktopModalDialog.cancelButton(
                          ctx,
                          text: AppTranslations.pick(lang, en: 'Cancel', mr: 'रद्द करा', hi: 'रद्द करें'),
                        ),
                        const SizedBox(width: 12),
                        DesktopModalDialog.primaryButton(
                          icon: Icons.link_rounded,
                          text: AppTranslations.pick(
                            lang,
                            en: 'Generate Link',
                            mr: 'लिंक तयार करा',
                            hi: 'लिंक बनाएं',
                          ),
                          onPressed: () async {
                            final ok = await validateAndShowRequiredPopup(
                              ctx,
                              lang: lang,
                              fields: [
                                RequiredFieldCheck(
                                  AppTranslations.pick(lang, en: 'Meeting Title / Topic', mr: 'बैठकीचा विषय / शीर्षक', hi: 'मीटिंग का विषय / शीर्षक'),
                                  titleCtrl.text.trim().isEmpty,
                                ),
                              ],
                            );
                            if (!ok) return;
                            setDlgState(() {
                              generatedLink = ConferenceRepository.generateMeetLink(titleCtrl.text.trim());
                              step = 'link';
                              formError = null;
                            });
                          },
                        ),
                      ]
                    : [
                        OutlinedButton.icon(
                          onPressed: isSaving ? null : () => setDlgState(() => step = 'form'),
                          icon: const Icon(Icons.arrow_back_rounded, size: 16),
                          label: Text(AppTranslations.pick(lang, en: 'Back', mr: 'मागे', hi: 'पीछे')),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.slate600,
                            side: const BorderSide(color: AppColors.slate300),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                          ),
                        ),
                        const SizedBox(width: 12),
                        DesktopModalDialog.primaryButton(
                          isLoading: isSaving,
                          icon: Icons.check_rounded,
                          text: AppTranslations.pick(
                            lang,
                            en: 'Save Meeting',
                            mr: 'बैठक जतन करा',
                            hi: 'बैठक सहेजें',
                          ),
                          onPressed: () async {
                            setDlgState(() {
                              isSaving = true;
                              formError = null;
                            });
                            final messenger = ScaffoldMessenger.of(context);
                            try {
                              final created = await ref.read(conferenceRepoProvider).createMeeting(
                                title: titleCtrl.text.trim(),
                                meetLink: generatedLink,
                                scheduledAt: previewDateTime,
                                notes: notesCtrl.text.trim(),
                              );
                              await draft.markSubmitted();
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (!mounted) return;
                              setState(() => _conferenceMeetings.insert(0, created));
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    AppTranslations.pick(
                                      lang,
                                      en: 'Conference meeting created successfully!',
                                      mr: 'कॉन्फरन्स बैठक यशस्वीरित्या सेव्ह केली!',
                                      hi: 'कॉन्फ्रेंस मीटिंग सफलतापूर्वक सहेजी गई!',
                                    ),
                                  ),
                                  backgroundColor: const Color(0xFF0284C7),
                                ),
                              );
                              _showInviteVoterModal(created);
                            } catch (e) {
                              if (ctx.mounted) {
                                setDlgState(() {
                                  isSaving = false;
                                  formError = e.toString().replaceFirst('Exception: ', '');
                                });
                              }
                            }
                          },
                        ),
                      ],
                child: step == 'form'
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DraftStatusBanner(
                            visible: draft.hasDraft,
                            lang: lang,
                            onClear: () => draft.clearDraft(),
                          ),
                          if (draft.hasDraft) const SizedBox(height: 12),
                          Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Meeting Title / Topic *',
                              mr: 'बैठकीचा विषय / शीर्षक *',
                              hi: 'मीटिंग का विषय / शीर्षक *',
                            ),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.slate700),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: titleCtrl,
                            onChanged: (_) {
                              if (titleError != null) {
                                setDlgState(() => titleError = null);
                              }
                            },
                            decoration: desktopInputDecoration(
                              hintText: AppTranslations.pick(
                                lang,
                                en: 'e.g. Ward Development Discussion',
                                mr: 'उदा. प्रभाग नागरिक संवाद बैठक',
                                hi: 'उदा. वार्ड नागरिक संवाद बैठक',
                              ),
                              errorText: titleError,
                            ),
                          ),
                          const SizedBox(height: 16),

                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      AppTranslations.pick(lang, en: 'Schedule Date *', mr: 'तारीख *', hi: 'तारीख *'),
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.slate700),
                                    ),
                                    const SizedBox(height: 6),
                                    InkWell(
                                      onTap: () async {
                                        final picked = await showThemedDatePicker(
                                          context: ctx,
                                          initialDate: selectedDate,
                                          firstDate: DateTime.now().subtract(const Duration(days: 1)),
                                          lastDate: DateTime.now().add(const Duration(days: 365)),
                                        );
                                        if (picked != null) {
                                          setDlgState(() => selectedDate = picked);
                                          draft.notifyChanged();
                                        }
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF8FAFC),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: AppColors.slate200),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(Icons.calendar_today_rounded, size: 16, color: Color(0xFF0284C7)),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                AppTranslations.formatDate(selectedDate, lang),
                                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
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
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      AppTranslations.pick(lang, en: 'Schedule Time *', mr: 'वेळ *', hi: 'समय *'),
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.slate700),
                                    ),
                                    const SizedBox(height: 6),
                                    InkWell(
                                      onTap: () async {
                                        final picked = await showTimePicker(
                                          context: ctx,
                                          initialTime: selectedTime,
                                        );
                                        if (picked != null) {
                                          setDlgState(() => selectedTime = picked);
                                          draft.notifyChanged();
                                        }
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF8FAFC),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: AppColors.slate200),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(Icons.access_time_rounded, size: 16, color: Color(0xFF0284C7)),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                AppTranslations.formatTime(previewDateTime, lang),
                                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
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
                          const SizedBox(height: 16),

                          Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Notes / Agenda (Optional)',
                              mr: 'अजेंडा / टिपणी (ऐच्छिक)',
                              hi: 'एजेंडा / टिप्पणी (वैकल्पिक)',
                            ),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.slate700),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: notesCtrl,
                            maxLines: 3,
                            decoration: desktopInputDecoration(
                              hintText: AppTranslations.pick(
                                lang,
                                en: 'Optional agenda details or notes...',
                                mr: 'बैठकीतील महत्त्वाचे मुद्दे किंवा टिपणी...',
                                hi: 'मीटिंग के मुख्य बिंदु या टिप्पणी...',
                              ),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0F9FF),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFBAE6FD)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.check_circle_rounded, color: Color(0xFF0284C7), size: 16),
                                    const SizedBox(width: 6),
                                    Text(
                                      AppTranslations.pick(
                                        lang,
                                        en: 'LINK GENERATED',
                                        mr: 'बैठक लिंक तयार झाली',
                                        hi: 'मीटिंग लिंक बन गई',
                                      ),
                                      style: const TextStyle(
                                        color: Color(0xFF0369A1),
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: const Color(0xFFE0F2FE)),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: SelectableText(
                                          generatedLink,
                                          style: const TextStyle(
                                            fontFamily: AppTheme.monoFontFamily,
                                            fontFamilyFallback: AppTheme.monoFontFallback,
                                            fontSize: 12.5,
                                            color: Color(0xFF0F172A),
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        icon: Icon(
                                          copiedInDlg ? Icons.check_rounded : Icons.copy_rounded,
                                          size: 18,
                                          color: copiedInDlg ? const Color(0xFF0284C7) : const Color(0xFF64748B),
                                        ),
                                        tooltip: AppTranslations.pick(lang, en: 'Copy Link', mr: 'लिंक कॉपी करा', hi: 'लिंक कॉपी करें'),
                                        onPressed: () {
                                          Clipboard.setData(ClipboardData(text: generatedLink));
                                          setDlgState(() => copiedInDlg = true);
                                          Future.delayed(const Duration(seconds: 2), () {
                                            if (ctx.mounted) setDlgState(() => copiedInDlg = false);
                                          });
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  titleCtrl.text.trim(),
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5, color: Color(0xFF0F172A)),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    const Icon(Icons.calendar_today_rounded, size: 13, color: Color(0xFF0284C7)),
                                    const SizedBox(width: 6),
                                    Text(
                                      AppTranslations.formatDateTime(previewDateTime, lang),
                                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569), fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                                if (notesCtrl.text.trim().isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    notesCtrl.text.trim(),
                                    style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: Color(0xFF64748B)),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (formError != null) ...[
                            const SizedBox(height: 14),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF2F2),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFFECACA)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.error_outline, size: 18, color: Color(0xFFDC2626)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      formError!,
                                      style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 13, fontWeight: FontWeight.w500),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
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

  void _showInviteVoterModal(ConferenceMeetingModel meeting) {
    final nameSearchCtrl = TextEditingController();
    final addrSearchCtrl = TextEditingController();
    final ageMinCtrl = TextEditingController();
    final ageMaxCtrl = TextEditingController();

    List<VoterModel> allVoters = [];
    List<VoterModel> filteredVoters = [];
    List<String> addrSuggestions = [];
    final Set<String> selectedIds = {};
    bool isLoadingVoters = true;
    bool isSending = false;
    bool initStarted = false;

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => Consumer(
        builder: (ctx, dialogRef, _) {
          final lang = dialogRef.watch(desktopLanguageProvider);
          return StatefulBuilder(
            builder: (ctx, setDlgState) {
              void applyFilters() {
                final nameQ = AppTranslations.normalizeAsciiDigits(nameSearchCtrl.text.trim()).toLowerCase();
                final addrQ = AppTranslations.normalizeAsciiDigits(addrSearchCtrl.text.trim()).toLowerCase();
                final minAge = int.tryParse(AppTranslations.normalizeAsciiDigits(ageMinCtrl.text.trim()));
                final maxAge = int.tryParse(AppTranslations.normalizeAsciiDigits(ageMaxCtrl.text.trim()));

                final result = allVoters.where((v) {
                  final nameM = v.nameMarathi.toLowerCase();
                  final nameE = v.nameEnglish.toLowerCase();
                  final addr = AppTranslations.normalizeAsciiDigits(v.address).toLowerCase();
                  if (nameQ.isNotEmpty && !nameM.contains(nameQ) && !nameE.contains(nameQ)) return false;
                  if (addrQ.isNotEmpty && !addr.contains(addrQ)) return false;
                  if (minAge != null && v.age < minAge) return false;
                  if (maxAge != null && v.age > maxAge) return false;
                  return true;
                }).toList();

                setDlgState(() => filteredVoters = result);
              }

              if (!initStarted) {
                initStarted = true;
                ref.read(conferenceRepoProvider).getInvitableVoters().then((list) {
                  if (ctx.mounted) {
                    setDlgState(() {
                      allVoters = list;
                      filteredVoters = list;
                      addrSuggestions = list
                          .map((v) => v.address.trim())
                          .where((a) => a.isNotEmpty)
                          .toSet()
                          .toList();
                      isLoadingVoters = false;
                    });
                  }
                }).catchError((_) {
                  if (ctx.mounted) setDlgState(() => isLoadingVoters = false);
                });
              }

              final allSelected = filteredVoters.isNotEmpty &&
                  filteredVoters.every((v) => selectedIds.contains(v.id));
              final selectedCountStr = AppTranslations.formatDigits(selectedIds.length, lang);
              final filteredCountStr = AppTranslations.formatDigits(filteredVoters.length, lang);

              return DesktopModalDialog(
                title: AppTranslations.pick(
                  lang,
                  en: 'Send Meeting Invites',
                  mr: 'मतदारांना आमंत्रणे पाठवा',
                  hi: 'मतदाताओं को निमंत्रण भेजें',
                ),
                subtitle: '${meeting.title} — ${meeting.meetLink}',
                icon: Icons.send_rounded,
                width: 680,
                maxHeight: 740,
                onClose: isSending ? () {} : () => Navigator.pop(ctx),
                actions: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      AppTranslations.pick(
                        lang,
                        en: '$selectedCountStr Selected',
                        mr: '$selectedCountStr निवडले',
                        hi: '$selectedCountStr चयनित',
                      ),
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                    ),
                  ),
                  const Spacer(),
                  DesktopModalDialog.cancelButton(
                    ctx,
                    onPressed: isSending ? () {} : () => Navigator.pop(ctx),
                  ),
                  const SizedBox(width: 12),
                  DesktopModalDialog.primaryButton(
                    isLoading: isSending,
                    backgroundColor: const Color(0xFF0284C7),
                    icon: Icons.send_rounded,
                    text: AppTranslations.pick(
                      lang,
                      en: 'Send via WhatsApp',
                      mr: 'WhatsApp वर पाठवा',
                      hi: 'WhatsApp पर भेजें',
                    ),
                    onPressed: () async {
                      if (selectedIds.isEmpty) return;
                      setDlgState(() => isSending = true);
                      final count = selectedIds.length;
                      final countStr = AppTranslations.formatDigits(count, lang);
                      final targets = filteredVoters.where((v) => selectedIds.contains(v.id)).toList();

                      final translatedTitle =
                          await DynamicTranslationService.translateOrRaw(meeting.title, lang);
                      final dateStr = AppTranslations.formatDate(meeting.scheduledAt, lang);
                      final timeStr = AppTranslations.formatTime(meeting.scheduledAt, lang);
                      final waMsg = AppTranslations.pick(
                        lang,
                        en: 'You are invited to a video meeting: *$translatedTitle*\nDate: $dateStr\nTime: $timeStr\nJoin here: ${meeting.meetLink}\n\nPlease join on time.',
                        mr: 'आपणास व्हिडिओ मीटिंगसाठी आमंत्रित केले आहे: *$translatedTitle*\nतारीख: $dateStr\nवेळ: $timeStr\nइथे सामील व्हा: ${meeting.meetLink}\n\nकृपया वेळेवर सामील व्हा.',
                        hi: 'आपको वीडियो मीटिंग के लिए आमंत्रित किया गया है: *$translatedTitle*\nतारीख: $dateStr\nसमय: $timeStr\nयहाँ जुड़ें: ${meeting.meetLink}\n\nकृपया समय पर जुड़ें।',
                      );

                      final encoded = Uri.encodeComponent(waMsg);
                      if (targets.isNotEmpty) {
                        final firstMobile = AppTranslations.normalizeAsciiDigits(targets.first.mobile ?? '')
                            .replaceAll(RegExp(r'\D'), '');
                        if (firstMobile.isNotEmpty) {
                          final clean = firstMobile.startsWith('91') ? firstMobile : '91$firstMobile';
                          final uri = Uri.parse('https://wa.me/$clean?text=$encoded');
                          if (await canLaunchUrl(uri)) {
                            await launchUrl(uri, mode: LaunchMode.externalApplication);
                          }
                        }
                      }

                      final newCount = meeting.invitedCount + count;
                      await ref.read(conferenceRepoProvider).updateInvitedCount(meeting.id, newCount);

                      if (mounted) {
                        setState(() {
                          final idx = _conferenceMeetings.indexWhere((m) => m.id == meeting.id);
                          if (idx != -1) {
                            _conferenceMeetings[idx] = _conferenceMeetings[idx].copyWith(invitedCount: newCount);
                          }
                        });
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Sent conference invites to $countStr citizens!',
                              mr: '$countStr मतदारांना बैठकीचे आमंत्रण पाठवले!',
                              hi: '$countStr नागरिकों को मीटिंग का निमंत्रण भेजा गया!',
                            ),
                          ),
                          backgroundColor: const Color(0xFF0284C7),
                        ),
                      );
                    },
                  ),
                ],
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameSearchCtrl,
                      onChanged: (_) => applyFilters(),
                      decoration: desktopInputDecoration(
                        hintText: AppTranslations.pick(
                          lang,
                          en: 'Search voter by name...',
                          mr: 'मतदाराचे नाव शोधा...',
                          hi: 'मतदाता का नाम खोजें...',
                        ),
                        prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF64748B)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: addrSearchCtrl,
                            onChanged: (_) => applyFilters(),
                            decoration: desktopInputDecoration(
                              hintText: AppTranslations.pick(
                                lang,
                                en: 'Search address / area...',
                                mr: 'पत्ता / परिसर शोधा...',
                                hi: 'पता / क्षेत्र खोजें...',
                              ),
                              prefixIcon: const Icon(Icons.location_on_outlined, size: 18, color: Color(0xFF64748B)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: ageMinCtrl,
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            onChanged: (_) => applyFilters(),
                            decoration: desktopInputDecoration(
                              hintText: AppTranslations.pick(lang, en: 'Age Min', mr: 'किमान वय', hi: 'न्यूनतम आयु'),
                            ),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6),
                          child: Text('–', style: TextStyle(color: Color(0xFF94A3B8))),
                        ),
                        Expanded(
                          child: TextField(
                            controller: ageMaxCtrl,
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            onChanged: (_) => applyFilters(),
                            decoration: desktopInputDecoration(
                              hintText: AppTranslations.pick(lang, en: 'Age Max', mr: 'कमाल वय', hi: 'अधिकतम आयु'),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (addrSuggestions.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: addrSuggestions
                              .where((a) => addrSearchCtrl.text.trim().isEmpty ||
                                  a.toLowerCase().contains(addrSearchCtrl.text.trim().toLowerCase()))
                              .take(6)
                              .map(
                                (addr) => Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ActionChip(
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: const Color(0xFFEFF6FF),
                                    label: Text(addr, style: const TextStyle(fontSize: 11, color: Color(0xFF1D4ED8))),
                                    onPressed: () {
                                      addrSearchCtrl.text = addr;
                                      applyFilters();
                                    },
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (!isLoadingVoters && filteredVoters.isNotEmpty)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: const Color(0xFF0284C7),
                        value: allSelected,
                        title: Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Select All ($filteredCountStr)',
                            mr: 'सर्व निवडा ($filteredCountStr)',
                            hi: 'सभी चुनें ($filteredCountStr)',
                          ),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                        ),
                        onChanged: (val) {
                          setDlgState(() {
                            if (val == true) {
                              for (final v in filteredVoters) {
                                selectedIds.add(v.id);
                              }
                            } else {
                              for (final v in filteredVoters) {
                                selectedIds.remove(v.id);
                              }
                            }
                          });
                        },
                      ),
                    Container(
                      height: 260,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: isLoadingVoters
                          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0284C7)))
                          : filteredVoters.isEmpty
                              ? Center(
                                  child: Text(
                                    AppTranslations.pick(
                                      lang,
                                      en: 'No citizens found',
                                      mr: 'कोणतेही मतदार आढळले नाहीत',
                                      hi: 'कोई नागरिक नहीं मिला',
                                    ),
                                    style: const TextStyle(color: Color(0xFF64748B)),
                                  ),
                                )
                              : ListView.separated(
                                  itemCount: filteredVoters.length,
                                  separatorBuilder: (_, _) => const Divider(height: 1),
                                  itemBuilder: (_, idx) {
                                    final v = filteredVoters[idx];
                                    final isSel = selectedIds.contains(v.id);
                                    return CheckboxListTile(
                                      dense: true,
                                      value: isSel,
                                      activeColor: const Color(0xFF0284C7),
                                      onChanged: (val) {
                                        setDlgState(() {
                                          if (val == true) {
                                            selectedIds.add(v.id);
                                          } else {
                                            selectedIds.remove(v.id);
                                          }
                                        });
                                      },
                                      title: AppTranslatedText(
                                        v.displayNameFor(lang),
                                        isName: true,
                                        targetLanguage: lang,
                                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                                      ),
                                      subtitle: Text(
                                        v.address,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                                      ),
                                      secondary: Text(
                                        AppTranslations.formatDigits('+91 ${v.mobile ?? ''}', lang),
                                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                                      ),
                                    );
                                  },
                                ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(desktopLanguageProvider);
    final now = ServerTimeService.instance.nowIst();
    final upcomingMeetings = _conferenceMeetings.where((m) => !IstDateTime.toIst(m.scheduledAt).isBefore(now) || m.status == 'active').toList();
    final pastMeetings = _conferenceMeetings.where((m) => IstDateTime.toIst(m.scheduledAt).isBefore(now) && m.status != 'active').toList();
    final displayMeetings = _activeTab == 'upcoming' ? upcomingMeetings : pastMeetings;
    final visibleMeetings = displayMeetings.take(_displayedLimit).toList();

    final totalMeetings = _conferenceMeetings.length;
    final activeMeetings = upcomingMeetings.length;
    final totalInvited = _conferenceMeetings.fold<int>(0, (sum, m) => sum + m.invitedCount);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(DesktopResponsive.of(context).contentPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.brandPrimary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(Icons.video_call_rounded, color: AppColors.brandPrimary, size: 28),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(lang, en: 'Conference Room', mr: 'कॉन्फरन्स रूम', hi: 'कॉन्फ़्रेंस रूम'),
                              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.slate900),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Host secure virtual townhalls and committee conferences with instant WhatsApp invitations',
                                mr: 'त्वरित WhatsApp आमंत्रणांसह सुरक्षित व्हर्च्युअल जनसंवाद आणि समिती बैठका आयोजित करा',
                                hi: 'तुरंत WhatsApp निमंत्रण के साथ सुरक्षित वर्चुअल जनसंवाद और समिति बैठकें आयोजित करें',
                              ),
                              style: const TextStyle(fontSize: 13, color: AppColors.slate500),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    IconButton(
                      onPressed: _fetchMeetings,
                      icon: const Icon(Icons.refresh_rounded, color: AppColors.slate600),
                      tooltip: AppTranslations.pick(lang, en: 'Refresh', mr: 'रिफ्रेश करा', hi: 'रिफ्रेश करें'),
                    ),
                    const SizedBox(width: 4),
                    OutlinedButton.icon(
                      onPressed: () {
                        ConferenceMeetingReportGenerator.generateAndPrintMeetingReport(
                          context: context,
                          meetings: displayMeetings,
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
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0284C7),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 0,
                      ),
                      onPressed: _openCreateMeetingDialog,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.add, size: 16, color: Colors.white),
                          const SizedBox(width: 8),
                          Text(
                            AppTranslations.pick(lang, en: 'Schedule Meeting', mr: 'बैठक ठरवा', hi: 'बैठक तय करें'),
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 24),

            // 3 Stat Cards
            Row(
              children: [
                Expanded(
                  child: _buildKpiCard(
                    AppTranslations.pick(lang, en: 'Total Meetings', mr: 'एकूण बैठका', hi: 'कुल बैठकें'),
                    AppTranslations.formatDigits(totalMeetings, lang),
                    Icons.event_available_rounded,
                    AppColors.brandPrimary,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _buildKpiCard(
                    AppTranslations.pick(lang, en: 'Scheduled / Active', mr: 'नियोजित / सुरू', hi: 'निर्धारित / सक्रिय'),
                    AppTranslations.formatDigits(activeMeetings, lang),
                    Icons.video_camera_front_rounded,
                    const Color(0xFF0284C7),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _buildKpiCard(
                    AppTranslations.pick(lang, en: 'Total Invited', mr: 'एकूण आमंत्रित', hi: 'कुल आमंत्रित'),
                    AppTranslations.formatDigits(totalInvited, lang),
                    Icons.people_alt_rounded,
                    const Color(0xFF475569),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Tabs (Upcoming / Past) + View Toggle (Grid / Report) matching Web ConferenceRoom.tsx
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.slate200),
                  ),
                  child: Row(
                    children: [
                      _buildTabBtn(
                        label: '${AppTranslations.pick(lang, en: 'Active & Upcoming', mr: 'सक्रिय / आगामी', hi: 'सक्रिय / आगामी')} (${AppTranslations.formatDigits(upcomingMeetings.length, lang)})',
                        icon: Icons.calendar_today_rounded,
                        isActive: _activeTab == 'upcoming',
                        onTap: () => setState(() {
                          _activeTab = 'upcoming';
                          _displayedLimit = 20;
                        }),
                      ),
                      const SizedBox(width: 4),
                      _buildTabBtn(
                        label: '${AppTranslations.pick(lang, en: 'Past Meetings', mr: 'मागील बैठका', hi: 'पिछली मीटिंग')} (${AppTranslations.formatDigits(pastMeetings.length, lang)})',
                        icon: Icons.history_rounded,
                        isActive: _activeTab == 'past',
                        onTap: () => setState(() {
                          _activeTab = 'past';
                          _displayedLimit = 20;
                        }),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.slate200),
                  ),
                  child: Row(
                    children: [
                      _buildTabBtn(
                        label: AppTranslations.pick(lang, en: 'Grid', mr: 'ग्रिड', hi: 'ग्रिड'),
                        icon: Icons.grid_view_rounded,
                        isActive: _viewMode == 'grid',
                        onTap: () => setState(() => _viewMode = 'grid'),
                      ),
                      const SizedBox(width: 4),
                      _buildTabBtn(
                        label: AppTranslations.pick(lang, en: 'Report', mr: 'अहवाल', hi: 'रिपोर्ट'),
                        icon: Icons.description_outlined,
                        isActive: _viewMode == 'report',
                        onTap: () => setState(() => _viewMode = 'report'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            if (_loadingMeetings)
              Container(
                height: 240,
                alignment: Alignment.center,
                child: const CircularProgressIndicator(strokeWidth: 2.5),
              )
            else if (displayMeetings.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(48),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.videocam_outlined, size: 48, color: Color(0xFFCBD5E1)),
                    const SizedBox(height: 12),
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'No meetings found',
                        mr: 'कोणत्याही बैठका उपलब्ध नाहीत',
                        hi: 'कोई मीटिंग उपलब्ध नहीं है',
                      ),
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Schedule a meeting room to connect with citizens and karyakartas',
                        mr: 'नागरिक व कार्यकर्त्यांशी संवादासाठी नवीन बैठक नियोजित करा',
                        hi: 'नागरिकों और कार्यकर्ताओं से जुड़ने के लिए मीटिंग शेड्यूल करें',
                      ),
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                    ),
                  ],
                ),
              )
            else if (_viewMode == 'grid')
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = DesktopResponsive.adaptiveGridColumns(
                    constraints.maxWidth,
                    targetCardWidth: 285,
                    spacing: 16,
                    minColumns: 1,
                    maxColumns: 7,
                  );
                  final cardWidth = (constraints.maxWidth - (cols - 1) * 16) / cols;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: visibleMeetings.map((m) => _buildMeetingCard(m, cardWidth, lang)).toList(),
                  );
                },
              )
            else
              _buildReportTable(visibleMeetings, lang),

            if (!_loadingMeetings && displayMeetings.isNotEmpty)
              AppLoadMoreFooter(
                currentCount: visibleMeetings.length,
                totalCount: displayMeetings.length,
                pageSize: 20,
                onLoadMore: () => setState(() => _displayedLimit += 20),
                label: AppTranslations.pick(lang, en: 'meetings', mr: 'बैठका', hi: 'बैठकें'),
                isMarathi: lang == 'mr',
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabBtn({
    required String label,
    required IconData icon,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? const Color(0xFFF0F9FF) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: isActive ? const Color(0xFF0284C7) : AppColors.slate500),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                color: isActive ? const Color(0xFF0369A1) : AppColors.slate600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMeetingCard(ConferenceMeetingModel m, double width, String lang) {
    final isActive = m.status.toLowerCase() == 'active';
    final isScheduled = m.status.toLowerCase() == 'scheduled';
    final invitedFormatted = AppTranslations.formatDigits(m.invitedCount, lang);
    final isCopied = _copiedMeetingId == m.id;

    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isActive ? const Color(0xFF0284C7) : AppColors.slate200,
            width: isActive ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: isActive
                        ? const Color(0xFF0284C7).withValues(alpha: 0.1)
                        : isScheduled
                            ? AppColors.brandPrimary.withValues(alpha: 0.1)
                            : AppColors.slate100,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isActive) ...[
                        Container(width: 6, height: 6, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF0284C7))),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        isActive
                            ? AppTranslations.pick(lang, en: 'LIVE NOW', mr: 'थेट सुरू', hi: 'लाइव चालू')
                            : isScheduled
                                ? AppTranslations.pick(lang, en: 'SCHEDULED', mr: 'नियोजित', hi: 'निर्धारित')
                                : AppTranslations.pick(lang, en: 'ENDED', mr: 'संपलेली', hi: 'समाप्त'),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: isActive ? const Color(0xFF0284C7) : isScheduled ? AppColors.brandPrimary : AppColors.slate500,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  AppTranslations.formatDate(m.scheduledAt, lang),
                  style: const TextStyle(fontSize: 11.5, color: AppColors.slate500, fontWeight: FontWeight.w500),
                ),
              ],
            ),
            const SizedBox(height: 12),

            AppTranslatedText(
              m.title,
              targetLanguage: lang,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.slate800),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (m.notes != null && m.notes!.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              AppTranslatedText(
                m.notes!,
                targetLanguage: lang,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppColors.slate500, height: 1.3),
              ),
            ],
            const SizedBox(height: 12),

            Row(
              children: [
                const Icon(Icons.schedule_rounded, size: 14, color: AppColors.slate400),
                const SizedBox(width: 4),
                Text(
                  AppTranslations.formatTime(m.scheduledAt, lang),
                  style: const TextStyle(fontSize: 12, color: AppColors.slate600, fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 14),
                const Icon(Icons.people_alt_outlined, size: 14, color: AppColors.slate400),
                const SizedBox(width: 4),
                Text(
                  AppTranslations.pick(
                    lang,
                    en: '$invitedFormatted invited',
                    mr: '$invitedFormatted आमंत्रित',
                    hi: '$invitedFormatted आमंत्रित',
                  ),
                  style: const TextStyle(fontSize: 12, color: AppColors.slate600, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Meet Link box matching Web ConferenceRoom.tsx
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.slate200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.link_rounded, size: 15, color: Color(0xFF0284C7)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      m.meetLink,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontFamily: AppTheme.monoFontFamily,
                        fontFamilyFallback: AppTheme.monoFontFallback,
                        color: AppColors.slate600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  InkWell(
                    onTap: () => _copyLink(m.meetLink, lang, meetingId: m.id),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        isCopied ? Icons.check_rounded : Icons.copy_rounded,
                        size: 15,
                        color: isCopied ? const Color(0xFF0284C7) : AppColors.slate400,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Join + Send Invites buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isActive ? const Color(0xFF0284C7) : AppColors.brandPrimary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      elevation: 0,
                    ),
                    onPressed: () => _launchUrl(m.meetLink),
                    icon: const Icon(Icons.video_call_rounded, size: 16),
                    label: Text(
                      AppTranslations.pick(lang, en: 'Join Room', mr: 'सामील व्हा', hi: 'मीटिंग में जुड़ें'),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0284C7),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      elevation: 0,
                    ),
                    onPressed: () => _showInviteVoterModal(m),
                    icon: const Icon(Icons.send_rounded, size: 15),
                    label: Text(
                      AppTranslations.pick(lang, en: 'Send Invites', mr: 'आमंत्रण पाठवा', hi: 'निमंत्रण भेजें'),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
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

  Widget _buildReportTable(List<ConferenceMeetingModel> items, String lang) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.slate200),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
                dataRowMinHeight: 56,
                dataRowMaxHeight: double.infinity,
                columns: [
                  DataColumn(label: Text(AppTranslations.pick(lang, en: 'Date & Time', mr: 'तारीख व वेळ', hi: 'तारीख और समय'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                  DataColumn(label: Text(AppTranslations.pick(lang, en: 'Meeting Title', mr: 'बैठकीचा विषय', hi: 'मीटिंग का विषय'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                  DataColumn(label: Text(AppTranslations.pick(lang, en: 'Status', mr: 'स्थिती', hi: 'स्थिति'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                  DataColumn(label: Text(AppTranslations.pick(lang, en: 'Invited', mr: 'आमंत्रित', hi: 'आमंत्रित'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                  DataColumn(label: Text(AppTranslations.pick(lang, en: 'Meet Link', mr: 'मीटिंग लिंक', hi: 'मीटिंग लिंक'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                  DataColumn(label: Text(AppTranslations.pick(lang, en: 'Actions', mr: 'कृती', hi: 'कार्रवाई'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                ],
                rows: items.map((m) {
                  return DataRow(
                    cells: [
                      DataCell(
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(AppTranslations.formatDate(m.scheduledAt, lang), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            Text(AppTranslations.formatTime(m.scheduledAt, lang), style: const TextStyle(fontSize: 11, color: AppColors.slate500)),
                          ],
                        ),
                      ),
                      DataCell(
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 260),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AppTranslatedText(m.title, targetLanguage: lang, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                                if (m.notes != null && m.notes!.trim().isNotEmpty)
                                  AppTranslatedText(
                                    m.notes!,
                                    targetLanguage: lang,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11.5, color: AppColors.slate500),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      DataCell(
                        Text(m.status.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.slate700)),
                      ),
                      DataCell(
                        Text(AppTranslations.formatDigits(m.invitedCount, lang), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 160),
                              child: Text(
                                m.meetLink.replaceFirst('https://', ''),
                                style: const TextStyle(
                                  fontFamily: AppTheme.monoFontFamily,
                                  fontFamilyFallback: AppTheme.monoFontFallback,
                                  fontSize: 11.5,
                                  color: Color(0xFF0284C7),
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            IconButton(
                              icon: Icon(_copiedMeetingId == m.id ? Icons.check_rounded : Icons.copy_rounded, size: 15),
                              onPressed: () => _copyLink(m.meetLink, lang, meetingId: m.id),
                            ),
                          ],
                        ),
                      ),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.videocam_rounded, size: 18, color: Color(0xFF0284C7)),
                              tooltip: AppTranslations.pick(lang, en: 'Join Room', mr: 'सामील व्हा', hi: 'मीटिंग में जुड़ें'),
                              onPressed: () => _launchUrl(m.meetLink),
                            ),
                            IconButton(
                              icon: const Icon(Icons.send_rounded, size: 16, color: Color(0xFF0284C7)),
                              tooltip: AppTranslations.pick(lang, en: 'Send Invites', mr: 'आमंत्रण पाठवा', hi: 'निमंत्रण भेजें'),
                              onPressed: () => _showInviteVoterModal(m),
                            ),
                            IconButton(
                              icon: const Icon(Icons.download_rounded, size: 18, color: AppColors.slate600),
                              tooltip: AppTranslations.getDownloadReport(lang),
                              onPressed: () => ConferenceMeetingReportGenerator.generateAndPrintMeetingReport(
                                context: context,
                                meetings: [m],
                                lang: lang,
                              ),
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
        ),
      ),
    );
  }

  Widget _buildKpiCard(String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 12, color: AppColors.slate500, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.slate900)),
            ],
          ),
        ],
      ),
    );
  }
}
