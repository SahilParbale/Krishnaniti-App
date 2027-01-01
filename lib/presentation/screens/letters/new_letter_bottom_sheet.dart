import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/localization/app_translations.dart';
import '../../../core/services/form_draft_service.dart';
import '../../../core/services/translation_service.dart';
import '../../../core/services/ward_setup_service.dart';
import '../../../data/models/voter_model.dart';
import '../../../data/repositories/letters_repository.dart';
import '../../../data/repositories/voters_repository.dart';
import '../../providers/auth_provider.dart';
import '../../providers/language_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../widgets/app_image_picker.dart';
import '../../widgets/app_modal_sheet.dart';
import '../../widgets/app_required_fields_dialog.dart';
import 'letter_form_constants.dart';
import '../../../data/models/letter_type_model.dart';
import '../../widgets/app_dropdown.dart';

/// Modal Bottom Sheet that slides up from the bottom with downward-dismiss capability,
/// matching the EXACT form fields, labels, placeholders, and structure of Nagarsevak-Managment
/// (LetterForm.tsx & IncomingLetterUpload.tsx).
class NewLetterBottomSheet extends ConsumerStatefulWidget {
  final String initialTab; // 'outgoing' | 'incoming'
  final String? prefillVoterId;
  final String? prefillVoterName;

  const NewLetterBottomSheet({
    super.key,
    this.initialTab = 'outgoing',
    this.prefillVoterId,
    this.prefillVoterName,
  });

  static Future<bool?> show(
    BuildContext context, {
    String initialTab = 'outgoing',
    String? prefillVoterId,
    String? prefillVoterName,
  }) {
    final isDesktop = MediaQuery.of(context).size.width >= 768;
    if (isDesktop) {
      return showDialog<bool>(
        context: context,
        barrierDismissible: true,
        barrierColor: Colors.black.withValues(alpha: 0.45),
        builder: (_) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
          child: Container(
            width: 720,
            constraints: const BoxConstraints(maxHeight: 820),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 36,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: NewLetterBottomSheet(
              initialTab: initialTab,
              prefillVoterId: prefillVoterId,
              prefillVoterName: prefillVoterName,
            ),
          ),
        ),
      );
    }
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (_) => NewLetterBottomSheet(
        initialTab: initialTab,
        prefillVoterId: prefillVoterId,
        prefillVoterName: prefillVoterName,
      ),
    );
  }

  /// Extracts `{{field}}` tokens from a letter template identically to Web `LetterForm.tsx`.
  static List<String> extractTemplateFieldTokens(String? templateContent) {
    if (templateContent == null || templateContent.trim().isEmpty) {
      return const [];
    }
    final matches = RegExp(r'\{\{\s*([^}]+)\s*\}\}').allMatches(templateContent);
    final seen = <String>{};
    final result = <String>[];
    for (final m in matches) {
      final token = (m.group(1) ?? '').trim();
      if (token.isNotEmpty && seen.add(token)) {
        result.add(token);
      }
    }
    return result;
  }

  static const Set<String> _standardTemplateFields = {
    'name',
    'address',
    'subject',
    'purpose',
    'date',
    'mobile',
    'text',
  };

  @override
  ConsumerState<NewLetterBottomSheet> createState() =>
      _NewLetterBottomSheetState();
}

class _NewLetterBottomSheetState extends ConsumerState<NewLetterBottomSheet> {
  late String _activeTab; // 'outgoing' | 'incoming'

  // Linked Voter
  String? _selectedVoterId;
  String? _linkedVoterDisplay;

  // Outgoing Form Controllers (matching LetterForm.tsx)
  final _firstNameCtrl = TextEditingController();
  final _middleNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController(text: '+91 ');
  String _selectedGender = '';
  String _selectedLetterType = 'Residential Certificate';
  List<LetterTypeModel> _dbLetterTypes = [];
  List<String> _templateFields = [];

  final _areaCtrl = TextEditingController();
  final _subjectCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _purposeCtrl = TextEditingController();

  // Dynamic Additional Details Controllers & Keys (matching LetterForm.tsx lines 600-628)
  final Map<String, TextEditingController> _dynamicControllers = {};
  List<String> _activeDynamicFieldKeys = [];

  // Incoming Form Controllers (matching IncomingLetterUpload.tsx)
  final _incomingTitleCtrl = TextEditingController();
  final _incomingDescCtrl = TextEditingController();
  final _incomingAreaCtrl = TextEditingController();
  final _bearerFirstNameCtrl = TextEditingController();
  final _bearerMiddleNameCtrl = TextEditingController();
  final _bearerLastNameCtrl = TextEditingController();
  final _bearerMobileCtrl = TextEditingController(text: '+91 ');

  // Attachments (Incoming Letters)
  List<XFile> _pickedFiles = const [];

  bool _isSubmitting = false;
  bool _isRestoringDraft = false;
  bool _submittedSuccessfully = false;
  bool _lastHasAnyDraft = false;
  final Map<String, String> _pendingDynamicValues = {};
  final DraftDebouncer _draftDebouncer = DraftDebouncer();
  String? _cachedTenantId;

  String? get _activeTenantId =>
      _cachedTenantId = ref.read(tenantProvider).tenant?.id;

  String _draftKeyForTab(String tab) =>
      tab == 'outgoing' ? 'letter_outgoing_form' : 'letter_incoming_form';

  bool get _hasAnyDraft {
    if (_activeTab == 'outgoing') {
      return _firstNameCtrl.text.isNotEmpty ||
          _middleNameCtrl.text.isNotEmpty ||
          _lastNameCtrl.text.isNotEmpty ||
          (_mobileCtrl.text.isNotEmpty && _mobileCtrl.text != '+91 ') ||
          _selectedGender.isNotEmpty ||
          _selectedVoterId != null ||
          _subjectCtrl.text.isNotEmpty ||
          _addressCtrl.text.isNotEmpty ||
          _purposeCtrl.text.isNotEmpty ||
          _areaCtrl.text.isNotEmpty ||
          _dynamicControllers.values.any((c) => c.text.isNotEmpty);
    } else {
      return _incomingTitleCtrl.text.isNotEmpty ||
          _incomingDescCtrl.text.isNotEmpty ||
          _incomingAreaCtrl.text.isNotEmpty ||
          _bearerFirstNameCtrl.text.isNotEmpty ||
          _bearerMiddleNameCtrl.text.isNotEmpty ||
          _bearerLastNameCtrl.text.isNotEmpty ||
          (_bearerMobileCtrl.text.isNotEmpty && _bearerMobileCtrl.text != '+91 ') ||
          _pickedFiles.isNotEmpty;
    }
  }

  Map<String, dynamic> _serializeDraftForTab(String tab) {
    if (tab == 'outgoing') {
      final dyn = <String, String>{};
      _pendingDynamicValues.forEach((k, v) {
        if (v.isNotEmpty) dyn[k] = v;
      });
      _dynamicControllers.forEach((k, ctrl) {
        if (ctrl.text.isNotEmpty) dyn[k] = ctrl.text;
      });
      return {
        'selectedVoterId': _selectedVoterId,
        'linkedVoterDisplay': _linkedVoterDisplay,
        'firstName': _firstNameCtrl.text,
        'middleName': _middleNameCtrl.text,
        'lastName': _lastNameCtrl.text,
        'mobile': _mobileCtrl.text,
        'gender': _selectedGender,
        'letterType': _selectedLetterType,
        'area': _areaCtrl.text,
        'subject': _subjectCtrl.text,
        'address': _addressCtrl.text,
        'purpose': _purposeCtrl.text,
        'dynamicFields': dyn,
      };
    }
    return {
      'title': _incomingTitleCtrl.text,
      'description': _incomingDescCtrl.text,
      'area': _incomingAreaCtrl.text,
      'bearerFirstName': _bearerFirstNameCtrl.text,
      'bearerMiddleName': _bearerMiddleNameCtrl.text,
      'bearerLastName': _bearerLastNameCtrl.text,
      'bearerMobile': _bearerMobileCtrl.text,
      'mediaFiles': FormDraftService.serializeXFiles(_pickedFiles),
    };
  }

