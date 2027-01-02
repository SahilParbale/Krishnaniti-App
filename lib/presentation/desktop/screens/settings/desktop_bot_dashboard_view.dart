import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/baileys_bot_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/baileys_bot_provider.dart';
import '../../../providers/language_provider.dart';
import '../../../providers/tenant_provider.dart';

class DesktopBotDashboardView extends ConsumerStatefulWidget {
  const DesktopBotDashboardView({super.key});

  @override
  ConsumerState<DesktopBotDashboardView> createState() =>
      _DesktopBotDashboardViewState();
}

class _DesktopBotDashboardViewState
    extends ConsumerState<DesktopBotDashboardView>
    with SingleTickerProviderStateMixin {
  late AnimationController _spinController;
  String? _startedTenantId;

  String? _readyTenantId(TenantState tenantState, String? userId) {
    if (userId == null ||
        tenantState.isLoading ||
        tenantState.lastFetchedUserId != userId) {
      return null;
    }
    final id = tenantState.tenant?.id.trim();
    if (id == null || id.isEmpty) return null;
    return id;
  }

  void _syncDashboardSessionForTenant(String? tenantId) {
    if (tenantId == null || tenantId.isEmpty || _startedTenantId == tenantId) {
      return;
    }
    _startedTenantId = tenantId;
    Future.microtask(() {
      if (!mounted) return;
      ref.read(baileysBotProvider.notifier).startDesktopSession(tenantId);
    });
  }

  @override
  void initState() {
    super.initState();
    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();

    BaileysBotService.instance.setDashboardActive(true);
    final initialTenant = _readyTenantId(
      ref.read(tenantProvider),
      ref.read(currentUserProvider)?.id,
    );
    _syncDashboardSessionForTenant(initialTenant);
  }

  Future<void> _handleCleanRetry() async {
    final readyTenant = _readyTenantId(
      ref.read(tenantProvider),
      ref.read(currentUserProvider)?.id,
    );
    if (readyTenant == null) return;
    await ref
        .read(baileysBotProvider.notifier)
        .resetAndStartDesktopSession(readyTenant);
  }

  Future<void> _handleLogout() async {
    final lang = ref.read(desktopLanguageProvider);
    final readyTenant = _readyTenantId(
      ref.read(tenantProvider),
      ref.read(currentUserProvider)?.id,
    );
    await ref
        .read(baileysBotProvider.notifier)
        .logoutDesktopSession(readyTenant);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppTranslations.pick(
            lang,
            en: 'WhatsApp bot session reset requested.',
            mr: 'WhatsApp बॉट सत्र रीसेट करण्याची विनंती केली आहे.',
            hi: 'WhatsApp बॉट सत्र रीसेट का अनुरोध किया गया है।',
          ),
        ),
        backgroundColor: AppColors.brandPrimary,
      ),
    );
  }

  @override
  void dispose() {
    BaileysBotService.instance.setDashboardActive(false);
    _spinController.dispose();
    super.dispose();
  }

  Color _getStatusTextColor(String status) {
    switch (status) {
      case 'connected':
      case 'scanning':
      case 'connecting':
        return const Color(0xFF0284C7);
      case 'authenticated':
        return const Color(0xFF2563EB);
      case 'failed':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFF475569);
    }
  }

  Color _getStatusBgColor(String status) {
    switch (status) {
      case 'connected':
        return const Color(0xFFF0F9FF);
      case 'scanning':
        return const Color(0xFFF8FAFC);
      case 'authenticated':
        return const Color(0xFFEFF6FF);
      case 'failed':
        return const Color(0xFFFEF2F2);
      default:
        return const Color(0xFFF8FAFC);
    }
  }

  Color _getStatusBorderColor(String status) {
    switch (status) {
      case 'connected':
        return const Color(0xFFBAE6FD);
      case 'scanning':
        return const Color(0xFFCBD5E1);
      case 'authenticated':
        return const Color(0xFFBFDBFE);
      case 'failed':
        return const Color(0xFFFECACA);
      default:
        return const Color(0xFFE2E8F0);
    }
  }

  String _getStatusText(String status, String lang) {
    switch (status) {
      case 'connected':
        return AppTranslations.pick(
          lang,
          en: 'Bot is Online & Ready',
          mr: 'बॉट ऑनलाइन आणि सक्रिय आहे',
          hi: 'बॉट ऑनलाइन और सक्रिय है',
        );
      case 'scanning':
        return AppTranslations.pick(
          lang,
          en: 'Scan QR Code',
          mr: 'QR कोड स्कॅन करा',
          hi: 'QR कोड स्कैन करें',
        );
      case 'authenticated':
        return AppTranslations.pick(
          lang,
          en: 'Authenticated, Starting...',
          mr: 'प्रमाणीकृत, सुरू होत आहे...',
          hi: 'प्रमाणित, शुरू हो रहा है...',
        );
      case 'disconnected':
        return AppTranslations.pick(
          lang,
          en: 'Bot Disconnected / Offline',
          mr: 'बॉट डिस्कनेक्ट / ऑफलाइन आहे',
          hi: 'बॉट डिस्कनेक्ट / ऑफ़लाइन है',
        );
      case 'connecting':
        return AppTranslations.pick(
          lang,
          en: 'Connecting to WhatsApp Bot...',
          mr: 'WhatsApp बॉटशी कनेक्ट होत आहे...',
          hi: 'WhatsApp बॉट से कनेक्ट हो रहा है...',
        );
      case 'connected_to_server':
        return AppTranslations.pick(
          lang,
          en: 'Waiting for Bot...',
          mr: 'बॉटची प्रतीक्षा करत आहे...',
          hi: 'बॉट की प्रतीक्षा हो रही है...',
        );
      case 'failed':
        return AppTranslations.pick(
          lang,
          en: 'Connection Failed - Retry Needed',
          mr: 'कनेक्शन अयशस्वी - पुन्हा प्रयत्न करा',
          hi: 'कनेक्शन विफल - पुनः प्रयास आवश्यक',
        );
      default:
        return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(desktopLanguageProvider);
    final currentUser = ref.watch(currentUserProvider);
    final tenantState = ref.watch(tenantProvider);
    final botState = ref.watch(baileysBotProvider);

    ref.listen<TenantState>(tenantProvider, (_, next) {
      final resolved = _readyTenantId(next, ref.read(currentUserProvider)?.id);
      if (resolved != null && resolved != _startedTenantId) {
        _syncDashboardSessionForTenant(resolved);
      }
    });

    final readyTenantId = _readyTenantId(tenantState, currentUser?.id);
    if (readyTenantId != null && readyTenantId != _startedTenantId) {
      _syncDashboardSessionForTenant(readyTenantId);
    }

    final isTenantMismatch =
        readyTenantId == null || botState.tenantId != readyTenantId;
    final effectiveStatus = isTenantMismatch || botState.isLoading
        ? 'connecting'
        : botState.status;
    final effectiveQr = isTenantMismatch ? '' : botState.qrCode;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.slate200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFBAE6FD)),
                ),
                child: const Icon(
                  Icons.smart_toy_outlined,
                  color: Color(0xFF0284C7),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'WhatsApp Bot Manager (Baileys)',
                        mr: 'WhatsApp बॉट मॅनेजर (Baileys)',
                        hi: 'WhatsApp बॉट मैनेजर (Baileys)',
                      ),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.slate900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Connect your official WhatsApp session from Desktop; connected broadcasts, surveys, invites & alerts automatically work on Mobile too.',
                        mr: 'डेस्कटॉपवरून अधिकृत WhatsApp सत्र कनेक्ट करा; कनेक्ट झाल्यानंतर मोबाईलवरूनही सर्व प्रसारण, निमंत्रणे व सूचना आपोआप कार्यरत राहतील.',
                        hi: 'डेस्कटॉप से आधिकारिक WhatsApp सत्र कनेक्ट करें; कनेक्ट होने पर मोबाइल से भी सभी प्रसारण, निमंत्रण व अलर्ट स्वतः काम करेंगे।',
                      ),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.slate500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 780;
              final leftCard = _buildStatusCard(effectiveStatus, lang);
              final rightCard = _buildQrCard(effectiveStatus, effectiveQr, lang);

              if (isWide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: leftCard),
                    const SizedBox(width: 20),
                    Expanded(child: rightCard),
                  ],
                );
              }
              return Column(
                children: [
                  leftCard,
                  const SizedBox(height: 20),
                  rightCard,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStatusCard(String status, String lang) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppTranslations.pick(
              lang,
              en: 'Connection status',
              mr: 'कनेक्शन स्थिती',
              hi: 'कनेक्शन स्थिति',
            ),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.slate800,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: _getStatusBgColor(status),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _getStatusBorderColor(status)),
            ),
            child: Row(
              children: [
                if (status == 'connected')
                  const Icon(
                    Icons.check_circle_rounded,
                    color: Color(0xFF0284C7),
                    size: 22,
                  )
                else if (status == 'scanning' || status == 'connecting')
                  RotationTransition(
                    turns: _spinController,
                    child: const Icon(
                      Icons.sync_rounded,
                      color: Color(0xFF0284C7),
                      size: 22,
                    ),
                  )
                else
                  const Icon(
                    Icons.power_settings_new_rounded,
                    color: Color(0xFF64748B),
                    size: 22,
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _getStatusText(status, lang),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _getStatusTextColor(status),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEF4444),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: _handleLogout,
                  icon: const Icon(Icons.logout_rounded, size: 15),
                  label: Text(
                    status == 'connected'
                        ? AppTranslations.pick(
                            lang,
                            en: 'Logout',
                            mr: 'लॉगआउट',
                            hi: 'लॉगआउट',
                          )
                        : AppTranslations.pick(
                            lang,
                            en: 'Reset Bot',
                            mr: 'रीसेट करा',
                            hi: 'बॉट रीसेट करें',
                          ),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text(
            AppTranslations.pick(
              lang,
              en: 'Instructions:',
              mr: 'सूचना (कसे कनेक्ट करावे):',
              hi: 'निर्देश (कैसे कनेक्ट करें):',
            ),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.slate700,
            ),
          ),
          const SizedBox(height: 10),
          _buildInstructionStep(
            number: AppTranslations.formatDigits('1', lang),
            text: AppTranslations.pick(
              lang,
              en: 'Open WhatsApp on your mobile phone.',
              mr: 'तुमच्या मोबाईल फोनवर WhatsApp उघडा.',
              hi: 'अपने मोबाइल फ़ोन पर WhatsApp खोलें।',
            ),
          ),
          _buildInstructionStep(
            number: AppTranslations.formatDigits('2', lang),
            text: AppTranslations.pick(
              lang,
              en: 'Go to Settings > Linked Devices.',
              mr: 'Settings > Linked Devices (लिंक केलेली उपकरणे) वर जा.',
              hi: 'Settings > Linked Devices (लिंक किए गए डिवाइस) पर जाएं।',
            ),
          ),
          _buildInstructionStep(
            number: AppTranslations.formatDigits('3', lang),
            text: AppTranslations.pick(
              lang,
              en: 'Tap on Link a Device.',
              mr: 'Link a Device (डिव्हाइस लिंक करा) वर टॅप करा.',
              hi: 'Link a Device (डिवाइस लिंक करें) पर टैप करें।',
            ),
          ),
          _buildInstructionStep(
            number: AppTranslations.formatDigits('4', lang),
            text: AppTranslations.pick(
              lang,
              en: 'Point your camera at the QR code on this screen.',
              mr: 'तुमचा कॅमेरा स्क्रीनवरील QR कोडवर दाखवून स्कॅन करा.',
              hi: 'अपना कैमरा इस स्क्रीन पर दिख रहे QR कोड की ओर करके स्कैन करें।',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInstructionStep({required String number, required String text}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: AppColors.slate100,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.slate300),
            ),
            alignment: Alignment.center,
            child: Text(
              number,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: AppColors.slate700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.slate600,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQrCard(String status, String qrCode, String lang) {
    return Container(
      constraints: const BoxConstraints(minHeight: 280),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.slate200),
      ),
      alignment: Alignment.center,
      child: _buildQrContent(status, qrCode, lang),
    );
  }

  Widget _buildQrContent(String status, String qrCode, String lang) {
    if (status == 'connected') {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              color: Color(0xFFE0F2FE),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_circle_rounded,
              color: Color(0xFF0284C7),
              size: 44,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            AppTranslations.pick(
              lang,
              en: 'Connected',
              mr: 'कनेक्ट झाले',
              hi: 'कनेक्ट हो गया',
            ),
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.bold,
              color: AppColors.slate900,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            AppTranslations.pick(
              lang,
              en: 'The bot is active on Desktop and ready for Mobile & Desktop actions.',
              mr: 'बॉट डेस्कटॉपवर सक्रिय आहे आणि मोबाईल व डेस्कटॉप दोन्हीसाठी सज्ज आहे.',
              hi: 'बॉट डेस्कटॉप पर सक्रिय है और मोबाइल व डेस्कटॉप दोनों के लिए तैयार है।',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, color: AppColors.slate500),
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: _handleLogout,
            icon: const Icon(Icons.power_settings_new_rounded, size: 16),
            label: Text(
              AppTranslations.pick(
                lang,
                en: 'Disconnect Bot',
                mr: 'बॉट डिस्कनेक्ट करा',
                hi: 'बॉट डिस्कनेक्ट करें',
              ),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      );
    }

    if (status == 'scanning' && qrCode.isNotEmpty) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.slate300, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: QrImageView(
              data: qrCode,
              version: QrVersions.auto,
              size: 210.0,
              backgroundColor: Colors.white,
              eyeStyle: const QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: Color(0xFF0F172A),
              ),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: Color(0xFF0F172A),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            AppTranslations.pick(
              lang,
              en: 'Scan this QR code with WhatsApp',
              mr: 'हा QR कोड तुमच्या WhatsApp ने स्कॅन करा',
              hi: 'इस QR कोड को अपने WhatsApp से स्कैन करें',
            ),
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.slate600,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      );
    }

    if (status == 'failed') {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              color: Color(0xFFFEF2F2),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.error_outline_rounded,
              color: Color(0xFFDC2626),
              size: 36,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            AppTranslations.pick(
              lang,
              en: 'Could not generate WhatsApp QR',
              mr: 'WhatsApp QR कोड तयार होऊ शकला नाही',
              hi: 'WhatsApp QR कोड जेनरेट नहीं हो सका',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.slate900,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            AppTranslations.pick(
              lang,
              en: 'WhatsApp rejected the cached server session. Restart the bot server (Render) or click Reset & Retry.',
              mr: 'WhatsApp ने जुने सत्र नाकारले आहे. कृपया बॉट सर्व्हर रीस्टार्ट करा किंवा Reset & Retry क्लिक करा.',
              hi: 'WhatsApp ने पुराना सर्वर सत्र अस्वीकार कर दिया है। बॉट सर्वर रीस्टार्ट करें या Reset & Retry पर क्लिक करें।',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, color: AppColors.slate500),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0284C7),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: _handleCleanRetry,
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: Text(
              AppTranslations.pick(
                lang,
                en: 'Retry Connection',
                mr: 'पुन्हा प्रयत्न करा',
                hi: 'पुनः प्रयास करें',
              ),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        RotationTransition(
          turns: _spinController,
          child: const Icon(
            Icons.refresh_rounded,
            color: AppColors.slate400,
            size: 42,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          AppTranslations.pick(
            lang,
            en: 'Waiting for QR Code...',
            mr: 'QR कोडची प्रतीक्षा करत आहे...',
            hi: 'QR कोड की प्रतीक्षा हो रही है...',
          ),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.slate600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          AppTranslations.pick(
            lang,
            en: '(Make sure the bot backend is running)',
            mr: '(बॉट सर्व्हर चालू असल्याची खात्री करा)',
            hi: '(सुनिश्चित करें कि बॉट सर्वर चल रहा है)',
          ),
          style: const TextStyle(fontSize: 11.5, color: AppColors.slate400),
        ),
      ],
    );
  }
}
