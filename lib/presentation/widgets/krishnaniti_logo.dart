import 'package:flutter/material.dart';

/// Official Krishnaniti gold "K" monogram emblem (fountain pen nib, peacock
/// feather, and classical pillar on royal navy blue `#022A57`).
class KrishnanitiLogo extends StatelessWidget {
  final double size;
  final bool showShadow;
  final BorderRadius? borderRadius;

  const KrishnanitiLogo({
    super.key,
    this.size = 48,
    this.showShadow = true,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveRadius =
        borderRadius ?? BorderRadius.circular(size * 0.24);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF022A57),
        borderRadius: effectiveRadius,
        boxShadow: showShadow
            ? [
                BoxShadow(
                  color: const Color(0xFF022A57).withValues(alpha: 0.28),
                  blurRadius: size * 0.22,
                  offset: Offset(0, size * 0.08),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: effectiveRadius,
        child: Image.asset(
          'assets/images/app_logo.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Center(
            child: Text(
              'K',
              style: TextStyle(
                color: const Color(0xFFF5C451),
                fontSize: size * 0.56,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