  bool _draftMapHasContent(String tab, Map<String, dynamic> map) {
    if (tab == 'outgoing') {
      final mob = map['mobile']?.toString() ?? '';
      final dyn = map['dynamicFields'];
      final hasDyn = dyn is Map && dyn.values.any((v) => v.toString().isNotEmpty);
      return (map['selectedVoterId']?.toString().isNotEmpty ?? false) ||
          (map['firstName']?.toString().isNotEmpty ?? false) ||
          (map['middleName']?.toString().isNotEmpty ?? false) ||
          (map['lastName']?.toString().isNotEmpty ?? false) ||
          (mob.isNotEmpty && mob != '+91 ') ||
          (map['gender']?.toString().isNotEmpty ?? false) ||
          (map['area']?.toString().isNotEmpty ?? false) ||
          (map['subject']?.toString().isNotEmpty ?? false) ||
          (map['address']?.toString().isNotEmpty ?? false) ||
          (map['purpose']?.toString().isNotEmpty ?? false) ||
          hasDyn;
    }
    final mob = map['bearerMobile']?.toString() ?? '';
    final media = map['mediaFiles'];
    final hasMedia = media is List && media.isNotEmpty;
    return hasMedia ||
        (map['title']?.toString().isNotEmpty ?? false) ||
        (map['description']?.toString().isNotEmpty ?? false) ||
        (map['area']?.toString().isNotEmpty ?? false) ||
        (map['bearerFirstName']?.toString().isNotEmpty ?? false) ||
        (map['bearerMiddleName']?.toString().isNotEmpty ?? false) ||
        (map['bearerLastName']?.toString().isNotEmpty ?? false) ||
        (mob.isNotEmpty && mob != '+91 ');
  }

  void _onDraftTextChanged() {
    if (_isRestoringDraft || !mounted) return;
    final nowHasDraft = _hasAnyDraft;
    if (nowHasDraft != _lastHasAnyDraft) {
      setState(() => _lastHasAnyDraft = nowHasDraft);
    }
    _scheduleSaveDraft();
  }

  void _scheduleSaveDraft() {
    if (_isRestoringDraft || _submittedSuccessfully) return;
    final tab = _activeTab;
    final tenantId = _activeTenantId;
    final payload = _serializeDraftForTab(tab);
    final hasContent = _draftMapHasContent(tab, payload);
    _draftDebouncer.schedule(() {
      FormDraftService.saveDraft(
        _draftKeyForTab(tab),
        payload,
        tenantId: tenantId,
        hasContent: hasContent,
      );
    });
  }

  Future<void> _saveDraftNow(String tab, {String? tenantId}) async {
    _draftDebouncer.cancel();
    if (_submittedSuccessfully) return;
    final payload = _serializeDraftForTab(tab);
    final hasContent = _draftMapHasContent(tab, payload);
    await FormDraftService.saveDraft(
      _draftKeyForTab(tab),
      payload,
      tenantId: tenantId ?? _activeTenantId,
      hasContent: hasContent,
    );
  }

  Future<void> _restoreDraftForTab(String tab) async {
    final saved = await FormDraftService.loadDraft(
      _draftKeyForTab(tab),
      tenantId: _activeTenantId,
    );
    if (!mounted || saved == null || _activeTab != tab) return;

    _isRestoringDraft = true;
    try {
      if (tab == 'outgoing') {
        final savedType = saved['letterType']?.toString() ?? '';
        final nextType =
            savedType.isNotEmpty ? savedType : _selectedLetterType;
        final dynRaw = saved['dynamicFields'];
        _pendingDynamicValues.clear();
        if (dynRaw is Map) {
          dynRaw.forEach((k, v) {
            _pendingDynamicValues[k.toString()] = v?.toString() ?? '';
          });
        }
        setState(() {
          if (widget.prefillVoterId == null) {
            final vId = saved['selectedVoterId']?.toString();
            final vDisp = saved['linkedVoterDisplay']?.toString();
            _selectedVoterId = (vId != null && vId.isNotEmpty) ? vId : null;
            _linkedVoterDisplay =
                (vDisp != null && vDisp.isNotEmpty) ? vDisp : null;
            _firstNameCtrl.text = saved['firstName']?.toString() ?? '';
            _middleNameCtrl.text = saved['middleName']?.toString() ?? '';
            _lastNameCtrl.text = saved['lastName']?.toString() ?? '';
            final mob = saved['mobile']?.toString() ?? '+91 ';
            _mobileCtrl.text = mob.isNotEmpty ? mob : '+91 ';
          }
          _selectedGender = saved['gender']?.toString() ?? '';
          _selectedLetterType = nextType;
          _areaCtrl.text = saved['area']?.toString() ?? '';
          _subjectCtrl.text = saved['subject']?.toString() ?? '';
          _addressCtrl.text = saved['address']?.toString() ?? '';
          _purposeCtrl.text = saved['purpose']?.toString() ?? '';
        });
        _syncDynamicFields(nextType);
        _dynamicControllers.forEach((k, ctrl) {
          if (_pendingDynamicValues.containsKey(k)) {
            ctrl.text = _pendingDynamicValues[k] ?? '';
          }
        });
      } else {
        setState(() {
          _incomingTitleCtrl.text = saved['title']?.toString() ?? '';
          _incomingDescCtrl.text = saved['description']?.toString() ?? '';
          _incomingAreaCtrl.text = saved['area']?.toString() ?? '';
          _bearerFirstNameCtrl.text = saved['bearerFirstName']?.toString() ?? '';
          _bearerMiddleNameCtrl.text =
              saved['bearerMiddleName']?.toString() ?? '';
          _bearerLastNameCtrl.text = saved['bearerLastName']?.toString() ?? '';
          final mob = saved['bearerMobile']?.toString() ?? '+91 ';
          _bearerMobileCtrl.text = mob.isNotEmpty ? mob : '+91 ';
          _pickedFiles = FormDraftService.restoreXFiles(saved['mediaFiles']);
        });
      }
      if (mounted) {
        setState(() => _lastHasAnyDraft = _hasAnyDraft);
      }
    } finally {
      _isRestoringDraft = false;
    }
  }

  Future<void> _switchTab(String nextTab) async {
    if (_activeTab == nextTab) return;
    await _saveDraftNow(_activeTab);
    if (!mounted) return;
    _isRestoringDraft = true;
    setState(() {
      _activeTab = nextTab;
      _pickedFiles = const [];
      _lastHasAnyDraft = _hasAnyDraft;
    });
    _isRestoringDraft = false;
    HapticFeedback.selectionClick();
    await _restoreDraftForTab(nextTab);
  }

  @override
  void initState() {
    super.initState();
    _cachedTenantId = ref.read(tenantProvider).tenant?.id;
    _activeTab = widget.initialTab == 'incoming' ? 'incoming' : 'outgoing';
    _syncDynamicFields(_selectedLetterType);

    if (widget.prefillVoterId != null) {
      _selectedVoterId = widget.prefillVoterId;
      _linkedVoterDisplay = widget.prefillVoterName;
      if (widget.prefillVoterName != null) {
        _splitAndFillName(widget.prefillVoterName!);
      }
    }

    for (final ctrl in [
      _firstNameCtrl,
      _middleNameCtrl,
      _lastNameCtrl,
      _mobileCtrl,
      _areaCtrl,
      _subjectCtrl,
      _addressCtrl,
      _purposeCtrl,
      _incomingTitleCtrl,
      _incomingDescCtrl,
      _incomingAreaCtrl,
      _bearerFirstNameCtrl,
      _bearerMiddleNameCtrl,
      _bearerLastNameCtrl,
      _bearerMobileCtrl,
    ]) {
      ctrl.addListener(_onDraftTextChanged);
    }

    _loadLetterTypes();
    Future.microtask(() => _restoreDraftForTab(_activeTab));
  }

