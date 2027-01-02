import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/localization/app_translations.dart';
import '../providers/baileys_bot_provider.dart';
import '../providers/language_provider.dart';

/// Read-only WhatsApp Bot (Baileys) status card for Mobile Settings.
///
/// WhatsApp QR linking and disconnect actions remain strictly Desktop-only;
/// once connected from Desktop, Mobile displays live status and dispatches all
/// WhatsApp broadcasts, invites, surveys, and staff alerts automatically.
class MobileBotStatusCard extends ConsumerWidget {
  const MobileBotStatusCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(appLanguageProvider);
    final botState = ref.watch(baileysBotProvider);
    final isConnected = botState.isConnected;

    final Color badgeBg =
        isConnected ? const Color(0xFFDCFCE7) : const Color(0xFFFEF2F2);
    final Color badgeFg =
        isConnected ? const Color(0xFF15803D) : const Color(0xFFDC2626);
    final Color borderColor =
        isConnected ? const Color(0xFF86EFAC) : const Color(0xFFE2E8F0);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: isConnected
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.smart_toy_outlined,
                  color: isConnected
                      ? const Color(0xFF16A34A)
                      : const Color(0xFF0284C7),
                  size: 20,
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
                        en: 'WhatsApp Bot (Baileys)',
                        mr: 'WhatsApp बॉट (Baileys)',
                        hi: 'WhatsApp बॉट (Baileys)',
                      ),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isConnected
                          ? AppTranslations.pick(
                              lang,
                              en: 'Connected via Desktop',
                              mr: 'डेस्कटॉपद्वारे कनेक्टेड',
                              hi: 'डेस्कटॉप के माध्यम से कनेक्टेड',
                            )
                          : AppTranslations.pick(
                              lang,
                              en: 'Desktop setup required',
                              mr: 'डेस्कटॉप सेटअप आवश्यक',
                              hi: 'डेस्कटॉप सेटअप आवश्यक',
                            ),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: badgeFg,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      isConnected
                          ? AppTranslations.pick(
                              lang,
                              en: 'Active',
                              mr: 'सक्रिय',
                              hi: 'सक्रिय',
                            )
                          : AppTranslations.pick(
                              lang,
                              en: 'Offline',
                              mr: 'ऑफलाइन',
                              hi: 'ऑफ़लाइन',
                            ),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: badgeFg,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            isConnected
                ? AppTranslations.pick(
                    lang,
                    en: 'Office WhatsApp Bot is active. Broadcasts, event invites, surveys, and staff alerts sent from Mobile automatically go through the Desktop bot.',
                    mr: 'कार्यालयीन WhatsApp बॉट सक्रिय आहे. मोबाईलवरून पाठवलेले प्रसारण, निमंत्रणे, सर्व्हे व कर्मचारी सूचना डेस्कटॉप बॉटद्वारे आपोआप पाठवल्या जातात.',
                    hi: 'कार्यालय WhatsApp बॉट सक्रिय है। मोबाइल से भेजे गए प्रसारण, निमंत्रण, सर्वे और कर्मचारी अलर्ट डेस्कटॉप बॉट से स्वतः भेजे जाते हैं।',
                  )
                : AppTranslations.pick(
                    lang,
                    en: 'Open Settings → WhatsApp Bot on the Desktop app and scan the QR code to link. Once connected on Desktop, it works automatically here too.',
                    mr: 'लिंक करण्यासाठी डेस्कटॉप ॲपवर Settings → WhatsApp Bot उघडून QR कोड स्कॅन करा. डेस्कटॉपवर कनेक्ट झाल्यावर येथेही सर्व सेवा आपोआप चालतील.',
                    hi: 'लिंक करने के लिए डेस्कटॉप ऐप पर Settings → WhatsApp Bot खोलकर QR कोड स्कैन करें। डेस्कटॉप पर कनेक्ट होने पर यहाँ भी यह स्वतः काम करेगा।',
                  ),
            style: const TextStyle(
              fontSize: 12.5,
              color: Color(0xFF475569),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF0284C7),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
              onPressed: () =>
                  ref.read(baileysBotProvider.notifier).refreshConnection(),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: Text(
                AppTranslations.pick(
                  lang,
                  en: 'Refresh Status',
                  mr: 'स्थिती तपासा',
                  hi: 'स्थिति रीफ़्रेश करें',
                ),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

