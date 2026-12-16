import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/app_translations.dart';
import '../../../providers/language_provider.dart';
import '../../../widgets/psd_editor/psd_editor_workspace.dart';

/// Desktop view for the pure-Flutter PSD & Banner Editor inside Media & Promotion.
class DesktopPsdEditorView extends ConsumerWidget {
  const DesktopPsdEditorView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(appLanguageProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFBAE6FD)),
                ),
                child: const Icon(
                  Icons.design_services_rounded,
                  size: 24,
                  color: Color(0xFF0284C7),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppTranslations.getNavTitle('psd_editor', lang),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Open layered .psd posters, customize text & images, adjust filters, and bulk-export banners as PNG, PDF & ZIP',
                        mr: 'लेअर्ड .psd पोस्टर उघडा, मजकूर व फोटो बदला आणि PNG, PDF किंवा ZIP मध्ये एक्सपोर्ट करा',
                        hi: 'लेयर्ड .psd पोस्टर खोलें, टेक्स्ट व इमेज संपादित करें और PNG, PDF या ZIP में एक्सपोर्ट करें',
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: const PsdEditorWorkspace(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