  @override
  void dispose() {
    if (!_submittedSuccessfully && !_isRestoringDraft) {
      final tab = _activeTab;
      final tenantId = _cachedTenantId;
      final payload = _serializeDraftForTab(tab);
      final hasContent = _draftMapHasContent(tab, payload);
      FormDraftService.saveDraft(
        _draftKeyForTab(tab),
        payload,
        tenantId: tenantId,
        hasContent: hasContent,
      );
    }
    _draftDebouncer.dispose();
    _firstNameCtrl.dispose();
    _middleNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _mobileCtrl.dispose();
    _areaCtrl.dispose();
    _subjectCtrl.dispose();
    _addressCtrl.dispose();
    _purposeCtrl.dispose();
    for (final c in _dynamicControllers.values) {
      c.dispose();
    }
    _incomingTitleCtrl.dispose();
    _incomingDescCtrl.dispose();
    _incomingAreaCtrl.dispose();
    _bearerFirstNameCtrl.dispose();
    _bearerMiddleNameCtrl.dispose();
    _bearerLastNameCtrl.dispose();
    _bearerMobileCtrl.dispose();
    super.dispose();
  }


  Future<void> _loadLetterTypes() async {
    try {
      final repo = ref.read(lettersRepoProvider);
      final types = await repo.getLetterTypes();
      if (!mounted || types.isEmpty) return;

      final isAmdar = ref.read(currentUserProvider)?.role == 'amdar';
      final filtered = types.where((t) {
        final name = t.name.toLowerCase();
        final marathi = (t.nameMarathi ?? '').toLowerCase();
        final isAmdarTemplate = name.contains('amdar') ||
            marathi.contains('amdar') ||
            marathi.contains('आमदार');
        if (isAmdarTemplate && !isAmdar) return false;
        return true;
      }).toList();

      if (filtered.isEmpty) return;

      setState(() {
        _dbLetterTypes = filtered;
        final hasCurrent = filtered.any((t) => t.name == _selectedLetterType);
        if (!hasCurrent) {
          _selectedLetterType = filtered.first.name;
        }
      });
      _syncDynamicFields(_selectedLetterType);
    } catch (_) {}
  }

  List<DropdownMenuItem<String>> _buildLetterTypeDropdownItems(String lang) {
    final setupTypes = ref.watch(wardSetupProvider).letterTypes;
    if (_dbLetterTypes.isNotEmpty) {
      final optionsMap = <String, ({LetterTypeOption option, bool isFromDb})>{};
      final knownByKey = {for (final opt in kLetterTypeOptions) opt.key: opt};

      for (final dbType in _dbLetterTypes) {
        final existing = knownByKey[dbType.name];
        optionsMap[dbType.name] = (
          option: LetterTypeOption(
            key: dbType.name,
            en: existing?.en ?? dbType.name,
            mr: dbType.nameMarathi?.isNotEmpty == true
                ? dbType.nameMarathi!
                : (existing?.mr ?? dbType.name),
            hi: existing?.hi ?? dbType.name,
          ),
          isFromDb: existing == null,
        );
      }

      for (final custom in setupTypes) {
        final clean = custom.trim();
        if (clean.isEmpty || optionsMap.containsKey(clean)) continue;
        final existing = knownByKey[clean];
        optionsMap[clean] = (
          option: LetterTypeOption(
            key: clean,
            en: existing?.en ?? clean,
            mr: existing?.mr ?? clean,
            hi: existing?.hi ?? clean,
          ),
          isFromDb: existing == null,
        );
      }

      return optionsMap.values.map((entry) {
        final t = entry.option;
        final label = t.getLabel(lang);
        return DropdownMenuItem<String>(
          value: t.key,
          child: entry.isFromDb
              ? AppTranslatedText(
                  label,
                  targetLanguage: lang,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                )
              : Text(label, overflow: TextOverflow.ellipsis),
        );
      }).toList();
    }

    final seen = <String>{for (final t in kLetterTypeOptions) t.key};
    return [
      ...kLetterTypeOptions.map((t) {
        return DropdownMenuItem<String>(
          value: t.key,
          child: Text(t.getLabel(lang), overflow: TextOverflow.ellipsis),
        );
      }),
      ...setupTypes
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty && seen.add(e))
          .map((custom) => DropdownMenuItem<String>(
                value: custom,
                child: AppTranslatedText(
                  custom,
                  targetLanguage: lang,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              )),
    ];
  }

  void _splitAndFillName(String fullName) {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    if (_activeTab == 'outgoing') {
      if (parts.isNotEmpty) _firstNameCtrl.text = parts[0];
      if (parts.length == 2) {
        _lastNameCtrl.text = parts[1];
      } else if (parts.length >= 3) {
        _middleNameCtrl.text = parts[1];
        _lastNameCtrl.text = parts.sublist(2).join(' ');
      }
    } else {
      if (parts.isNotEmpty) _bearerFirstNameCtrl.text = parts[0];
      if (parts.length == 2) {
        _bearerLastNameCtrl.text = parts[1];
      } else if (parts.length >= 3) {
        _bearerMiddleNameCtrl.text = parts[1];
        _bearerLastNameCtrl.text = parts.sublist(2).join(' ');
      }
    }
  }

  void _handleVoterSelected(VoterModel voter) {
    final name = voter.nameEnglish.isNotEmpty ? voter.nameEnglish : voter.nameMarathi;
    setState(() {
      _selectedVoterId = voter.id;
      _linkedVoterDisplay = name;
      _splitAndFillName(name);

      final mob = voter.mobile;
      if (_activeTab == 'outgoing') {
        if (mob != null && mob.isNotEmpty) {
          _mobileCtrl.text = mob.startsWith('+91') ? mob : '+91 $mob';
        }
        if (voter.address.isNotEmpty) {
          _addressCtrl.text = voter.address;
          _areaCtrl.text = voter.address;
        }
        if (voter.gender.toUpperCase() == 'M') {
          _selectedGender = 'Male';
        } else if (voter.gender.toUpperCase() == 'F') {
          _selectedGender = 'Female';
        }
      } else {
        if (mob != null && mob.isNotEmpty) {
          _bearerMobileCtrl.text = mob.startsWith('+91') ? mob : '+91 $mob';
        }
        if (voter.address.isNotEmpty) {
          _incomingAreaCtrl.text = voter.address;
        }
      }
    });
    HapticFeedback.lightImpact();
    _scheduleSaveDraft();
  }

  void _clearLinkedVoter() {
    setState(() {
      _selectedVoterId = null;
      _linkedVoterDisplay = null;
      if (_activeTab == 'outgoing') {
        _firstNameCtrl.clear();
        _middleNameCtrl.clear();
        _lastNameCtrl.clear();
        _mobileCtrl.text = '+91 ';
        _addressCtrl.clear();
        _areaCtrl.clear();
      } else {
        _bearerFirstNameCtrl.clear();
        _bearerMiddleNameCtrl.clear();
        _bearerLastNameCtrl.clear();
        _bearerMobileCtrl.text = '+91 ';
        _incomingAreaCtrl.clear();
      }
    });
    _scheduleSaveDraft();
  }

