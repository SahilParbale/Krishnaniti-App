import 'package:flutter/material.dart';
import 'package:nagarsevak_mobile/core/services/form_draft_service.dart';
import 'package:nagarsevak_mobile/presentation/providers/tenant_provider.dart';
import 'package:nagarsevak_mobile/presentation/widgets/draft_status_banner.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/app_translations.dart';
import '../../../core/services/realtime_sync_service.dart';
import '../../../core/services/translation_service.dart';
import '../../../core/services/ward_setup_service.dart';
import '../../../data/models/event_model.dart';
import '../../../data/repositories/events_repository.dart';
import '../../navigation/app_drawer.dart';
import '../../providers/language_provider.dart';
import '../../widgets/app_modal_sheet.dart';
import '../../widgets/app_required_fields_dialog.dart';
import '../../widgets/app_dropdown.dart';
import '../../widgets/app_filter_pickers.dart';
import '../../widgets/app_pdf_button.dart';
import '../../widgets/app_date_picker.dart';
import '../../widgets/app_load_more_footer.dart';
import '../../widgets/app_shimmer_card.dart';
import 'event_detail_screen.dart';
import 'event_invite_modal.dart';
import 'event_report_generator.dart';

class EventsScreen extends ConsumerStatefulWidget {
  const EventsScreen({super.key});

  @override
  ConsumerState<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends ConsumerState<EventsScreen>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['events', 'event_rsvps'];

  @override
  void onRealtimeSync() => _loadEvents(showLoading: false);
  final TextEditingController _searchCtrl = TextEditingController();
  String _selectedCategory = 'all'; // 'all' or EventType.id
  String _selectedArea = 'all';
  bool _isLoading = true;

  List<EventModel> _allEvents = [];

  int _displayedLimit = 20;

  List<EventModel> get _visibleEvents =>
      _filteredEvents.take(_displayedLimit).toList();

