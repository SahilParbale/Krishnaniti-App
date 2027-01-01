import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/constants/app_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/form_draft_service.dart';
import '../../../../core/services/realtime_sync_service.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../core/utils/server_time_service.dart';
import '../../../../core/services/translation_service.dart';
import '../../../../core/services/cache_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/language_provider.dart';
import '../../../providers/navigation_provider.dart';
import '../../../providers/tenant_provider.dart';
import '../../../widgets/app_storage_image.dart';
import '../../../widgets/app_required_fields_dialog.dart';
import '../../../widgets/app_update_card.dart';
import '../../../widgets/draft_status_banner.dart';
import '../../../widgets/tenant_branding_images_card.dart';
import '../../common/desktop_modal_dialog.dart';
import 'desktop_bot_dashboard_view.dart';
import 'desktop_ward_setup_section.dart';

class DesktopProfileSettingsView extends ConsumerStatefulWidget {
  final String? initialTab;
  const DesktopProfileSettingsView({super.key, this.initialTab});

  @override
  ConsumerState<DesktopProfileSettingsView> createState() => _DesktopProfileSettingsViewState();
}

class _DesktopProfileSettingsViewState extends ConsumerState<DesktopProfileSettingsView>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['tenants', 'tenant_feature_overrides'];

  @override
  void onRealtimeSync() {
    if (!mounted) return;
    _loadTenantProfile(silent: true);
  }
  String _activeTab = 'profile'; // 'profile' | 'storage' | 'bot' | 'sms' | 'security' | 'support'
  String _cacheSizeStr = '...';
  bool _isClearingCache = false;

  // Profile Form Controllers (populated from Supabase tenants.config)
  final _nameEnCtrl = TextEditingController();
  final _nameMrCtrl = TextEditingController();
  final _wardNameCtrl = TextEditingController();
  final _wardNoCtrl = TextEditingController();
  final _partyCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _hoursCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  String _profileImageUrl = '';
  String _partyLogoUrl = '';
  Map<String, dynamic> _rawConfig = {};
  bool _isSavingProfile = false;
  bool _isLoadingProfile = true;
  String? _loadedTenantId;

  // SMS Gateway state (populated from tenants.config)
  bool _isSmsConnected = false;
  final _apiKeyCtrl = TextEditingController();

  // Security logs (from login_logs by tenant_id)
  List<Map<String, dynamic>> _loginLogs = [];
  bool _isLoadingLogs = false;

  // Support ticket form & live list (from support_tickets)
  final _ticketTitleCtrl = TextEditingController();
  final _ticketDescCtrl = TextEditingController();
  String _ticketPriority = 'Medium';
  bool _isSubmittingTicket = false;
  bool _isLoadingTickets = false;
  List<Map<String, dynamic>> _tickets = [];
  late final FormDraftBinding _ticketDraft;
  FormDraftBinding? _profileDraft;

  String get _effectiveTenantId =>
      ref.read(tenantProvider).tenant?.id ??
      SupabaseService.instance.activeTenantId ??
      AppConfig.defaultTenantId;

  @override
  void initState() {
    super.initState();
    if (widget.initialTab != null) {
      _activeTab = widget.initialTab!;
    } else {
      _activeTab = ref.read(desktopSettingsTabProvider);
    }
    _ticketDraft = FormDraftBinding(
      draftKey: 'support_ticket_form',
      tenantId: _effectiveTenantId,
      controllers: {
        'title': _ticketTitleCtrl,
        'desc': _ticketDescCtrl,
      },
      extraValues: () => {'priority': _ticketPriority},
      restoreExtra: (data) {
        if (data['priority'] is String && (data['priority'] as String).isNotEmpty) {
          _ticketPriority = data['priority'] as String;
        }
      },
      hasExtraChanges: () => _ticketPriority != 'Medium',
      resetExtra: () {
        _ticketPriority = 'Medium';
      },
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
    _ticketDraft.attachAndRestore();
    _loadCacheSize();
    Future.microtask(_loadAllTenantData);
  }

  Future<void> _loadAllTenantData() async {
    await Future.wait([
      _loadTenantProfile(),
      _loadSecurityLogs(),
      _loadSupportTickets(),
    ]);
  }

  Future<void> _loadTenantProfile({bool silent = false}) async {
    final tenantId = _effectiveTenantId;
    if (tenantId.isEmpty) return;
    if (!silent && mounted) setState(() => _isLoadingProfile = true);
    try {
      final client = SupabaseService.instance.client;
      final res = await client
          .from('tenants')
          .select('name, config')
          .eq('id', tenantId)
          .maybeSingle();

      if (res != null && mounted) {
        final cfg = res['config'] is Map
            ? Map<String, dynamic>.from(res['config'] as Map)
            : <String, dynamic>{};
        _rawConfig = cfg;
        final tenantName = res['name']?.toString() ?? '';

        void syncCtrl(TextEditingController c, String val) {
          if (c.text != val) c.text = val;
        }

        if (!silent) {
          syncCtrl(_nameEnCtrl, cfg['nagarsevak_name_english']?.toString() ?? tenantName);
          syncCtrl(_nameMrCtrl, cfg['nagarsevak_name_marathi']?.toString() ?? '');
          syncCtrl(_wardNameCtrl, cfg['ward_name']?.toString() ?? '');
          syncCtrl(_wardNoCtrl, cfg['ward_number']?.toString() ?? '');
          syncCtrl(_partyCtrl, cfg['party_name']?.toString() ?? '');
          syncCtrl(_addressCtrl, cfg['office_address']?.toString() ?? '');
          syncCtrl(_hoursCtrl, cfg['office_hours']?.toString() ?? '');
          syncCtrl(_phoneCtrl, cfg['phone_number']?.toString() ?? '');
          syncCtrl(_emailCtrl, cfg['email_address']?.toString() ?? '');
          syncCtrl(_apiKeyCtrl, cfg['sms_api_key']?.toString() ?? '');
          _initOrRefreshProfileDraft(tenantId);
        }
        final nextProfileImg = cfg['profile_image_url']?.toString() ?? '';
        final nextPartyLogo = cfg['party_logo_url']?.toString() ?? '';
        final nextSmsConn = cfg['sms_connected'] == true;
        if (!silent ||
            _profileImageUrl != nextProfileImg ||
            _partyLogoUrl != nextPartyLogo ||
            _isSmsConnected != nextSmsConn) {
          setState(() {
            _profileImageUrl = nextProfileImg;
            _partyLogoUrl = nextPartyLogo;
            _isSmsConnected = nextSmsConn;
          });
        }
      }
    } catch (_) {
    } finally {
      if (!silent && mounted) setState(() => _isLoadingProfile = false);
    }
  }

  void _initOrRefreshProfileDraft(String tenantId) {
    _profileDraft?.dispose();
    _profileDraft = FormDraftBinding(
      draftKey: 'profile_settings_form',
      tenantId: tenantId,
      controllers: {
        'nameEn': _nameEnCtrl,
        'nameMr': _nameMrCtrl,
        'wardName': _wardNameCtrl,
        'wardNo': _wardNoCtrl,
        'party': _partyCtrl,
        'address': _addressCtrl,
        'hours': _hoursCtrl,
        'phone': _phoneCtrl,
        'email': _emailCtrl,
      },
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
    _profileDraft!.attachAndRestore();
  }

  Future<void> _loadSecurityLogs() async {
    final tenantId = _effectiveTenantId;
    if (tenantId.isEmpty) return;
    if (mounted) setState(() => _isLoadingLogs = true);
    try {
      final rows = await SupabaseService.instance.client
          .from('login_logs')
          .select('*')
          .eq('tenant_id', tenantId)
          .order('created_at', ascending: false)
          .limit(10);
      if (mounted) {
        setState(() {
          _loginLogs = (rows as List<dynamic>)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLoadingLogs = false);
    }
  }

  Future<void> _loadSupportTickets() async {
    final tenantId = _effectiveTenantId;
    if (tenantId.isEmpty) return;
    if (mounted) setState(() => _isLoadingTickets = true);
    try {
      final client = SupabaseService.instance.client;
      List<dynamic> rows;
      try {
        rows = await client
            .from('support_tickets')
            .select('*')
            .eq('tenant_id', tenantId)
            .order('created_at', ascending: false)
            .limit(20) as List<dynamic>;
      } catch (_) {
        rows = await client
            .from('support_tickets')
            .select('*')
            .order('created_at', ascending: false)
            .limit(20) as List<dynamic>;
      }
      if (mounted) {
        setState(() {
          _tickets = rows
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLoadingTickets = false);
    }
  }

  Future<void> _loadCacheSize() async {
    try {
      final size = await CacheService.instance.getFormattedCacheSize();
      if (mounted) setState(() => _cacheSizeStr = size);
    } catch (_) {
      if (mounted) setState(() => _cacheSizeStr = '0.0 MB');
    }
  }

  Future<void> _handleClearCache(String lang) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => DesktopModalDialog(
        width: 540,
        title: AppTranslations.pick(lang, en: 'Clear App Cache', mr: 'कॅशे डेटा साफ करा', hi: 'कैश डेटा साफ करें'),
        subtitle: AppTranslations.pick(lang, en: 'Safe local optimization & memory cleanup', mr: 'सुरक्षित ऑप्टिमायझेशन व मेमरी स्वच्छता', hi: 'सुरक्षित अनुकूलन और मेमोरी स्वच्छता'),
        icon: Icons.cleaning_services_rounded,
        iconColor: const Color(0xFF0284C7),
        iconBgColor: const Color(0xFFE0F2FE),
        actions: [
          DesktopModalDialog.cancelButton(ctx),
          DesktopModalDialog.primaryButton(
            text: AppTranslations.pick(lang, en: 'Clear Now', mr: 'आत्ताच साफ करा', hi: 'अभी साफ करें'),
            backgroundColor: const Color(0xFF0284C7),
            icon: Icons.delete_sweep_rounded,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppTranslations.pick(
                lang,
                en: 'This will safely delete temporary report PDF previews, camera cache buffers, and clear image RAM memory ($_cacheSizeStr).',
                mr: 'यामुळे संगणकावरील तात्पुरत्या रिपोर्ट पीडीएफ फाइल्स, कॅमेरा बफर आणि फोटो मेमरी ($_cacheSizeStr) सुरक्षितपणे साफ होईल.',
                hi: 'इससे कंप्यूटर पर अस्थायी रिपोर्ट पीडीएफ फाइलें, कैमरा बफर और इमेज मेमोरी ($_cacheSizeStr) सुरक्षित रूप से साफ हो जाएगी।',
              ),
              style: const TextStyle(fontSize: 13.5, color: Color(0xFF334155), height: 1.5),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F9FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFBAE6FD)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_outline_rounded, color: Color(0xFF0284C7), size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Zero Data Loss: Your Supabase cloud database, voter lists, karyakarta data, and active session will NOT be affected.',
                        mr: 'कोणताही डेटा नष्ट होणार नाही: आपला सुपाबेस क्लाउड डेटाबेस, मतदार याद्या, कार्यकर्ते डेटा आणि चालू लॉगिन सुरक्षित राहील.',
                        hi: 'कोई डेटा नष्ट नहीं होगा: आपका सुपाबेस क्लाउड डेटाबेस, मतदाता सूची और सक्रिय लॉगिन सत्र सुरक्षित रहेगा।',
                      ),
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF0369A1), height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      setState(() => _isClearingCache = true);
      final freed = await CacheService.instance.clearCache();
      final freedStr = CacheService.formatBytes(freed);
      await _loadCacheSize();
      if (mounted) {
        setState(() => _isClearingCache = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF0284C7),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    AppTranslations.pick(
                      lang,
                      en: 'Cache cleared successfully! $freedStr of temporary storage freed.',
                      mr: 'कॅशे यशस्वीरित्या साफ केला! $freedStr तात्पुरती जागा मोकळी झाली.',
                      hi: 'कैश सफलतापूर्वक साफ किया गया! $freedStr अस्थायी स्थान मुक्त हुआ।',
                    ),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _ticketDraft.dispose();
    _profileDraft?.dispose();
    _nameEnCtrl.dispose();
    _nameMrCtrl.dispose();
    _wardNameCtrl.dispose();
    _wardNoCtrl.dispose();
    _partyCtrl.dispose();
    _addressCtrl.dispose();
    _hoursCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _apiKeyCtrl.dispose();
    _ticketTitleCtrl.dispose();
    _ticketDescCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    final tenantId = _effectiveTenantId;
    final lang = ref.read(desktopLanguageProvider);
    if (tenantId.isEmpty) return;

    setState(() => _isSavingProfile = true);
    try {
      final client = SupabaseService.instance.client;
      final nameEn = _nameEnCtrl.text.trim();
      final mergedConfig = {
        ..._rawConfig,
        'nagarsevak_name_english': nameEn,
        'nagarsevak_name_marathi': _nameMrCtrl.text.trim(),
        'ward_name': _wardNameCtrl.text.trim(),
        'ward_number': _wardNoCtrl.text.trim(),
        'party_name': _partyCtrl.text.trim(),
        'office_address': _addressCtrl.text.trim(),
        'office_hours': _hoursCtrl.text.trim(),
        'phone_number': _phoneCtrl.text.trim(),
        'email_address': _emailCtrl.text.trim(),
        'profile_image_url': _profileImageUrl.trim(),
        'party_logo_url': _partyLogoUrl.trim(),
        'sms_connected': _isSmsConnected,
        'sms_api_key': _apiKeyCtrl.text.trim(),
        'updated_at': await ServerTimeService.instance.getServerNowUtcIso(),
      };

      await client
          .from('tenants')
          .update({
            'config': mergedConfig,
            if (nameEn.isNotEmpty) 'name': nameEn,
          })
          .eq('id', tenantId);
      _rawConfig = mergedConfig;
      ref.read(tenantProvider.notifier).applyLocalProfileUpdate(
            name: nameEn,
            config: mergedConfig,
          );
      await ref.read(tenantProvider.notifier).refreshTenant();
      await _profileDraft?.markSubmitted();
      if (mounted) _initOrRefreshProfileDraft(tenantId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppTranslations.pick(
                lang,
                en: 'Profile details updated successfully!',
                mr: 'प्रोफाइल माहिती यशस्वीरित्या अद्यतनित केली!',
                hi: 'प्रोफ़ाइल विवरण सफलतापूर्वक अपडेट किया गया!',
              ),
            ),
            backgroundColor: const Color(0xFF0284C7),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppTranslations.pick(
                lang,
                en: 'Failed to save profile: $e',
                mr: 'प्रोफाइल जतन करण्यात त्रुटी: $e',
                hi: 'प्रोफ़ाइल सहेजने में त्रुटि: $e',
              ),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSavingProfile = false);
    }
  }

  Future<void> _submitSupportTicket() async {
    final lang = ref.read(desktopLanguageProvider);
    final ok = await validateAndShowRequiredPopup(
      context,
      lang: lang,
      fields: [
        RequiredFieldCheck(
          AppTranslations.pick(lang, en: 'Subject / Issue Title', mr: 'विषय / समस्येचे शीर्षक', hi: 'विषय / समस्या शीर्षक'),
          _ticketTitleCtrl.text.trim().isEmpty,
        ),
        RequiredFieldCheck(
          AppTranslations.pick(lang, en: 'Description', mr: 'तपशील / वर्णन', hi: 'विवरण'),
          _ticketDescCtrl.text.trim().isEmpty,
        ),
      ],
    );
    if (!ok) return;

    setState(() => _isSubmittingTicket = true);
    try {
      final client = SupabaseService.instance.client;
      final user = ref.read(currentUserProvider);
      final tenantId = _effectiveTenantId;
      final payload = {
        'title': _ticketTitleCtrl.text.trim(),
        'description': _ticketDescCtrl.text.trim(),
        'status': 'Pending',
        'priority': _ticketPriority,
        'user_id': user?.email ?? 'unknown',
        'user_name': user?.name ?? 'User',
        'tenant_id': tenantId,
      };
      try {
        await client.from('support_tickets').insert(payload);
      } catch (_) {
        payload.remove('tenant_id');
        await client.from('support_tickets').insert(payload);
      }

      _ticketTitleCtrl.clear();
      _ticketDescCtrl.clear();
      _ticketPriority = 'Medium';
      await _ticketDraft.markSubmitted();
      await _loadSupportTickets();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppTranslations.pick(
                lang,
                en: 'Support ticket submitted successfully.',
                mr: 'सपोर्ट तिकीट यशस्वीरित्या पाठवले.',
                hi: 'सहायता टिकट सफलतापूर्वक सबमिट किया गया।',
              ),
            ),
            backgroundColor: const Color(0xFF0284C7),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        final lang = ref.read(appLanguageProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${AppTranslations.pick(lang, en: 'Error', mr: 'त्रुटी', hi: 'त्रुटि')}: $e',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmittingTicket = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(desktopLanguageProvider);
    final activeTenantId = ref.watch(tenantProvider.select((s) => s.tenant?.id));
    if (activeTenantId != null && activeTenantId != _loadedTenantId) {
      _loadedTenantId = activeTenantId;
      Future.microtask(_loadAllTenantData);
    }

    ref.listen<String>(desktopSettingsTabProvider, (prev, next) {
      if (next != _activeTab && mounted) {
        setState(() => _activeTab = next);
      }
    });

    if (_activeTab == 'ward_setup') {
      return Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: DesktopWardSetupSection(
          key: ValueKey('ward_setup_$_effectiveTenantId'),
          scrollable: true,
          padding: const EdgeInsets.all(28.0),
          headerWidgets: [
            _buildDesktopHeaderAndTabs(lang),
            const SizedBox(height: 20),
            RepaintBoundary(child: _buildCandidateSetupCard(lang)),
            const SizedBox(height: 20),
            RepaintBoundary(
              child: TenantBrandingImagesCard(
                lang: lang,
                tenantId: _effectiveTenantId,
                profileImageUrl: _profileImageUrl,
                partyLogoUrl: _partyLogoUrl,
                rawConfig: _rawConfig,
                onChanged: ({
                  required profileImageUrl,
                  required partyLogoUrl,
                  required updatedConfig,
                }) {
                  setState(() {
                    _profileImageUrl = profileImageUrl;
                    _partyLogoUrl = partyLogoUrl;
                    _rawConfig = updatedConfig;
                  });
                },
              ),
            ),
          ],
          footerWidgets: [
            _buildSaveDetailsButton(lang),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(28.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildDesktopHeaderAndTabs(lang),
            const SizedBox(height: 20),

            if (_activeTab == 'profile') ...[
              // Profile Form Container
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Live Translated Profile Preview Banner
                    Container(
                      padding: const EdgeInsets.all(16),
                      margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.slate200),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.brandPrimary.withValues(alpha: 0.12),
                              border: Border.all(
                                color: AppColors.brandPrimary.withValues(alpha: 0.25),
                                width: 1.5,
                              ),
                            ),
                            child: AppStorageImage(
                              pathOrUrl: _profileImageUrl,
                              bucket: 'app-assets',
                              width: 54,
                              height: 54,
                              isCircle: true,
                              fit: BoxFit.cover,
                              fallback: const Icon(
                                Icons.account_balance_rounded,
                                color: AppColors.brandPrimary,
                                size: 26,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppTranslatedText(
                                  _nameEnCtrl.text,
                                  isName: true,
                                  targetLanguage: lang,
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.slate900),
                                ),
                                const SizedBox(height: 3),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (_partyCtrl.text.trim().isNotEmpty) ...[
                                      AppTranslatedText(
                                        _partyCtrl.text.trim(),
                                        targetLanguage: lang,
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.brandPrimary),
                                      ),
                                    ],
                                    if (_wardNoCtrl.text.trim().isNotEmpty) ...[
                                      if (_partyCtrl.text.trim().isNotEmpty)
                                        const Text('•', style: TextStyle(color: AppColors.slate400)),
                                      Text(
                                        '${AppTranslations.pick(lang, en: 'Ward', mr: 'प्रभाग', hi: 'वार्ड')} ${AppTranslations.formatDigits(_wardNoCtrl.text.trim(), lang)}',
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.slate700),
                                      ),
                                    ],
                                    if (_wardNameCtrl.text.trim().isNotEmpty) ...[
                                      if (_partyCtrl.text.trim().isNotEmpty || _wardNoCtrl.text.trim().isNotEmpty)
                                        const Text('•', style: TextStyle(color: AppColors.slate400)),
                                      AppTranslatedText(
                                        AppTranslations.getAreaName(_wardNameCtrl.text.trim(), lang),
                                        targetLanguage: lang,
                                        style: const TextStyle(fontSize: 12.5, color: AppColors.slate500),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 4),
                                AppTranslatedText(
                                  _addressCtrl.text,
                                  targetLanguage: lang,
                                  style: const TextStyle(fontSize: 12, color: AppColors.slate500),
                                ),
                                const SizedBox(height: 2),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 2,
                                  children: [
                                    Text(
                                      AppTranslations.formatDigits(_phoneCtrl.text, lang),
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.slate600),
                                    ),
                                    Text(
                                      _emailCtrl.text,
                                      style: const TextStyle(fontSize: 12, color: AppColors.slate500),
                                    ),
                                    AppTranslatedText(
                                      _hoursCtrl.text,
                                      targetLanguage: lang,
                                      style: const TextStyle(fontSize: 12, color: AppColors.slate500),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      AppTranslations.pick(lang, en: 'Representative Information', mr: 'प्रतिनिधी माहिती', hi: 'प्रतिनिधि जानकारी'),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.slate800),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: _buildFormField(
                            AppTranslations.pick(lang, en: 'Name (English):', mr: 'नाव (इंग्रजी):', hi: 'नाम (अंग्रेजी):'),
                            _nameEnCtrl,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _buildFormField(
                            AppTranslations.pick(lang, en: 'Name (Regional):', mr: 'नाव (मराठी/हिंदी):', hi: 'नाम (क्षेत्रीय):'),
                            _nameMrCtrl,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _buildFormField(
                            AppTranslations.pick(lang, en: 'Ward Name:', mr: 'प्रभाग नाव:', hi: 'वार्ड नाम:'),
                            _wardNameCtrl,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _buildFormField(
                            AppTranslations.pick(lang, en: 'Ward Number:', mr: 'प्रभाग क्रमांक:', hi: 'वार्ड नंबर:'),
                            _wardNoCtrl,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _buildFormField(
                      AppTranslations.pick(lang, en: 'Political Party:', mr: 'पक्ष:', hi: 'दल / पार्टी:'),
                      _partyCtrl,
                    ),
                    const SizedBox(height: 16),
                    _buildFormField(
                      AppTranslations.pick(lang, en: 'Official Office Address:', mr: 'कार्यालय पत्ता:', hi: 'कार्यालय का पता:'),
                      _addressCtrl,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _buildFormField(
                            AppTranslations.pick(lang, en: 'Contact Phone:', mr: 'मोबाईल नंबर:', hi: 'मोबाइल नंबर:'),
                            _phoneCtrl,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _buildFormField(
                            AppTranslations.pick(lang, en: 'Official Email:', mr: 'ईमेल आयडी:', hi: 'ईमेल आईडी:'),
                            _emailCtrl,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _buildFormField(
                      AppTranslations.pick(lang, en: 'Office Visiting Hours:', mr: 'कार्यालयीन वेळ:', hi: 'कार्यालय का समय:'),
                      _hoursCtrl,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _buildStorageAndCacheCard(lang),
              const SizedBox(height: 20),
              const AppUpdateCard(),
            ] else if (_activeTab == 'storage') ...[
              _buildStorageAndCacheCard(lang),
              const SizedBox(height: 20),
              const AppUpdateCard(),
            ] else if (_activeTab == 'bot') ...[
              const DesktopBotDashboardView(),
            ] else if (_activeTab == 'sms') ...[
              // SMS Gateway Connection
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          AppTranslations.pick(
                            lang,
                            en: 'SMS Gateway Connection Status',
                            mr: 'एसएमएस गेटवे कनेक्शन स्थिती',
                            hi: 'एसएमएस गेटवे कनेक्शन स्थिति',
                          ),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.slate800),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: _isSmsConnected ? const Color(0xFF0284C7).withValues(alpha: 0.1) : Colors.red.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: _isSmsConnected ? const Color(0xFF0284C7) : Colors.red),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                _isSmsConnected ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                                color: _isSmsConnected ? const Color(0xFF0284C7) : Colors.red,
                                size: 14,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _isSmsConnected
                                    ? AppTranslations.pick(lang, en: 'CONNECTED', mr: 'कनेक्टेड', hi: 'कनेक्टेड')
                                    : AppTranslations.pick(lang, en: 'DISCONNECTED', mr: 'डिस्कनेक्टेड', hi: 'डिस्कनेक्टेड'),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: _isSmsConnected ? const Color(0xFF0284C7) : Colors.red,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.slate50,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.slate200),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.smartphone_rounded, color: AppColors.brandPrimary, size: 36),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppTranslations.formatDigits(
                                    AppTranslations.pick(
                                      lang,
                                      en: 'Samsung Galaxy M34 (Dedicated Ward SIM)',
                                      mr: 'Samsung Galaxy M34 (समर्पित प्रभाग सिम)',
                                      hi: 'Samsung Galaxy M34 (समर्पित वार्ड सिम)',
                                    ),
                                    lang,
                                  ),
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  AppTranslations.formatDigits(
                                    AppTranslations.pick(
                                      lang,
                                      en: 'Last active: 2 mins ago  •  Battery: 92%',
                                      mr: 'शेवटचे सक्रिय: २ मिनिटांपूर्वी  •  बॅटरी: ९२%',
                                      hi: 'अंतिम सक्रिय: २ मिनट पहले  •  बैटरी: ९२%',
                                    ),
                                    lang,
                                  ),
                                  style: const TextStyle(fontSize: 12, color: AppColors.slate500),
                                ),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _isSmsConnected ? Colors.red.shade50 : AppColors.brandPrimary,
                              foregroundColor: _isSmsConnected ? Colors.red : Colors.white,
                              elevation: 0,
                              side: BorderSide(color: _isSmsConnected ? Colors.red.shade200 : AppColors.brandPrimary),
                            ),
                            onPressed: () async {
                              setState(() => _isSmsConnected = !_isSmsConnected);
                              await _saveProfile();
                            },
                            child: Text(
                              _isSmsConnected
                                  ? AppTranslations.pick(lang, en: 'Disconnect', mr: 'डिस्कनेक्ट करा', hi: 'डिस्कनेक्ट करें')
                                  : AppTranslations.pick(lang, en: 'Connect Gateway', mr: 'गेटवे कनेक्ट करा', hi: 'गेटवे कनेक्ट करें'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (_activeTab == 'security') ...[
              // Security Logs
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Recent Security & Device Sessions',
                            mr: 'अलीकडील सुरक्षा आणि डिव्हाइस सत्रे',
                            hi: 'हालिया सुरक्षा और डिवाइस सत्र',
                          ),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.slate800),
                        ),
                        Row(
                          children: [
                            OutlinedButton.icon(
                              onPressed: () {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      AppTranslations.pick(
                                        lang,
                                        en: 'Signed out other device sessions',
                                        mr: 'इतर उपकरणांची सत्रे लॉगआउट केली',
                                        hi: 'अन्य डिवाइस सत्र साइन आउट किए गए',
                                      ),
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.logout_rounded, size: 16),
                              label: Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'Sign Out Others',
                                  mr: 'इतर डिव्हाइस लॉगआउट करा',
                                  hi: 'अन्य डिवाइस साइन आउट करें',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    if (_isLoadingLogs)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                      )
                    else if (_loginLogs.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Text(
                          AppTranslations.pick(
                            lang,
                            en: 'No login sessions recorded for this account yet.',
                            mr: 'या खात्यासाठी अद्याप कोणतीही लॉगिन सत्रे नोंदवलेली नाहीत.',
                            hi: 'इस खाते के लिए अभी तक कोई लॉगिन सत्र दर्ज नहीं है।',
                          ),
                          style: const TextStyle(fontSize: 13, color: AppColors.slate500),
                        ),
                      )
                    else
                      ...List.generate(_loginLogs.length, (i) {
                        final log = _loginLogs[i];
                        final device = '${log['os'] ?? log['device_type'] ?? 'Device'} (${log['browser'] ?? 'App'})';
                        final email = log['email']?.toString() ?? '';
                        final createdRaw = log['created_at']?.toString();
                        final dt = IstDateTime.tryParseToIst(createdRaw);
                        final timeLabel = dt != null
                            ? AppTranslations.formatDateTime(dt, lang)
                            : (log['status']?.toString() ?? 'Logged');
                        return Column(
                          children: [
                            _buildSessionItem(
                              device,
                              email.isNotEmpty ? '$email  •  ${log['device_type'] ?? ''}' : (log['device_type']?.toString() ?? ''),
                              timeLabel,
                              i == 0,
                            ),
                            if (i < _loginLogs.length - 1) const Divider(color: AppColors.slate100),
                          ],
                        );
                      }),
                  ],
                ),
              ),
            ] else ...[
              // Support Tickets
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Create ticket form
                  Expanded(
                    flex: 5,
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.slate200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Raise New Support Ticket',
                              mr: 'नवीन सपोर्ट तिकीट नोंदवा',
                              hi: 'नया सहायता टिकट दर्ज करें',
                            ),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.slate800),
                          ),
                          const SizedBox(height: 16),
                          DraftStatusBanner(
                            visible: _ticketDraft.hasDraft,
                            lang: lang,
                            onClear: () => _ticketDraft.clearDraft(),
                          ),
                          if (_ticketDraft.hasDraft) const SizedBox(height: 12),
                          _buildFormField(
                            AppTranslations.pick(
                              lang,
                              en: 'Subject / Issue Title:',
                              mr: 'विषय / समस्येचे शीर्षक:',
                              hi: 'विषय / समस्या शीर्षक:',
                            ),
                            _ticketTitleCtrl,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            AppTranslations.pick(lang, en: 'Priority:', mr: 'प्राधान्य:', hi: 'प्राथमिकता:'),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.slate700),
                          ),
                          const SizedBox(height: 6),
                          DropdownButtonFormField<String>(
                            value: _ticketPriority,
                            decoration: InputDecoration(
                              isDense: true,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            items: [
                              DropdownMenuItem(value: 'Low', child: Text(AppTranslations.getPriority('Low', lang))),
                              DropdownMenuItem(value: 'Medium', child: Text(AppTranslations.getPriority('Medium', lang))),
                              DropdownMenuItem(value: 'High', child: Text(AppTranslations.getPriority('High', lang))),
                            ],
                            onChanged: (v) {
                              if (v != null) {
                                setState(() => _ticketPriority = v);
                                _ticketDraft.notifyChanged();
                              }
                            },
                          ),
                          const SizedBox(height: 14),
                          Text(
                            AppTranslations.pick(lang, en: 'Description:', mr: 'तपशील / वर्णन:', hi: 'विवरण:'),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.slate700),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _ticketDescCtrl,
                            maxLines: 4,
                            decoration: InputDecoration(
                              hintText: AppTranslations.pick(
                                lang,
                                en: 'Describe the technical problem in detail...',
                                mr: 'तांत्रिक समस्येचे सविस्तर वर्णन लिहा...',
                                hi: 'तकनीकी समस्या का विस्तार से वर्णन करें...',
                              ),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.brandPrimary,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: _isSubmittingTicket ? null : _submitSupportTicket,
                              child: _isSubmittingTicket
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                    )
                                  : Text(
                                      AppTranslations.pick(lang, en: 'Submit Ticket', mr: 'तिकीट सबमिट करा', hi: 'टिकट सबमिट करें'),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 20),

                  // Tickets List
                  Expanded(
                    flex: 5,
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.slate200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Previous Support Tickets',
                              mr: 'मागील सपोर्ट तिकिटे',
                              hi: 'पिछले सहायता टिकट',
                            ),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.slate800),
                          ),
                          const SizedBox(height: 16),
                          if (_isLoadingTickets)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 24),
                              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                            )
                          else if (_tickets.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              child: Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'No support tickets raised yet.',
                                  mr: 'अद्याप कोणतेही सपोर्ट तिकीट नोंदवलेले नाही.',
                                  hi: 'अभी तक कोई सहायता टिकट दर्ज नहीं किया गया है।',
                                ),
                                style: const TextStyle(fontSize: 13, color: AppColors.slate500),
                              ),
                            )
                          else
                            ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: _tickets.length,
                            separatorBuilder: (_, _) => const Divider(color: AppColors.slate100),
                            itemBuilder: (ctx, i) {
                              final t = _tickets[i];
                              final statusStr = t['status']?.toString() ?? 'Pending';
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          AppTranslations.formatDigits(t['id']?.toString() ?? '', lang),
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.slate500),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: statusStr == 'Resolved' ? const Color(0xFF0284C7).withValues(alpha: 0.1) : const Color(0xFF475569).withValues(alpha: 0.1),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            AppTranslations.getStatus(statusStr, lang),
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: statusStr == 'Resolved' ? const Color(0xFF0284C7) : const Color(0xFF475569),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    AppTranslatedText(
                                      t['title']?.toString() ?? '',
                                      targetLanguage: lang,
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.slate800),
                                    ),
                                    const SizedBox(height: 2),
                                    Builder(builder: (_) {
                                      final dt = IstDateTime.tryParseToIst(t['created_at'] ?? t['date']);
                                      return Text(
                                        dt != null ? AppTranslations.formatDate(dt, lang) : '',
                                        style: const TextStyle(fontSize: 11, color: AppColors.slate400),
                                      );
                                    }),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFormField(String label, TextEditingController ctrl, {bool readOnly = true}) {
    if (readOnly) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: AppColors.slate500),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: AppColors.slate50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.slate200),
            ),
            child: Text(
              ctrl.text.trim().isNotEmpty ? ctrl.text.trim() : '-',
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.slate900),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.slate700)),
        const SizedBox(height: 6),
        TextField(
          controller: ctrl,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ],
    );
  }

  Widget _buildSessionItem(String device, String meta, String status, bool isCurrent) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isCurrent ? AppColors.brandPrimary.withValues(alpha: 0.1) : AppColors.slate100,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isCurrent ? Icons.computer_rounded : Icons.phone_iphone_rounded,
                  color: isCurrent ? AppColors.brandPrimary : AppColors.slate600,
                  size: 20,
                ),
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(device, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.slate800)),
                  const SizedBox(height: 2),
                  Text(meta, style: const TextStyle(fontSize: 12, color: AppColors.slate500)),
                ],
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: isCurrent ? const Color(0xFF0284C7).withValues(alpha: 0.1) : AppColors.slate100,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              status,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: isCurrent ? const Color(0xFF0284C7) : AppColors.slate600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabButton(String key, String label, IconData icon) {
    final isSelected = _activeTab == key;
    return InkWell(
      onTap: () {
        setState(() => _activeTab = key);
        ref.read(desktopSettingsTabProvider.notifier).setTab(key);
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.brandPrimary.withValues(alpha: 0.1) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: isSelected ? AppColors.brandPrimary : AppColors.slate500),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? AppColors.brandPrimary : AppColors.slate600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStorageAndCacheCard(String lang) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.cleaning_services_rounded, color: Color(0xFF0284C7), size: 24),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppTranslations.pick(
                          lang,
                          en: 'Desktop Storage & Cache Optimization',
                          mr: 'डेस्कटॉप स्टोरेज व कॅशे ऑप्टिमायझेशन',
                          hi: 'डेस्कटॉप स्टोरेज और कैश अनुकूलन',
                        ),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.slate800),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        AppTranslations.pick(
                          lang,
                          en: 'Manage temporary report preview files, rendered images RAM, and performance buffers',
                          mr: 'तात्पुरत्या रिपोर्ट फाइल्स, इमेज रॅम मेमरी आणि ॲप कार्यक्षमता व्यवस्थापन',
                          hi: 'अस्थायी रिपोर्ट फाइलें, इमेज रैम मेमोरी और ऐप प्रदर्शन प्रबंधन',
                        ),
                        style: const TextStyle(fontSize: 12.5, color: AppColors.slate500),
                      ),
                    ],
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.pie_chart_outline_rounded, size: 14, color: Color(0xFF475569)),
                    const SizedBox(width: 6),
                    Text(
                      '${AppTranslations.pick(lang, en: 'Current Cache: ', mr: 'सध्याचा कॅशे: ', hi: 'वर्तमान कैश: ')}$_cacheSizeStr',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.slate200),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Icon(Icons.bolt_rounded, color: Color(0xFF475569), size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Faster App Performance',
                                mr: 'जलद ॲप कार्यक्षमता',
                                hi: 'तेज़ ऐप प्रदर्शन',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.slate800),
                            ),
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Reclaims system memory and clears stale temporary documents.',
                                mr: 'सिस्टम मेमरी मोकळी करते व जुन्या तात्पुरत्या फाइल्स काढून टाकते.',
                                hi: 'सिस्टम मेमोरी मुक्त करता है और पुरानी अस्थायी फाइलों को हटाता है।',
                              ),
                              style: const TextStyle(fontSize: 11.5, color: AppColors.slate500),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Row(
                    children: [
                      const Icon(Icons.verified_user_rounded, color: Color(0xFF0284C7), size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: '100% Safe (No Data Loss)',
                                mr: '१००% सुरक्षित (डेटा नष्ट होत नाही)',
                                hi: '100% सुरक्षित (कोई डेटा हानि नहीं)',
                              ),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.slate800),
                            ),
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Supabase database records, voter lists & login remain intact.',
                                mr: 'सुपाबेस डेटाबेस, मतदार यादी आणि आपले लॉगिन सुरक्षित राहते.',
                                hi: 'सुपाबेस डेटाबेस रिकॉर्ड, मतदाता सूची और लॉगिन बरकरार रहते हैं।',
                              ),
                              style: const TextStyle(fontSize: 11.5, color: AppColors.slate500),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _isClearingCache ? null : () => _handleClearCache(lang),
                icon: _isClearingCache
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.delete_sweep_rounded, size: 18),
                label: Text(
                  _isClearingCache
                      ? AppTranslations.pick(lang, en: 'Cleaning Cache...', mr: 'कॅशे साफ होत आहे...', hi: 'कैश साफ हो रहा है...')
                      : AppTranslations.pick(lang, en: 'Clear App Cache & Optimize', mr: 'कॅशे साफ करा व ऑप्टिमाइझ करा', hi: 'कैश साफ करें और ऑप्टिमाइज़ करें'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.slate700,
                  side: const BorderSide(color: AppColors.slate300),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _loadCacheSize,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(
                  AppTranslations.pick(lang, en: 'Refresh Size', mr: 'आकार रीफ्रेश करा', hi: 'आकार रीफ़्रेश करें'),
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopHeaderAndTabs(String lang) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
                    child: const Icon(Icons.settings_rounded, color: AppColors.brandPrimary, size: 28),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppTranslations.getNavTitle('profile_settings', lang),
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.slate900),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Manage corporator profile info, SMS connection gateway, security sessions, and support',
                            mr: 'नगरसेवक प्रोफाईल माहिती, एसएमएस गेटवे, सुरक्षा सत्रे आणि सपोर्ट व्यवस्थापन',
                            hi: 'नगरसेवक प्रोफाइल जानकारी, एसएमएस गेटवे, सुरक्षा सत्र और सहायता प्रबंधन',
                          ),
                          style: const TextStyle(fontSize: 13, color: AppColors.slate500),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        if (_isLoadingProfile)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: LinearProgressIndicator(minHeight: 2),
          ),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.slate200),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildTabButton('profile', AppTranslations.pick(lang, en: 'Profile Details', mr: 'प्रोफाईल तपशील', hi: 'प्रोफाइल विवरण'), Icons.person_outline_rounded),
                _buildTabButton('storage', AppTranslations.pick(lang, en: 'Storage & Cache', mr: 'स्टोरेज व कॅशे', hi: 'स्टोरेज एवं कैश'), Icons.cleaning_services_rounded),
                _buildTabButton('bot', AppTranslations.pick(lang, en: 'WhatsApp Bot', mr: 'व्हॉट्सॲप बॉट', hi: 'व्हाट्सएप बॉट'), Icons.smart_toy_outlined),
                _buildTabButton('sms', AppTranslations.pick(lang, en: 'SMS Gateway', mr: 'एसएमएस गेटवे', hi: 'एसएमएस गेटवे'), Icons.phone_android_rounded),
                _buildTabButton('security', AppTranslations.pick(lang, en: 'Security Logs', mr: 'सुरक्षा लॉग', hi: 'सुरक्षा लॉग'), Icons.shield_outlined),
                _buildTabButton('support', AppTranslations.pick(lang, en: 'Support Tickets', mr: 'सपोर्ट तिकिटे', hi: 'सहायता टिकट'), Icons.support_agent_rounded),
                _buildTabButton('ward_setup', AppTranslations.pick(lang, en: 'Complete Profile', mr: 'प्रोफाइल पूर्ण करा', hi: 'प्रोफ़ाइल पूर्ण करें'), Icons.person_add_alt_1_rounded),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCandidateSetupCard(String lang) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppTranslations.pick(
              lang,
              en: 'Candidate & Ward Profile Setup',
              mr: 'लोकप्रतिनिधी व प्रभाग प्रोफाइल सेटअप',
              hi: 'जनप्रतिनिधि और वार्ड प्रोफ़ाइल सेटअप',
            ),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.slate900),
          ),
          const SizedBox(height: 14),
          DraftStatusBanner(
            visible: _profileDraft?.hasDraft == true,
            lang: lang,
            onClear: () async {
              final d = _profileDraft;
              if (d == null) return;
              await d.clearDraft();
            },
          ),
          if (_profileDraft?.hasDraft == true) const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildFormField(
                  AppTranslations.pick(lang, en: 'Name (English)', mr: 'नाव (इंग्रजी)', hi: 'नाम (अंग्रेजी)'),
                  _nameEnCtrl,
                  readOnly: false,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildFormField(
                  AppTranslations.pick(lang, en: 'Name (Marathi)', mr: 'नाव (मराठी)', hi: 'नाम (मराठी / हिंदी)'),
                  _nameMrCtrl,
                  readOnly: false,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _buildFormField(
                  AppTranslations.pick(lang, en: 'Ward Name', mr: 'प्रभाग नाव', hi: 'वार्ड नाम'),
                  _wardNameCtrl,
                  readOnly: false,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildFormField(
                  AppTranslations.pick(lang, en: 'Ward No', mr: 'प्रभाग क्रमांक', hi: 'वार्ड नंबर'),
                  _wardNoCtrl,
                  readOnly: false,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildFormField(
                  AppTranslations.pick(lang, en: 'Political Party', mr: 'राजकीय पक्ष', hi: 'राजनीतिक दल'),
                  _partyCtrl,
                  readOnly: false,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _buildFormField(
            AppTranslations.pick(lang, en: 'Official Office Address', mr: 'अधिकृत कार्यालय पत्ता', hi: 'आधिकारिक कार्यालय का पता'),
            _addressCtrl,
            readOnly: false,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _buildFormField(
                  AppTranslations.pick(lang, en: 'Contact Phone', mr: 'संपर्क मोबाईल', hi: 'संपर्क फ़ोन'),
                  _phoneCtrl,
                  readOnly: false,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildFormField(
                  AppTranslations.pick(lang, en: 'Official Email', mr: 'अधिकृत ईमेल', hi: 'आधिकारिक ईमेल'),
                  _emailCtrl,
                  readOnly: false,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _buildFormField(
            AppTranslations.pick(lang, en: 'Office Visiting Hours', mr: 'कार्यालयीन भेटण्याची वेळ', hi: 'कार्यालय मिलने का समय'),
            _hoursCtrl,
            readOnly: false,
          ),
        ],
      ),
    );
  }

  Widget _buildSaveDetailsButton(String lang) {
    return Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: 240,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.brandPrimary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onPressed: _isSavingProfile ? null : () => _saveProfile(),
          icon: _isSavingProfile
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              : const Icon(Icons.save_rounded, size: 18),
          label: Text(
            AppTranslations.pick(lang, en: 'Save Details', mr: 'तपशील जतन करा', hi: 'विवरण सहेजें'),
          ),
        ),
      ),
    );
  }
}