  void _handleClearAllDrafts() {
    final lang = ref.read(appLanguageProvider);
    _draftDebouncer.cancel();
    _isRestoringDraft = true;
    setState(() {
      _selectedVoterId = null;
      _linkedVoterDisplay = null;
      if (_activeTab == 'outgoing') {
        _firstNameCtrl.clear();
        _middleNameCtrl.clear();
        _lastNameCtrl.clear();
        _mobileCtrl.text = '+91 ';
        _selectedGender = '';
        _areaCtrl.clear();
        _subjectCtrl.clear();
        _addressCtrl.clear();
        _purposeCtrl.clear();
        _pendingDynamicValues.clear();
        for (final c in _dynamicControllers.values) {
          c.clear();
        }
      } else {
        _incomingTitleCtrl.clear();
        _incomingDescCtrl.clear();
        _incomingAreaCtrl.clear();
        _bearerFirstNameCtrl.clear();
        _bearerMiddleNameCtrl.clear();
        _bearerLastNameCtrl.clear();
        _bearerMobileCtrl.text = '+91 ';
        _pickedFiles = const [];
      }
      _lastHasAnyDraft = false;
    });
    _isRestoringDraft = false;
    FormDraftService.clearDraft(_draftKeyForTab(_activeTab), tenantId: _activeTenantId);
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppTranslations.pick(
            lang,
            en: 'Draft cleared',
            mr: 'मसुदा साफ केला',
            hi: 'ड्राफ्ट साफ़ किया गया',
          ),
        ),
        backgroundColor: const Color(0xFF64748B),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Future<void> _handleSubmit() async {
    final lang = ref.read(appLanguageProvider);
    if (_activeTab == 'outgoing') {
      final fName = _firstNameCtrl.text.trim();
      final lName = _lastNameCtrl.text.trim();
      final fullName = [fName, _middleNameCtrl.text.trim(), lName].where((s) => s.isNotEmpty).join(' ');
      final rawMobile = _mobileCtrl.text.trim();
      final mobile = (rawMobile == '+91' || rawMobile == '+91 ') ? '' : rawMobile;

      final needsAddress =
          _templateFields.contains('address') || _templateFields.contains('text');
      final Map<String, dynamic> additionalDetails = {};
      final checks = <RequiredFieldCheck>[
        RequiredFieldCheck(
          AppTranslations.pick(lang, en: 'First Name', mr: 'पहिले नाव', hi: 'पहला नाम'),
          fName.isEmpty,
        ),
        RequiredFieldCheck(
          AppTranslations.pick(lang, en: 'Last Name', mr: 'आडनाव', hi: 'उपनाम'),
          lName.isEmpty,
        ),
        RequiredFieldCheck(
          AppTranslations.pick(lang, en: 'Mobile Number', mr: 'मोबाईल नंबर', hi: 'मोबाइल नंबर'),
          mobile.isEmpty,
        ),
        RequiredFieldCheck(
          AppTranslations.pick(lang, en: 'Gender', mr: 'लिंग', hi: 'लिंग'),
          _selectedGender.isEmpty,
        ),
        RequiredFieldCheck(
          AppTranslations.pick(lang, en: 'Area', mr: 'क्षेत्र / परिसर', hi: 'क्षेत्र / परिसर'),
          _areaCtrl.text.trim().isEmpty,
        ),
        if (needsAddress)
          RequiredFieldCheck(
            AppTranslations.pick(lang, en: 'Address / Details', mr: 'पत्ता / तपशील', hi: 'पता / विवरण'),
            _addressCtrl.text.trim().isEmpty,
          ),
      ];
      for (final key in _activeDynamicFieldKeys) {
        final ctrl = _dynamicControllers[key];
        final val = ctrl?.text.trim() ?? '';
        final meta = kDynamicFieldDefinitions[key];
        final fieldLabel = meta?.getLabel(lang) ?? key.replaceAll('_', ' ');
        checks.add(RequiredFieldCheck(fieldLabel, val.isEmpty));
        if (val.isNotEmpty) {
          additionalDetails[key] = val;
        }
      }
      final isValid = await validateAndShowRequiredPopup(
        context,
        lang: lang,
        fields: checks,
      );
      if (!isValid) return;

      setState(() => _isSubmitting = true);
      try {
        final repo = ref.read(lettersRepoProvider);

        await repo.createLetterRequest(
          type: _selectedLetterType,
          name: fullName,
          subject: _subjectCtrl.text.trim(),
          address: _addressCtrl.text.trim(),
          purpose: _purposeCtrl.text.trim(),
          area: _areaCtrl.text.trim(),
          mobile: mobile,
          gender: _selectedGender,
          voterId: _selectedVoterId,
          additionalDetails: additionalDetails,
        );

        _submittedSuccessfully = true;
        await FormDraftService.clearDraft(
          _draftKeyForTab('outgoing'),
          tenantId: _activeTenantId,
        );
        if (mounted) {
          _showToast(
            AppTranslations.pick(
              lang,
              en: 'Letter request created successfully!',
              mr: 'पत्र विनंती यशस्वीरित्या तयार झाली!',
              hi: 'पत्र अनुरोध सफलतापूर्वक बनाया गया!',
            ),
          );
          Navigator.pop(context, true);
        }
      } catch (e) {
        if (mounted) {
          _showToast(
            '${AppTranslations.pick(lang, en: 'Failed to save request', mr: 'विनंती जतन करण्यात अयशस्वी', hi: 'अनुरोध सहेजने में विफल')}: $e',
            isError: true,
          );
        }
      } finally {
        if (mounted) setState(() => _isSubmitting = false);
      }
    } else {
      // Incoming Letter (matching IncomingLetterUpload.tsx)
      final title = _incomingTitleCtrl.text.trim();
      final isIncomingValid = await validateAndShowRequiredPopup(
        context,
        lang: lang,
        fields: [
          RequiredFieldCheck(
            AppTranslations.pick(
              lang,
              en: 'Scan / Photo File (PDF, JPG, PNG)',
              mr: 'स्कॅन केलेले पत्र (PDF, JPG, PNG)',
              hi: 'स्कैन किया गया पत्र (PDF, JPG, PNG)',
            ),
            _pickedFiles.isEmpty,
          ),
          RequiredFieldCheck(
            AppTranslations.pick(lang, en: 'Letter Title', mr: 'पत्राचे शीर्षक', hi: 'पत्र का शीर्षक'),
            title.isEmpty,
          ),
        ],
      );
      if (!isIncomingValid) return;

      final bearerName = [
        _bearerFirstNameCtrl.text.trim(),
        _bearerMiddleNameCtrl.text.trim(),
        _bearerLastNameCtrl.text.trim(),
      ].where((s) => s.isNotEmpty).join(' ');

      final rawMobile = _bearerMobileCtrl.text.trim();
      final bearerMobile = (rawMobile == '+91' || rawMobile == '+91 ') ? '' : rawMobile;

      setState(() => _isSubmitting = true);
      try {
        final repo = ref.read(lettersRepoProvider);
        String fileUrl = '';
        String fileType = 'image/jpeg';
        if (_pickedFiles.isNotEmpty) {
          final firstFile = _pickedFiles.first;
          fileType = firstFile.name.toLowerCase().endsWith('.pdf')
              ? 'application/pdf'
              : 'image/jpeg';
          final isRemote = firstFile.path.startsWith('http://') ||
              firstFile.path.startsWith('https://');
          if (isRemote) {
            fileUrl = firstFile.path;
          } else {
            final bytes = await firstFile.readAsBytes();
            final uploaded = await repo.uploadLetterBytes(
              bytes,
              firstFile.name,
              contentType: fileType,
            );
            if (uploaded == null || uploaded.isEmpty) {
              throw Exception('Failed to upload file: ${firstFile.name}');
            }
            fileUrl = uploaded;
          }
        }

        await repo.uploadIncomingLetter(
          title: title,
          description: _incomingDescCtrl.text.trim(),
          area: _incomingAreaCtrl.text.trim().isNotEmpty ? _incomingAreaCtrl.text.trim() : null,
          receivedDate: DateTime.now(),
          fileUrl: fileUrl,
          fileType: fileType,
          bearerName: bearerName.isNotEmpty ? bearerName : null,
          bearerMobile: bearerMobile.isNotEmpty ? bearerMobile : null,
        );

        _submittedSuccessfully = true;
        await FormDraftService.clearDraft(
          _draftKeyForTab('incoming'),
          tenantId: _activeTenantId,
        );
        if (mounted) {
          _showToast(
            AppTranslations.pick(
              lang,
              en: 'Incoming letter uploaded successfully!',
              mr: 'आवक पत्र यशस्वीरित्या जतन झाले!',
              hi: 'आवक पत्र सफलतापूर्वक अपलोड किया गया!',
            ),
          );
          Navigator.pop(context, true);
        }
      } catch (e) {
        if (mounted) {
          _showToast(
            '${AppTranslations.pick(lang, en: 'Failed to upload letter', mr: 'पत्र अपलोड करण्यात अयशस्वी', hi: 'पत्र अपलोड करने में विफल')}: $e',
            isError: true,
          );
        }
      } finally {
        if (mounted) setState(() => _isSubmitting = false);
      }
    }
  }