  @override
  void initState() {
    super.initState();
    _loadEvents();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadEvents({bool showLoading = true}) async {
    if (showLoading) setState(() => _isLoading = true);
    final repo = ref.read(eventsRepoProvider);
    final events = await repo.getEvents();
    if (mounted) {
      setState(() {
        _allEvents = events;
        _isLoading = false;
      });
    }
  }

  List<EventModel> get _filteredEvents {
    final q = AppTranslations.normalizeAsciiDigits(_searchCtrl.text.trim())
        .toLowerCase();
    return _allEvents.where((e) {
      final matchesSearch = q.isEmpty ||
          e.title.toLowerCase().contains(q) ||
          e.titleMr.toLowerCase().contains(q) ||
          e.location.toLowerCase().contains(q) ||
          e.locationMr.toLowerCase().contains(q) ||
          e.description.toLowerCase().contains(q);

      final matchesCategory = _selectedCategory == 'all' ||
          e.displayTypeId.toLowerCase() == _selectedCategory.toLowerCase() ||
          e.type.id.toLowerCase() == _selectedCategory.toLowerCase();

      final matchesArea =
          _selectedArea == 'all' || e.area.toLowerCase() == _selectedArea.toLowerCase();

      return matchesSearch && matchesCategory && matchesArea;
    }).toList();
  }

  List<String> get _allAreas {
    final areas = <String>{};
    for (final e in _allEvents) {
      if (e.area.isNotEmpty) areas.add(e.area);
    }
    return areas.toList()..sort();
  }

  List<(String, String)> _eventCategoryOptions(String lang) {
    final list = <(String, String)>[
      ('all', AppTranslations.pick(lang, en: 'All Types', mr: 'सर्व प्रकार', hi: 'सभी प्रकार')),
      ('Public Meeting', EventType.publicMeeting.title(lang)),
      ('Inauguration', EventType.inauguration.title(lang)),
      ('Health Camp', EventType.healthCamp.title(lang)),
      ('Rally', EventType.rally.title(lang)),
      ('Door-to-Door', EventType.doorToDoor.title(lang)),
      ('Cultural', EventType.cultural.title(lang)),
    ];
    const baseSet = {
      'public meeting',
      'inauguration',
      'health camp',
      'rally',
      'door-to-door',
      'cultural',
      'all',
    };
    for (final custom in ref.watch(wardSetupProvider).eventTypes) {
      final trimmed = custom.trim();
      if (trimmed.isNotEmpty && !baseSet.contains(trimmed.toLowerCase())) {
        list.add((trimmed, trimmed));
      }
    }
    return list;
  }

  bool get _hasActiveFilters =>
      _selectedCategory != 'all' ||
      _selectedArea != 'all' ||
      _searchCtrl.text.trim().isNotEmpty;

  void _clearAllFilters() {
    setState(() {
      _selectedCategory = 'all';
      _selectedArea = 'all';
      _searchCtrl.clear();
      _displayedLimit = 20;
    });
  }

  EventType _parseEventTypeEnum(String t) {
    final lower = t.toLowerCase();
    if (lower.contains('inaugur')) return EventType.inauguration;
    if (lower.contains('meet')) return EventType.publicMeeting;
    if (lower.contains('rally')) return EventType.rally;
    if (lower.contains('health')) return EventType.healthCamp;
    if (lower.contains('door')) return EventType.doorToDoor;
    if (lower.contains('cultur')) return EventType.cultural;
    return EventType.other;
  }

  String _localizeEventTypeLabel(String key, String lang) {
    for (final t in EventType.values) {
      if (t.id.toLowerCase() == key.trim().toLowerCase()) return t.title(lang);
    }
    return key;
  }

  void _showCreateEventDialog() {
    final lang = ref.read(appLanguageProvider);
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final locCtrl = TextEditingController();
    final areaCtrl = TextEditingController();
    DateTime selectedDate = DateTime.now();
    TimeOfDay selectedTime = const TimeOfDay(hour: 10, minute: 0);
    String selectedType = EventType.publicMeeting.id;
    String targetAudience = 'All';
    bool isSaving = false;

    final initialDateIso = selectedDate.toIso8601String();
    final initialHour = selectedTime.hour;
    final initialMinute = selectedTime.minute;
    final initialType = selectedType;
    final initialAudience = targetAudience;
    final draft = FormDraftBinding(
      draftKey: 'event_form',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'title': titleCtrl,
        'desc': descCtrl,
        'location': locCtrl,
        'area': areaCtrl,
      },
      extraValues: () => {
        'dateIso': selectedDate.toIso8601String(),
        'hour': selectedTime.hour,
        'minute': selectedTime.minute,
        'type': selectedType,
        'targetAudience': targetAudience,
      },
      restoreExtra: (extra) {
        final d = DateTime.tryParse(extra['dateIso']?.toString() ?? '');
        if (d != null) selectedDate = d;
        final h = extra['hour'];
        final m = extra['minute'];
        if (h is num && m is num) {
          selectedTime = TimeOfDay(hour: h.toInt().clamp(0, 23), minute: m.toInt().clamp(0, 59));
        }
        if (extra['type'] is String && extra['type'].toString().isNotEmpty) {
          selectedType = extra['type'].toString();
        }
        if (extra['targetAudience'] is String && extra['targetAudience'].toString().isNotEmpty) {
          targetAudience = extra['targetAudience'].toString();
        }
      },
      hasExtraChanges: () =>
          selectedDate.toIso8601String() != initialDateIso ||
          selectedTime.hour != initialHour ||
          selectedTime.minute != initialMinute ||
          selectedType != initialType ||
          targetAudience != initialAudience,
      resetExtra: () {
        selectedDate = DateTime.tryParse(initialDateIso) ?? DateTime.now();
        selectedTime = TimeOfDay(hour: initialHour, minute: initialMinute);
        selectedType = initialType;
        targetAudience = initialAudience;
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

    Widget fieldLabel(String text, {bool isRequired = false}) {
      return AppFieldLabel(label: text, isRequired: isRequired);
    }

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
            height: MediaQuery.of(ctx).size.height * 0.9,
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
                  icon: Icons.event_available_rounded,
                  title: AppTranslations.pick(
                    lang,
                    en: 'Create New Event',
                    mr: 'नवीन कार्यक्रम तयार करा',
                    hi: 'नया कार्यक्रम बनाएं',
                  ),
                  subtitle: AppTranslations.pick(
                    lang,
                    en: 'Organize ward events, citizen gatherings and health camps',
                    mr: 'नागरिक मेळावे, सभा, आरोग्य शिबिरे व इतर कार्यक्रम',
                    hi: 'वार्ड कार्यक्रम, नागरिक सभाएं, स्वास्थ्य शिविर और अन्य आयोजन',
                  ),
                  onClose: () => Navigator.pop(ctx),
                ),

                // 2. SCROLLABLE FORM BODY & BUTTONS
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      18,
                      14,
                      18,
                      MediaQuery.of(ctx).viewInsets.bottom + 24,
                    ),
                    children: [
                      DraftStatusBanner(
                        visible: draft.hasDraft,
                        lang: lang,
                        onClear: () => draft.clearDraft(),
                      ),
                      // Title
                      fieldLabel(
                        AppTranslations.pick(
                          lang,
                          en: 'Event Title',
                          mr: 'कार्यक्रमाचे नाव / शीर्षक',
                          hi: 'कार्यक्रम का शीर्षक',
                        ),
                        isRequired: true,
                      ),
                      TextField(
                        controller: titleCtrl,
                        decoration: inputDec(
                          hint: AppTranslations.pick(
                            lang,
                            en: 'e.g., Ward 12 Citizen Meeting',
                            mr: 'उदा. प्रभाग १२ नागरिक सभा',
                            hi: 'उदा. वार्ड १२ नागरिक सभा',
                          ),
                        ),
                      ),

                      const SizedBox(height: 14),

                      // Description with AI Button
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: fieldLabel(
                              AppTranslations.pick(
                                lang,
                                en: 'Description',
                                mr: 'तपशील / वर्णन',
                                hi: 'विवरण',
                              ),
                              isRequired: true,
                            ),
                          ),
                          const SizedBox(width: 8),
                          InkWell(
                            onTap: () {
                              if (titleCtrl.text.trim().isNotEmpty) {
                                final eventName = titleCtrl.text.trim();
                                descCtrl.text = AppTranslations.pick(
                                  lang,
                                  en: 'You are cordially invited to attend "$eventName". Please join us on time.',
                                  mr: '"$eventName" कार्यक्रमात सहभागी होण्यासाठी आपणास सस्नेह निमंत्रण. कृपया वेळेवर उपस्थित राहावे.',
                                  hi: '"$eventName" कार्यक्रम में शामिल होने के लिए आपका सादर आमंत्रण है। कृपया समय पर पधारें।',
                                );
                                setModalState(() {});
                              }
                            },
                            child: Row(
                              children: [
                                const Icon(Icons.auto_awesome_rounded, size: 14, color: Color(0xFF0284C7)),
                                const SizedBox(width: 4),
                                Text(
                                  AppTranslations.pick(
                                    lang,
                                    en: 'AI Draft Assistant',
                                    mr: 'AI मसुदा सहाय्यक',
                                    hi: 'AI ड्राफ्ट सहायक',
                                  ),
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                                ),
                              ],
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
                            en: 'Detailed event description...',
                            mr: 'कार्यक्रमाचा सविस्तर तपशील...',
                            hi: 'कार्यक्रम का विस्तृत विवरण...',
                          ),
                        ),
                      ),

