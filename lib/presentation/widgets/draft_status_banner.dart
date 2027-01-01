import 'package:flutter/material.dart';

/// Compact indicator bar shown in forms when a local draft has been autosaved.
class DraftStatusBanner extends StatelessWidget {
  final bool visible;
  final String lang;
  final VoidCallback onClear;
  final EdgeInsetsGeometry padding;

  const DraftStatusBanner({
    super.key,
    required this.visible,
    required this.lang,
    required this.onClear,
    this.padding = const EdgeInsets.only(bottom: 10),
  });

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    final savedText = lang == 'mr'
        ? 'मसुदा जतन केला'
        : (lang == 'hi' ? 'ड्राफ्ट स्वतः सहेजा गया' : 'Draft autosaved');
    final clearText =
        lang == 'mr' ? 'मसुदा साफ करा' : (lang == 'hi' ? 'ड्राफ्ट हटाएं' : 'Clear draft');

    return Padding(
      padding: padding,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFF0F9FF),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFBAE6FD)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: Color(0xFF10B981),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                savedText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0369A1),
                ),
              ),
            ),
            const SizedBox(width: 10),
            GestureDetector(
              onTap: onClear,
              child: Text(
                clearText,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFDC2626),
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