  void _showToast(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? const Color(0xFFDC2626) : const Color(0xFF0284C7),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  void _syncDynamicFields(String letterType) {
    LetterTypeModel? matchedDb;
    for (final t in _dbLetterTypes) {
      if (t.name == letterType) {
        matchedDb = t;
        break;
      }
    }

    final extracted = NewLetterBottomSheet.extractTemplateFieldTokens(
      matchedDb?.templateContent,
    );
    final customFields = extracted
        .where((f) => !NewLetterBottomSheet._standardTemplateFields.contains(f))
        .toList();

    // When DB letter_types exist, match Web LetterForm.tsx 1:1 (fields come strictly from template_content).
    // When offline / DB empty, fall back cleanly to kDefaultLetterTypeFields.
    final List<String> resolvedDynamic = _dbLetterTypes.isNotEmpty
        ? customFields
        : (kDefaultLetterTypeFields[letterType] ?? const <String>[]);
    final List<String> resolvedTemplateFields = _dbLetterTypes.isNotEmpty
        ? extracted
        : const <String>['subject', 'address', 'purpose'];

    setState(() {
      _templateFields = resolvedTemplateFields;
      _activeDynamicFieldKeys = List.from(resolvedDynamic);
      for (final key in _activeDynamicFieldKeys) {
        if (!_dynamicControllers.containsKey(key)) {
          final ctrl = TextEditingController(
            text: _pendingDynamicValues[key] ?? '',
          );
          ctrl.addListener(_onDraftTextChanged);
          _dynamicControllers[key] = ctrl;
        } else if (_pendingDynamicValues.containsKey(key) &&
            _dynamicControllers[key]!.text.isEmpty) {
          _dynamicControllers[key]!.text = _pendingDynamicValues[key]!;
        }
      }
    });
  }

  void _openVoterSearchSheet() {
    final isDesktop = MediaQuery.of(context).size.width >= 768;
    if (isDesktop) {
      showDialog(
        context: context,
        barrierDismissible: true,
        barrierColor: Colors.black.withValues(alpha: 0.45),
        builder: (_) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 650, maxHeight: 740),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: _VoterSearchModalSheet(
                onSelect: (voter) {
                  _handleVoterSelected(voter);
                  Navigator.pop(context);
                },
              ),
            ),
          ),
        ),
      );
    } else {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _VoterSearchModalSheet(
          onSelect: (voter) {
            _handleVoterSelected(voter);
            Navigator.pop(context);
          },
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final isDesktop = MediaQuery.of(context).size.width >= 768;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final titleText = _activeTab == 'outgoing'
        ? AppTranslations.pick(lang, en: 'New Letter Request', mr: 'नवीन पत्र विनंती', hi: 'नया पत्र अनुरोध')
        : AppTranslations.pick(lang, en: 'Upload Incoming Letter', mr: 'आवक पत्र अपलोड करा', hi: 'आवक पत्र अपलोड करें');

    final subtitleText = AppTranslations.pick(
      lang,
      en: 'Track and manage official correspondence',
      mr: 'अधिकृत पत्र विनंत्यांचा मागोवा घ्या आणि व्यवस्थापित करा',
      hi: 'आधिकारिक पत्राचार को ट्रैक और प्रबंधित करें',
    );

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.90,
        ),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: isDesktop
              ? BorderRadius.circular(20)
              : const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: isDesktop
              ? null
              : const [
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
            // 1. FIXED STANDARDIZED HEADER
            AppModalHeader(
              icon: _activeTab == 'outgoing' ? Icons.mail_outline_rounded : Icons.move_to_inbox_rounded,
              title: titleText,
              subtitle: subtitleText,
              onClose: () => Navigator.pop(context),
            ),

            // Tab Selector: Outgoing vs Incoming
            _buildTabSelector(lang),

            // Linked voter / Draft autosave status bar
            if (_linkedVoterDisplay != null || _hasAnyDraft)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8FAFC),
                  border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
                ),
                child: Row(
                  children: [
                    if (_linkedVoterDisplay != null) ...[
                      const Icon(Icons.link_rounded, size: 16, color: Color(0xFF0284C7)),
                      const SizedBox(width: 6),
                      Text(
                        AppTranslations.pick(lang, en: 'Linked:', mr: 'जोडलेले मतदार:', hi: 'जुड़ा मतदाता:'),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0369A1)),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: AppTranslatedText(
                          _linkedVoterDisplay!,
                          isName: true,
                          targetLanguage: lang,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0369A1)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: _clearLinkedVoter,
                        child: const Icon(Icons.close_rounded, size: 14, color: Color(0xFF64748B)),
                      ),
                    ],
                    const Spacer(),
                    if (_hasAnyDraft) ...[
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(color: Color(0xFF0284C7), shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        AppTranslations.pick(lang, en: 'Draft autosaved', mr: 'मसुदा सेव्ह केला', hi: 'ड्राफ्ट स्वतः सहेजा गया'),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF0369A1)),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: _handleClearAllDrafts,
                        child: Text(
                          AppTranslations.pick(lang, en: 'Clear draft', mr: 'काढून टाका', hi: 'ड्राफ्ट हटाएँ'),
                          style: const TextStyle(fontSize: 11, color: Color(0xFF475569), decoration: TextDecoration.underline),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

            // 2. SCROLLABLE FORM BODY & SUBMIT BUTTON
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottomInset),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  if (_activeTab == 'outgoing')
                    _buildOutgoingForm(lang)
                  else
                    _buildIncomingForm(lang),

                  const SizedBox(height: 20),

                  // Submit Action Button (Scrolls together with form)
                  _buildSubmitButton(lang),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // TAB SELECTOR: OUTGOING vs INCOMING
  // ---------------------------------------------------------------------------
  Widget _buildTabSelector(String lang) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _TabPill(
              label: AppTranslations.pick(lang, en: 'Outgoing Letters', mr: 'जावक पत्र (Outgoing)', hi: 'जावक पत्र (Outgoing)'),
              icon: Icons.send_rounded,
              isActive: _activeTab == 'outgoing',
              onTap: () => _switchTab('outgoing'),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _TabPill(
              label: AppTranslations.pick(lang, en: 'Incoming Letters', mr: 'आवक पत्र (Incoming)', hi: 'आवक पत्र (Incoming)'),
              icon: Icons.move_to_inbox_rounded,
              isActive: _activeTab == 'incoming',
              onTap: () => _switchTab('incoming'),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 1. OUTGOING LETTER FORM (matching LetterForm.tsx lines 430-639)
  // ---------------------------------------------------------------------------
  Widget _buildOutgoingForm(String lang) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Section 1: Applicant Name & Voter Details
        _CardSection(
          title: AppTranslations.pick(lang, en: 'Applicant Name', mr: 'नाव (अर्जदार)', hi: 'आवेदक का नाम'),
          icon: Icons.person_outline_rounded,
          action: OutlinedButton.icon(
            onPressed: _openVoterSearchSheet,
            icon: const Icon(Icons.search_rounded, size: 15),
            label: Text(AppTranslations.pick(lang, en: 'Search from Voter List', mr: 'मतदार यादीतून शोधा', hi: 'मतदाता सूची से खोजें')),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF0284C7),
              backgroundColor: const Color(0xFFF0F9FF),
              side: const BorderSide(color: Color(0xFFBAE6FD)),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_linkedVoterDisplay != null) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0F9FF),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFBAE6FD)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle_rounded, color: Color(0xFF0284C7), size: 18),
                      const SizedBox(width: 8),
                      Text(
                        AppTranslations.pick(lang, en: 'Linked Voter:', mr: 'जोडलेले मतदार:', hi: 'जुड़ा मतदाता:'),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0369A1)),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: AppTranslatedText(
                          _linkedVoterDisplay!,
                          isName: true,
                          targetLanguage: lang,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0369A1)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 16, color: Color(0xFF0369A1)),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: _clearLinkedVoter,
                      ),
                    ],
                  ),
                ),
              ],
              // 3-Column Name
              Row(
                children: [
                  Expanded(
                    child: _buildTextField(
                      controller: _firstNameCtrl,
                      label: AppTranslations.pick(lang, en: 'First Name', mr: 'पहिले नाव', hi: 'पहला नाम'),
                      placeholder: AppTranslations.pick(lang, en: 'First Name', mr: 'पहिले नाव', hi: 'पहला नाम'),
                      required: true,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildTextField(
                      controller: _middleNameCtrl,
                      label: AppTranslations.pick(lang, en: 'Middle Name', mr: 'मधले नाव', hi: 'मध्य नाम'),
                      placeholder: AppTranslations.pick(lang, en: 'Middle Name', mr: 'मधले नाव', hi: 'मध्य नाम'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildTextField(
                      controller: _lastNameCtrl,
                      label: AppTranslations.pick(lang, en: 'Last Name', mr: 'आडनाव', hi: 'उपनाम'),
                      placeholder: AppTranslations.pick(lang, en: 'Last Name', mr: 'आडनाव', hi: 'उपनाम'),
                      required: true,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Mobile Number
              _buildTextField(
                controller: _mobileCtrl,
                label: AppTranslations.pick(lang, en: 'Mobile Number', mr: 'मोबाईल नंबर', hi: 'मोबाइल नंबर'),
                placeholder: AppTranslations.formatDigits('+91 98765 43210', lang),
                prefixIcon: Icons.phone_rounded,
                keyboardType: TextInputType.phone,
                required: true,
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Section 2: Letter Details (Type, Gender, Area, Subject, Address, Purpose)
        _CardSection(
          title: AppTranslations.pick(lang, en: 'Letter Details', mr: 'पत्राचा तपशील', hi: 'पत्र विवरण'),
          icon: Icons.description_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Row: Gender & Letter Type
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: _buildDropdown(
                      label: AppTranslations.pick(lang, en: 'Gender', mr: 'लिंग', hi: 'लिंग'),
                      value: _selectedGender,
                      required: true,
                      items: [
                        DropdownMenuItem(
                          value: '',
                          child: Text(AppTranslations.pick(lang, en: 'Select', mr: 'निवडा', hi: 'चुनें')),
                        ),
                        ...kGenderOptions.map((g) {
                          return DropdownMenuItem(
                            value: g,
                            child: Text(
                              g == 'Male'
                                  ? AppTranslations.pick(lang, en: 'Male', mr: 'पुरुष', hi: 'पुरुष')
                                  : (g == 'Female'
                                      ? AppTranslations.pick(lang, en: 'Female', mr: 'महिला', hi: 'महिला')
                                      : AppTranslations.pick(lang, en: 'Other', mr: 'इतर', hi: 'अन्य')),
                            ),
                          );
                        }),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedGender = val);
                          _scheduleSaveDraft();
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 3,
                    child: _buildDropdown(
                      label: AppTranslations.pick(lang, en: 'Letter Type', mr: 'पत्राचा प्रकार', hi: 'पत्र का प्रकार'),
                      value: _selectedLetterType,
                      items: _buildLetterTypeDropdownItems(lang),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedLetterType = val);
                          _syncDynamicFields(val);
                          _scheduleSaveDraft();
                        }
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // Area (always visible & required, matching LetterForm.tsx line 545-555)
              _buildTextField(
                controller: _areaCtrl,
                label: AppTranslations.pick(lang, en: 'Area', mr: 'क्षेत्र / परिसर', hi: 'क्षेत्र / परिसर'),
                placeholder: AppTranslations.formatDigits(
                  AppTranslations.pick(lang, en: 'e.g. Ganesh Nagar, Lane 3', mr: 'उदा. गणेश नगर, लेन ३', hi: 'उदा. गणेश नगर, गली 3'),
                  lang,
                ),
                required: true,
              ),

              if (_templateFields.contains('subject')) ...[
                const SizedBox(height: 14),
                _buildTextField(
                  controller: _subjectCtrl,
                  label: AppTranslations.pick(lang, en: 'Subject', mr: 'पत्राचा विषय', hi: 'पत्र का विषय'),
                  placeholder: AppTranslations.pick(lang, en: 'Subject of the letter...', mr: 'पत्राचा विषय...', hi: 'पत्र का विषय...'),
                ),
              ],

              if (_templateFields.contains('address') || _templateFields.contains('text')) ...[
                const SizedBox(height: 14),
                _buildTextField(
                  controller: _addressCtrl,
                  label: AppTranslations.pick(lang, en: 'Address / Details', mr: 'पत्ता / तपशील', hi: 'पता / विवरण'),
                  placeholder: AppTranslations.pick(
                    lang,
                    en: 'Current resident address or specific details...',
                    mr: 'सध्याचा रहिवासी पत्ता किंवा विशिष्ट तपशील...',
                    hi: 'वर्तमान निवास पता या विशिष्ट विवरण...',
                  ),
                  maxLines: 3,
                  required: true,
                ),
              ],

              if (_templateFields.contains('purpose')) ...[
                const SizedBox(height: 14),
                _buildTextField(
                  controller: _purposeCtrl,
                  label: AppTranslations.pick(lang, en: 'Purpose', mr: 'उद्देश / कारण', hi: 'उद्देश्य / कारण'),
                  placeholder: AppTranslations.pick(lang, en: 'Purpose of the letter...', mr: 'पत्राचे कारण / उद्देश...', hi: 'पत्र का उद्देश्य...'),
                ),
              ],
            ],
          ),
        ),

        if (_activeDynamicFieldKeys.isNotEmpty) ...[
          const SizedBox(height: 16),
          // Section 3: Additional Details (matching LetterForm.tsx lines 600-628)
          _buildAdditionalDetailsSection(lang),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 2. INCOMING LETTER FORM (matching IncomingLetterUpload.tsx lines 347-518)
  // ---------------------------------------------------------------------------
  Widget _buildIncomingForm(String lang) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Section 1: File Upload Box (matching IncomingLetterUpload.tsx lines 349-408)
        _CardSection(
          title: AppTranslations.pick(lang, en: 'Scan / Photo Document', mr: 'स्कॅन / फोटो दस्तऐवज', hi: 'स्कैन / फोटो दस्तावेज़'),
          icon: Icons.upload_file_rounded,
          action: Text(
            AppTranslations.formatDigits(
              AppTranslations.pick(lang, en: 'Max 10MB', mr: 'कमाल 10 MB', hi: 'अधिकतम 10 MB'),
              lang,
            ),
            style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppImagePickerField(
                label: AppTranslations.pick(
                  lang,
                  en: 'Scan / Photo File (PDF, JPG, PNG)',
                  mr: 'स्कॅन केलेले पत्र (PDF, JPG, PNG)',
                  hi: 'स्कैन किया गया पत्र (PDF, JPG, PNG)',
                ),
                isRequired: true,
                isMarathi: lang == 'mr',
                allowMultiple: false,
                initialFiles: _pickedFiles,
                onFilesChanged: (files) {
                  setState(() {
                    _pickedFiles = List.of(files);
                    _lastHasAnyDraft = _hasAnyDraft;
                  });
                  _scheduleSaveDraft();
                },
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Section 2: Incoming Letter Details (Title, Description, Area, Mobile — matching IncomingLetterUpload.tsx lines 411-467)
        _CardSection(
          title: AppTranslations.pick(lang, en: 'Letter Details', mr: 'पत्राचा तपशील', hi: 'पत्र विवरण'),
          icon: Icons.mark_email_read_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildTextField(
                controller: _incomingTitleCtrl,
                label: AppTranslations.pick(lang, en: 'Letter Title', mr: 'पत्राचे शीर्षक', hi: 'पत्र का शीर्षक'),
                placeholder: AppTranslations.pick(lang, en: 'Letter Title...', mr: 'पत्राचे शीर्षक...', hi: 'पत्र का शीर्षक...'),
                required: true,
              ),

              const SizedBox(height: 14),

              _buildTextField(
                controller: _incomingDescCtrl,
                label: AppTranslations.pick(lang, en: 'Description', mr: 'वर्णन', hi: 'विवरण'),
                placeholder: AppTranslations.pick(
                  lang,
                  en: 'Add any notes or details about this letter...',
                  mr: 'पत्राबद्दल तपशील किंवा इतर माहिती...',
                  hi: 'इस पत्र के बारे में विवरण या टिप्पणी जोड़ें...',
                ),
                maxLines: 3,
              ),

              const SizedBox(height: 14),

              Row(
                children: [
                  Expanded(
                    child: _buildTextField(
                      controller: _incomingAreaCtrl,
                      label: AppTranslations.pick(lang, en: 'Area', mr: 'क्षेत्र / परिसर', hi: 'क्षेत्र / परिसर'),
                      placeholder: AppTranslations.pick(lang, en: 'Search Area...', mr: 'क्षेत्र शोधा...', hi: 'क्षेत्र खोजें...'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildTextField(
                      controller: _bearerMobileCtrl,
                      label: AppTranslations.pick(lang, en: 'Mobile Number', mr: 'मोबाईल नंबर', hi: 'मोबाइल नंबर'),
                      placeholder: AppTranslations.formatDigits('+91 98765 43210', lang),
                      prefixIcon: Icons.phone_rounded,
                      keyboardType: TextInputType.phone,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Section 3: Bearer Details (matching IncomingLetterUpload.tsx lines 469-516)
        _CardSection(
          title: AppTranslations.pick(lang, en: 'Bearer Details', mr: 'पत्र घेऊन येणाऱ्याची माहिती', hi: 'पत्र वाहक का विवरण'),
          icon: Icons.person_pin_circle_outlined,
          action: OutlinedButton.icon(
            onPressed: _openVoterSearchSheet,
            icon: const Icon(Icons.search_rounded, size: 15),
            label: Text(AppTranslations.pick(lang, en: 'Search from Voter List', mr: 'मतदार यादीतून शोधा', hi: 'मतदाता सूची से खोजें')),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF0284C7),
              backgroundColor: const Color(0xFFF0F9FF),
              side: const BorderSide(color: Color(0xFFBAE6FD)),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: _buildTextField(
                  controller: _bearerFirstNameCtrl,
                  label: AppTranslations.pick(lang, en: 'First Name', mr: 'पहिले नाव', hi: 'पहला नाम'),
                  placeholder: AppTranslations.pick(lang, en: 'First Name', mr: 'पहिले नाव', hi: 'पहला नाम'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildTextField(
                  controller: _bearerMiddleNameCtrl,
                  label: AppTranslations.pick(lang, en: 'Middle Name', mr: 'मधले नाव', hi: 'मध्य नाम'),
                  placeholder: AppTranslations.pick(lang, en: 'Middle Name', mr: 'मधले नाव', hi: 'मध्य नाम'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildTextField(
                  controller: _bearerLastNameCtrl,
                  label: AppTranslations.pick(lang, en: 'Last Name', mr: 'आडनाव', hi: 'उपनाम'),
                  placeholder: AppTranslations.pick(lang, en: 'Last Name', mr: 'आडनाव', hi: 'उपनाम'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // SECTION: ADDITIONAL DETAILS (अतिरिक्त माहिती - matching LetterForm.tsx lines 600-628)
  // ---------------------------------------------------------------------------
  Widget _buildAdditionalDetailsSection(String lang) {
    return _CardSection(
      title: AppTranslations.pick(lang, en: 'Additional Details', mr: 'अतिरिक्त माहिती', hi: 'अतिरिक्त विवरण'),
      icon: Icons.playlist_add_check_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ..._activeDynamicFieldKeys.map((fieldKey) {
            final meta = kDynamicFieldDefinitions[fieldKey];
            final label = meta != null
                ? meta.getLabel(lang)
                : fieldKey.replaceAll('_', ' ');
            final placeholder = meta != null
                ? meta.getPlaceholder(lang)
                : AppTranslations.pick(lang, en: 'Enter $label', mr: '$label प्रविष्ट करा', hi: '$label दर्ज करें');
            final keyboardType = meta?.keyboardType ?? TextInputType.text;

            final ctrl = _dynamicControllers.putIfAbsent(fieldKey, () => TextEditingController());

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _buildTextField(
                controller: ctrl,
                label: label,
                placeholder: placeholder,
                keyboardType: keyboardType,
                required: true,
              ),
            );
          }),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SUBMIT BUTTON
  // ---------------------------------------------------------------------------
  Widget _buildSubmitButton(String lang) {
    final buttonText = _activeTab == 'outgoing'
        ? AppTranslations.pick(lang, en: 'Create Request', mr: 'विनंती तयार करा', hi: 'अनुरोध बनाएँ')
        : AppTranslations.pick(lang, en: 'Upload Letter', mr: 'आवक पत्र जतन करा', hi: 'पत्र अपलोड करें');

    return ElevatedButton(
      onPressed: _isSubmitting ? null : _handleSubmit,
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF0284C7),
        foregroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xFF0284C7).withValues(alpha: 0.5),
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: 2,
      ),
      child: _isSubmitting
          ? const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
            )
          : Text(
              buttonText,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 0.2),
            ),
    );
  }

  // ---------------------------------------------------------------------------
  // HELPER FORM WIDGETS
  // ---------------------------------------------------------------------------
  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String placeholder,
    IconData? prefixIcon,
    TextInputType? keyboardType,
    int maxLines = 1,
    bool required = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppFieldLabel(
          label: label,
          isRequired: required,
        ),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          maxLines: maxLines,
          style: const TextStyle(fontSize: 14, color: Color(0xFF0F172A)),
          decoration: appInputDecoration(
            hint: placeholder,
            prefixIcon: prefixIcon != null ? Icon(prefixIcon, size: 18, color: const Color(0xFF64748B)) : null,
          ),
        ),
      ],
    );
  }

  Widget _buildDropdown({
    required String label,
    required String value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String?> onChanged,
    bool required = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppDropdownFormField<String>(
          label: label,
          isRequired: required,
          value: items.any((i) => i.value == value) ? value : null,
          items: items,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// SUB-COMPONENT: TAB PILL
// -----------------------------------------------------------------------------
class _TabPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;

  const _TabPill({
    required this.label,
    required this.icon,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: isActive ? const Color(0xFF0284C7) : const Color(0xFF64748B),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                    color: isActive ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// SUB-COMPONENT: CARD SECTION
// -----------------------------------------------------------------------------
class _CardSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget? action;
  final Widget child;

  const _CardSection({
    required this.title,
    required this.icon,
    this.action,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 18, color: const Color(0xFF64748B)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                    ),
                  ],
                ),
                if (action != null) action!,
              ],
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// SUB-COMPONENT: VOTER SEARCH MODAL SHEET (Exact 5 Filters)
// -----------------------------------------------------------------------------
class _VoterSearchModalSheet extends ConsumerStatefulWidget {
  final ValueChanged<VoterModel> onSelect;

  const _VoterSearchModalSheet({required this.onSelect});

  @override
  ConsumerState<_VoterSearchModalSheet> createState() =>
      _VoterSearchModalSheetState();
}

class _VoterSearchModalSheetState extends ConsumerState<_VoterSearchModalSheet> {
  final _nameFilterCtrl = TextEditingController();
  final _houseNoFilterCtrl = TextEditingController();
  final _ageFilterCtrl = TextEditingController();
  final _addressFilterCtrl = TextEditingController();
  String _selectedGender = '';

  List<VoterModel> _results = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _executeSearch();
  }

  @override
  void dispose() {
    _nameFilterCtrl.dispose();
    _houseNoFilterCtrl.dispose();
    _ageFilterCtrl.dispose();
    _addressFilterCtrl.dispose();
    super.dispose();
  }

  Future<void> _executeSearch() async {
    setState(() => _isLoading = true);
    try {
      final repo = ref.read(votersRepoProvider);
      final query = _nameFilterCtrl.text.trim();
      final ageText = AppTranslations.normalizeAsciiDigits(_ageFilterCtrl.text.trim());

      final list = await repo.searchVoters(
        query: query.isNotEmpty ? query : null,
        genderFilter: _selectedGender.isNotEmpty ? _selectedGender : null,
        ageRangeFilter: ageText.isNotEmpty ? ageText : null,
        pageSize: 40,
      );

      final house = AppTranslations.normalizeAsciiDigits(_houseNoFilterCtrl.text.trim()).toLowerCase();
      final addr = _addressFilterCtrl.text.trim().toLowerCase();

      final filtered = list.where((v) {
        final vHouse = (v.houseNo ?? '').toLowerCase();
        if (house.isNotEmpty && !vHouse.contains(house)) return false;
        if (addr.isNotEmpty && !v.address.toLowerCase().contains(addr)) return false;
        return true;
      }).toList();

      if (mounted) {
        setState(() {
          _results = filtered;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final isDesktop = MediaQuery.of(context).size.width >= 768;

    return Container(
      constraints: BoxConstraints(
        maxHeight: isDesktop
            ? (MediaQuery.of(context).size.height * 0.85).clamp(320.0, 680.0)
            : MediaQuery.of(context).size.height * 0.85,
      ),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: isDesktop
            ? BorderRadius.circular(20)
            : const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. FIXED STANDARDIZED HEADER
          AppModalHeader(
            icon: Icons.person_search_rounded,
            title: AppTranslations.pick(lang, en: 'Search from Voter List', mr: 'मतदार यादीतून शोधा', hi: 'मतदाता सूची से खोजें'),
            subtitle: AppTranslations.pick(lang, en: 'Filter voters from electoral roll', mr: 'नाव, घर क्र. किंवा पत्त्यानुसार शोधा', hi: 'नाम, मकान नं. या पते से खोजें'),
            onClose: () => Navigator.pop(context),
          ),

          // Filters panel
          Container(
            color: const Color(0xFFF8FAFC),
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                // Row 1: Search by Name & Search House No
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _nameFilterCtrl,
                        onChanged: (_) => _executeSearch(),
                        decoration: InputDecoration(
                          hintText: AppTranslations.pick(lang, en: 'Search by Name', mr: 'नावाने शोधा', hi: 'नाम से खोजें'),
                          hintStyle: const TextStyle(fontSize: 12),
                          prefixIcon: const Icon(Icons.search_rounded, size: 18),
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _houseNoFilterCtrl,
                        onChanged: (_) => _executeSearch(),
                        decoration: InputDecoration(
                          hintText: AppTranslations.pick(lang, en: 'Search House No', mr: 'घर क्र. शोधा', hi: 'मकान नं. खोजें'),
                          hintStyle: const TextStyle(fontSize: 12),
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Row 2: Age Range & Gender
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _ageFilterCtrl,
                        onChanged: (_) => _executeSearch(),
                        decoration: InputDecoration(
                          hintText: AppTranslations.formatDigits(
                            AppTranslations.pick(lang, en: 'Age / Range (e.g. 18-24)', mr: 'वय / मर्यादा (उदा. 18-24)', hi: 'आयु / सीमा (उदा. 18-24)'),
                            lang,
                          ),
                          hintStyle: const TextStyle(fontSize: 12),
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AppDropdown<String>(
                        value: _selectedGender,
                        height: 44,
                        items: [
                          DropdownMenuItem(value: '', child: Text(AppTranslations.pick(lang, en: 'All Genders', mr: 'सर्व लिंग', hi: 'सभी लिंग'), style: const TextStyle(fontSize: 12))),
                          DropdownMenuItem(value: 'M', child: Text(AppTranslations.pick(lang, en: 'Male', mr: 'पुरुष', hi: 'पुरुष'), style: const TextStyle(fontSize: 12))),
                          DropdownMenuItem(value: 'F', child: Text(AppTranslations.pick(lang, en: 'Female', mr: 'महिला', hi: 'महिला'), style: const TextStyle(fontSize: 12))),
                          DropdownMenuItem(value: 'O', child: Text(AppTranslations.pick(lang, en: 'Other', mr: 'इतर', hi: 'अन्य'), style: const TextStyle(fontSize: 12))),
                        ],
                        onChanged: (val) {
                          setState(() => _selectedGender = val ?? '');
                          _executeSearch();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Row 3: Search Address
                TextField(
                  controller: _addressFilterCtrl,
                  onChanged: (_) => _executeSearch(),
                  decoration: InputDecoration(
                    hintText: AppTranslations.pick(lang, en: 'Search Address', mr: 'पत्त्यानुसार शोधा', hi: 'पते से खोजें'),
                    hintStyle: const TextStyle(fontSize: 12),
                    prefixIcon: const Icon(Icons.location_on_outlined, size: 18),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Search Results List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFF0284C7)))
                : _results.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.search_off_rounded, size: 40, color: Colors.grey.shade400),
                            const SizedBox(height: 8),
                            Text(
                              AppTranslations.pick(lang, en: 'No voters found', mr: 'कोणतेही मतदार सापडले नाहीत', hi: 'कोई मतदाता नहीं मिला'),
                              style: TextStyle(color: Colors.grey.shade600),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 16),
                        itemCount: _results.length,
                        separatorBuilder: (_, _) => Divider(height: 1, color: Colors.grey.shade100),
                        itemBuilder: (context, idx) {
                          final v = _results[idx];
                          final displayName = lang == 'en'
                              ? (v.nameEnglish.isNotEmpty ? v.nameEnglish : v.nameMarathi)
                              : (v.nameMarathi.isNotEmpty ? v.nameMarathi : v.nameEnglish);
                          final genderShort = v.gender.toUpperCase() == 'M'
                              ? AppTranslations.pick(lang, en: 'M', mr: 'पु.', hi: 'पु.')
                              : (v.gender.toUpperCase() == 'F'
                                  ? AppTranslations.pick(lang, en: 'F', mr: 'म.', hi: 'म.')
                                  : AppTranslations.pick(lang, en: 'O', mr: 'इ.', hi: 'अ.'));
                          final yrLabel = AppTranslations.pick(lang, en: 'Y', mr: 'वर्षे', hi: 'वर्ष');

                          return ListTile(
                            onTap: () => widget.onSelect(v),
                            title: AppTranslatedText(
                              displayName,
                              isName: true,
                              targetLanguage: lang,
                              style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 2),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF1F5F9),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        AppTranslations.formatDigits('${v.age} $yrLabel • $genderShort', lang),
                                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                                      ),
                                    ),
                                    Text(
                                      AppTranslations.formatDigits('EPIC: ${v.epicNo}', lang),
                                      style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                    ),
                                    if (v.mobile != null && v.mobile!.isNotEmpty)
                                      Text(
                                        AppTranslations.formatDigits('| ${v.mobile}', lang),
                                        style: const TextStyle(fontSize: 11, color: Color(0xFF0284C7)),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                AppTranslatedText(
                                  v.address,
                                  targetLanguage: lang,
                                  style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                            trailing: Container(
                              width: 32,
                              height: 32,
                              decoration: const BoxDecoration(
                                color: Color(0xFFF0F9FF),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.add_rounded, size: 20, color: Color(0xFF0284C7)),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