                      const SizedBox(height: 14),

                      // Side-by-side: Date & Time pickers
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                fieldLabel(
                                  AppTranslations.pick(
                                    lang,
                                    en: 'Date',
                                    mr: 'तारीख',
                                    hi: 'दिनांक',
                                  ),
                                  isRequired: true,
                                ),
                                InkWell(
                                  onTap: () async {
                                    final picked = await showThemedDatePicker(
                                      context: ctx,
                                      initialDate: selectedDate,
                                      firstDate: DateTime.now().subtract(const Duration(days: 30)),
                                      lastDate: DateTime.now().add(const Duration(days: 180)),
                                    );
                                    if (picked != null) {
                                      setModalState(() => selectedDate = picked);
                                      draft.notifyChanged();
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFCBD5E1)),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.calendar_today_rounded, size: 16, color: Color(0xFF0284C7)),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            AppTranslations.formatDate(
                                              selectedDate,
                                              lang,
                                              pattern: 'dd/MM/yyyy',
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                                          ),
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
                                fieldLabel(
                                  AppTranslations.pick(
                                    lang,
                                    en: 'Time',
                                    mr: 'वेळ',
                                    hi: 'समय',
                                  ),
                                  isRequired: true,
                                ),
                                InkWell(
                                  onTap: () async {
                                    final picked = await showTimePicker(
                                      context: ctx,
                                      initialTime: selectedTime,
                                    );
                                    if (picked != null) {
                                      setModalState(() => selectedTime = picked);
                                      draft.notifyChanged();
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFCBD5E1)),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.access_time_rounded, size: 16, color: Color(0xFF0284C7)),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            AppTranslations.formatDigits(selectedTime.format(ctx), lang),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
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

                      const SizedBox(height: 14),

                      // Side-by-side: Location & Area
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 6,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                fieldLabel(
                                  AppTranslations.pick(
                                    lang,
                                    en: 'Location / Venue',
                                    mr: 'स्थान / हॉल',
                                    hi: 'स्थान / स्थल',
                                  ),
                                  isRequired: true,
                                ),
                                TextField(
                                  controller: locCtrl,
                                  decoration: inputDec(
                                    hint: AppTranslations.pick(
                                      lang,
                                      en: 'e.g., Community Hall',
                                      mr: 'उदा. समाज मंदिर सभागृह',
                                      hi: 'उदा. सामुदायिक भवन',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                fieldLabel(
                                  AppTranslations.pick(
                                    lang,
                                    en: 'Area / Locality',
                                    mr: 'परिसर / प्रभाग',
                                    hi: 'क्षेत्र / इलाका',
                                  ),
                                ),
                                TextField(
                                  controller: areaCtrl,
                                  decoration: inputDec(
                                    hint: AppTranslations.pick(
                                      lang,
                                      en: 'e.g., Shaniwar Peth',
                                      mr: 'उदा. शनिवार पेठ',
                                      hi: 'उदा. शनिवार पेठ',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      // Side-by-side: Event Type & Target Audience
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppDropdownFormField<String>(
                                  label: AppTranslations.pick(
                                    lang,
                                    en: 'Event Type',
                                    mr: 'कार्यक्रमाचा प्रकार',
                                    hi: 'कार्यक्रम का प्रकार',
                                  ),
                                  isRequired: true,
                                  value: selectedType,
                                  isExpanded: true,
                                  items: {
                                    for (final t in EventType.values) t.id,
                                    ...ref.watch(wardSetupProvider).eventTypes.where((e) => e.trim().isNotEmpty),
                                    selectedType,
                                  }.map((key) {
                                    final parsed = _parseEventTypeEnum(key);
                                    return DropdownMenuItem(
                                      value: key,
                                      child: Row(
                                        children: [
                                          Icon(parsed.icon, size: 16, color: parsed.color),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              _localizeEventTypeLabel(key, lang),
                                              style: const TextStyle(fontSize: 12.5),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setModalState(() => selectedType = val);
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
                                AppDropdownFormField<String>(
                                  label: AppTranslations.pick(
                                    lang,
                                    en: 'Target Audience',
                                    mr: 'लक्षित वर्ग / समाज',
                                    hi: 'लक्षित वर्ग',
                                  ),
                                  isRequired: true,
                                  value: targetAudience,
                                  isExpanded: true,
                                  items: [
                                    DropdownMenuItem(
                                      value: 'All',
                                      child: Text(
                                        AppTranslations.pick(
                                          lang,
                                          en: 'All Citizens',
                                          mr: 'सर्व नागरिक',
                                          hi: 'सभी नागरिक',
                                        ),
                                        style: const TextStyle(fontSize: 12.5),
                                      ),
                                    ),
                                    DropdownMenuItem(
                                      value: 'OPEN',
                                      child: Text(
                                        AppTranslations.pick(
                                          lang,
                                          en: 'OPEN',
                                          mr: 'OPEN (खुला)',
                                          hi: 'OPEN (सामान्य)',
                                        ),
                                        style: const TextStyle(fontSize: 12.5),
                                      ),
                                    ),
                                    DropdownMenuItem(
                                      value: 'OBC',
                                      child: Text(
                                        AppTranslations.pick(
                                          lang,
                                          en: 'OBC',
                                          mr: 'OBC (इ.मा.व.)',
                                          hi: 'OBC (अन्य पिछड़ा वर्ग)',
                                        ),
                                        style: const TextStyle(fontSize: 12.5),
                                      ),
                                    ),
                                    DropdownMenuItem(
                                      value: 'SC',
                                      child: Text(
                                        AppTranslations.pick(
                                          lang,
                                          en: 'SC',
                                          mr: 'SC (अनु. जाती)',
                                          hi: 'SC (अनु. जाति)',
                                        ),
                                        style: const TextStyle(fontSize: 12.5),
                                      ),
                                    ),
                                    DropdownMenuItem(
                                      value: 'ST',
                                      child: Text(
                                        AppTranslations.pick(
                                          lang,
                                          en: 'ST',
                                          mr: 'ST (अनु. जमाती)',
                                          hi: 'ST (अनु. जनजाति)',
                                        ),
                                        style: const TextStyle(fontSize: 12.5),
                                      ),
                                    ),
                                    DropdownMenuItem(
                                      value: 'VJNT',
                                      child: Text(
                                        AppTranslations.pick(
                                          lang,
                                          en: 'VJNT',
                                          mr: 'VJNT (वि.जा.भ.ज.)',
                                          hi: 'VJNT',
                                        ),
                                        style: const TextStyle(fontSize: 12.5),
                                      ),
                                    ),
                                    DropdownMenuItem(
                                      value: 'SBC',
                                      child: Text(
                                        AppTranslations.pick(
                                          lang,
                                          en: 'SBC',
                                          mr: 'SBC (वि.मा.प्र.)',
                                          hi: 'SBC',
                                        ),
                                        style: const TextStyle(fontSize: 12.5),
                                      ),
                                    ),
                                  ],
                                  onChanged: (val) {
                                    if (val != null) {
                                      setModalState(() => targetAudience = val);
                                      draft.notifyChanged();
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 24),

                      // Submit Button
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          onPressed: isSaving
                              ? null
                              : () async {
                                  final title = titleCtrl.text.trim();
                                  final desc = descCtrl.text.trim();
                                  final loc = locCtrl.text.trim();
                                  final ok = await validateAndShowRequiredPopup(
                                    ctx,
                                    lang: lang,
                                    fields: [
                                      RequiredFieldCheck(
                                        AppTranslations.pick(lang, en: 'Event Title', mr: 'कार्यक्रमाचे शीर्षक', hi: 'कार्यक्रम का शीर्षक'),
                                        title.isEmpty,
                                      ),
                                      RequiredFieldCheck(
                                        AppTranslations.pick(lang, en: 'Description', mr: 'वर्णन / तपशील', hi: 'विवरण'),
                                        desc.isEmpty,
                                      ),
                                      RequiredFieldCheck(
                                        AppTranslations.pick(lang, en: 'Location / Venue', mr: 'ठिकाण / पत्ता', hi: 'स्थान / पता'),
                                        loc.isEmpty,
                                      ),
                                    ],
                                  );
                                  if (!ok) return;

                                  setModalState(() => isSaving = true);
                                  try {
                                    final newEvent = EventModel(
                                      id: '',
                                      title: title,
                                      titleMr: title,
                                      description: desc,
                                      eventDate: selectedDate,
                                      eventTime: EventsRepository.formatTime24h(
                                        selectedTime.hour,
                                        selectedTime.minute,
                                      ),
                                      location: loc,
                                      locationMr: loc,
                                      type: _parseEventTypeEnum(selectedType),
                                      rawType: selectedType,
                                      status: 'Planned',
                                      area: areaCtrl.text.trim(),
                                      targetAudience: targetAudience,
                                      createdAt: DateTime.now(),
                                    );

                                    final repo = ref.read(eventsRepoProvider);
                                    await repo.createEvent(newEvent);
                                    await draft.markSubmitted();
                                    if (ctx.mounted) {
                                      Navigator.pop(ctx);
                                    }
                                    if (mounted) {
                                      await _loadEvents(showLoading: false);
                                      if (!mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            AppTranslations.pick(
                                              lang,
                                              en: 'New event created successfully!',
                                              mr: 'नवीन कार्यक्रम यशस्वीरित्या तयार केला!',
                                              hi: 'नया कार्यक्रम सफलतापूर्वक बनाया गया!',
                                            ),
                                          ),
                                          backgroundColor: const Color(0xFF0284C7),
                                        ),
                                      );
                                    }
                                  } catch (e) {
                                    if (ctx.mounted) setModalState(() => isSaving = false);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text('Failed to create event: $e'),
                                          backgroundColor: const Color(0xFFDC2626),
                                        ),
                                      );
                                    }
                                  }
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0284C7),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            elevation: 0,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.event_available_rounded, size: 18),
                              const SizedBox(width: 8),
                              Text(
                                isSaving
                                    ? AppTranslations.pick(
                                        lang,
                                        en: 'Creating...',
                                        mr: 'तयार होत आहे...',
                                        hi: 'बनाया जा रहा है...',
                                      )
                                    : AppTranslations.pick(
                                        lang,
                                        en: 'Create Event',
                                        mr: 'कार्यक्रम तयार करा',
                                        hi: 'कार्यक्रम बनाएं',
                                      ),
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                            ],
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
      ),
    ).whenComplete(() {
      modalAlive = false;
      draft.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final filtered = _filteredEvents;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0xFF0284C7),
        statusBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: const Color(0xFFF8FAFC),
        drawer: const NagarsevakAppDrawer(),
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
                  en: 'Events & Invites',
                  mr: 'कार्यक्रम व निमंत्रणे',
                  hi: 'कार्यक्रम एवं निमंत्रण',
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
                  en: 'Public programs, festival pandal visits and invitations',
                  mr: 'सार्वजनिक कार्यक्रम, उत्सव भेटी व निमंत्रण व्यवस्थापन',
                  hi: 'सार्वजनिक कार्यक्रम, उत्सव भेंट और निमंत्रण प्रबंधन',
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
            // Pinned Compact Search & Dropdown Filter Header
            _buildPinnedFiltersHeader(filtered, lang),

            Expanded(
              child: _isLoading
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: AppShimmerList(count: 6),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadEvents,
                      color: const Color(0xFF0284C7),
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 80),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Events Cards View
                            _buildGridCardsView(_visibleEvents, lang),

                            if (!_isLoading && filtered.isNotEmpty)
                              AppLoadMoreFooter(
                                currentCount: _visibleEvents.length,
                                totalCount: filtered.length,
                                pageSize: 20,
                                onLoadMore: () {
                                  setState(() => _displayedLimit += 20);
                                },
                                label: AppTranslations.pick(
                                  lang,
                                  en: 'events',
                                  mr: 'कार्यक्रम',
                                  hi: 'कार्यक्रम',
                                ),
                                isMarathi: lang == 'mr',
                              ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _showCreateEventDialog,
          backgroundColor: const Color(0xFF0284C7),
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add_rounded),
          label: Text(
            AppTranslations.pick(
              lang,
              en: 'New Event',
              mr: 'नवीन कार्यक्रम',
              hi: 'नया कार्यक्रम',
            ),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }

  Widget _buildPinnedFiltersHeader(List<EventModel> filtered, String lang) {
    final categoryOptions = _eventCategoryOptions(lang);
    final selectedCatLabel = categoryOptions
        .firstWhere(
          (e) => e.$1 == _selectedCategory,
          orElse: () => categoryOptions.first,
        )
        .$2;

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        children: [
          // Row 1: Search Input + PDF Download Icon
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: TextField(
                    controller: _searchCtrl,
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: AppTranslations.pick(
                        lang,
                        en: 'Search by title, location or description...',
                        mr: 'शीर्षक, ठिकाण किंवा वर्णनाने शोधा...',
                        hi: 'शीर्षक, स्थान या विवरण से खोजें...',
                      ),
                      hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                      prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF94A3B8)),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close, size: 16, color: Color(0xFF64748B)),
                              onPressed: () => setState(() {
                                _searchCtrl.clear();
                                _displayedLimit = 20;
                              }),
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
                    onChanged: (_) => setState(() => _displayedLimit = 20),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              AppPdfButton.icon(
                tooltip: AppTranslations.getDownloadReport(lang),
                onPressed: () => EventReportGenerator.generateAndPrintReport(
                  events: filtered,
                  lang: lang,
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // Row 2: Event Type Dropdown + Area Dropdown side-by-side
          Row(
            children: [
              Expanded(
                child: AppDropdown<String>(
                  title: AppTranslations.pick(
                    lang,
                    en: 'Filter by Event Type',
                    mr: 'कार्यक्रमाचा प्रकार निवडा',
                    hi: 'कार्यक्रम प्रकार चुनें',
                  ),
                  value: categoryOptions.any((e) => e.$1 == _selectedCategory)
                      ? _selectedCategory
                      : 'all',
                  height: 38,
                  isExpanded: true,
                  backgroundColor: const Color(0xFFF8FAFC),
                  borderColor: const Color(0xFFE2E8F0),
                  prefixIcon: const Icon(
                    Icons.event_note_outlined,
                    size: 15,
                    color: Color(0xFF0284C7),
                  ),
                  items: categoryOptions.map((opt) {
                    return DropdownMenuItem(
                      value: opt.$1,
                      child: Text(
                        opt.$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedCategory = val;
                        _displayedLimit = 20;
                      });
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppDropdown<String>(
                  title: AppTranslations.pick(
                    lang,
                    en: 'Filter by Area',
                    mr: 'परिसर निवडा',
                    hi: 'क्षेत्र चुनें',
                  ),
                  value: _allAreas.contains(_selectedArea) ? _selectedArea : 'all',
                  height: 38,
                  isExpanded: true,
                  backgroundColor: const Color(0xFFF8FAFC),
                  borderColor: const Color(0xFFE2E8F0),
                  prefixIcon: const Icon(
                    Icons.location_on_outlined,
                    size: 15,
                    color: Color(0xFF0284C7),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'all',
                      child: Text(
                        AppTranslations.getAllAreas(lang),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                    ..._allAreas.map(
                      (a) => DropdownMenuItem(
                        value: a,
                        child: AppTranslatedText(
                          AppTranslations.getAreaName(a, lang),
                          targetLanguage: lang,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ),
                  ],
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

          // Active Filter Chips Bar
          if (_hasActiveFilters) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (_selectedCategory != 'all')
                    AppActiveFilterChip(
                      label: selectedCatLabel,
                      lang: lang,
                      onDelete: () => setState(() {
                        _selectedCategory = 'all';
                        _displayedLimit = 20;
                      }),
                    ),
                  if (_selectedArea != 'all')
                    AppActiveFilterChip(
                      label: _selectedArea,
                      prefix: '${AppTranslations.pick(lang, en: "Area", mr: "परिसर", hi: "क्षेत्र")}: ',
                      translateDynamic: true,
                      lang: lang,
                      onDelete: () => setState(() {
                        _selectedArea = 'all';
                        _displayedLimit = 20;
                      }),
                    ),
                  if (_searchCtrl.text.trim().isNotEmpty)
                    AppActiveFilterChip(
                      label: _searchCtrl.text.trim(),
                      prefix: '${AppTranslations.pick(lang, en: "Search", mr: "शोध", hi: "खोज")}: ',
                      lang: lang,
                      onDelete: () => setState(() {
                        _searchCtrl.clear();
                        _displayedLimit = 20;
                      }),
                    ),
                  InkWell(
                    onTap: _clearAllFilters,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: Text(
                        AppTranslations.pick(
                          lang,
                          en: 'Clear all',
                          mr: 'सर्व काढा',
                          hi: 'सभी हटाएं',
                        ),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0284C7),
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
    );
  }

  // ==========================================
  // VIEW MODE 1: GRID / STREAM CARDS
  // ==========================================
  Widget _buildGridCardsView(List<EventModel> events, String lang) {
    if (events.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 40),
        alignment: Alignment.center,
        child: Column(
          children: [
            Icon(Icons.event_busy_rounded, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 10),
            Text(
              AppTranslations.pick(
                lang,
                en: 'No events found.',
                mr: 'कोणतेही कार्यक्रम आढळले नाहीत.',
                hi: 'कोई कार्यक्रम नहीं मिला।',
              ),
              style: const TextStyle(fontSize: 14, color: Color(0xFF64748B)),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: events.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (ctx, idx) {
        final event = events[idx];
        return _buildEventCard(event, lang);
      },
    );
  }

  Widget _buildEventCard(EventModel event, String lang) {
    final rawTitle =
        lang == 'mr' && event.titleMr.isNotEmpty ? event.titleMr : event.title;
    final rawLoc =
        lang == 'mr' && event.locationMr.isNotEmpty ? event.locationMr : event.location;
    final goingLabel = AppTranslations.pick(
      lang,
      en: 'Going',
      mr: 'येणार',
      hi: 'उपस्थित',
    );
    final responsesLabel = AppTranslations.pick(
      lang,
      en: 'Responses',
      mr: 'प्रतिसाद',
      hi: 'प्रतिक्रियाएं',
    );
    return InkWell(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => EventDetailScreen(event: event)),
        );
        _loadEvents();
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.02),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Date Block + Title & Details
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Date Block
                Container(
                  width: 58,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                    color: event.type.color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: event.type.color.withOpacity(0.25)),
                  ),
                  child: Column(
                    children: [
                      Text(
                        event.monthShortFor(lang),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: event.type.color,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        event.dayNumFor(lang),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: event.type.color,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),

                // Title & Tags
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: event.type.color.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(event.type.icon, size: 10, color: event.type.color),
                                  const SizedBox(width: 3),
                                  Flexible(
                                    child: Text(
                                      event.type.title(lang),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: event.type.color,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: AppTranslatedText(
                                AppTranslations.getAreaName(event.area, lang),
                                targetLanguage: lang,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 10, color: Color(0xFF475569)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            event.isCompleted
                                ? AppTranslations.getStatus('Completed', lang)
                                : AppTranslations.pick(
                                    lang,
                                    en: 'Upcoming',
                                    mr: 'आगामी',
                                    hi: 'आगामी',
                                  ),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: event.isCompleted ? const Color(0xFF0369A1) : const Color(0xFF334155),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      AppTranslatedText(
                        rawTitle,
                        targetLanguage: lang,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                          height: 1.25,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),

            // Time & Location Row
            Row(
              children: [
                const Icon(Icons.access_time_rounded, size: 13, color: Color(0xFF64748B)),
                const SizedBox(width: 4),
                AppTranslatedText(
                  AppTranslations.formatDigits(event.eventTime, lang),
                  targetLanguage: lang,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
                const SizedBox(width: 12),
                const Icon(Icons.location_on_outlined, size: 13, color: Color(0xFF64748B)),
                const SizedBox(width: 4),
                Expanded(
                  child: AppTranslatedText(
                    rawLoc,
                    targetLanguage: lang,
                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 6),

            // Description Snippet
            AppTranslatedText(
              event.description,
              targetLanguage: lang,
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B), height: 1.35),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),

            const SizedBox(height: 12),
            const Divider(height: 1, color: Color(0xFFF1F5F9)),
            const SizedBox(height: 10),

            // RSVP Summary + Action Buttons: Send Invites & View RSVPs
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0F2FE),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${AppTranslations.formatDigits(event.goingCount, lang)} $goingLabel • ${AppTranslations.formatDigits(event.totalRsvps, lang)} $responsesLabel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0369A1),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    // Send Invites Button
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          await EventInviteModal.show(context, event);
                          _loadEvents();
                        },
                        icon: const Icon(Icons.send_rounded, size: 13),
                        label: Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Send Invites',
                            mr: 'निमंत्रण पाठवा',
                            hi: 'निमंत्रण भेजें',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                          minimumSize: const Size(0, 36),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          elevation: 0,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // View RSVPs Button
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => EventDetailScreen(event: event)),
                          );
                          _loadEvents();
                        },
                        icon: const Icon(Icons.people_outline_rounded, size: 13),
                        label: Text(
                          AppTranslations.pick(
                            lang,
                            en: 'View RSVPs',
                            mr: 'उपस्थिती पहा',
                            hi: 'RSVP देखें',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0284C7),
                          side: const BorderSide(color: Color(0xFF0284C7)),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                          minimumSize: const Size(0, 36),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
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
  }
}
