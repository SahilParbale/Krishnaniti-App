import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/localization/app_translations.dart';
import '../providers/language_provider.dart';

class BottomBarItemData {
  final IconData icon;
  final String label;

  const BottomBarItemData({
    required this.icon,
    required this.label,
  });
}

class CurvedBottomBar extends StatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback onFabTap;
  final ValueChanged<PointerDownEvent>? onFabPointerDown;
  final ValueChanged<PointerMoveEvent>? onFabPointerMove;
  final ValueChanged<PointerUpEvent>? onFabPointerUp;
  final VoidCallback? onFabPointerCancel;
  final List<BottomBarItemData>? customItems;

  const CurvedBottomBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.onFabTap,
    this.onFabPointerDown,
    this.onFabPointerMove,
    this.onFabPointerUp,
    this.onFabPointerCancel,
    this.customItems,
  });

  @override
  State<CurvedBottomBar> createState() => _CurvedBottomBarState();
}

class _CurvedBottomBarState extends State<CurvedBottomBar> {
  bool _isFabPressed = false;

  BottomBarItemData _getItem(int index, String lang) {
    if (widget.customItems != null && index < widget.customItems!.length) {
      final item = widget.customItems![index];
      final translated = AppTranslations.translateDirect(item.label, lang: lang);
      return BottomBarItemData(icon: item.icon, label: translated);
    }
    switch (index) {
      case 0:
        return BottomBarItemData(
          icon: Icons.dashboard_rounded,
          label: AppTranslations.getNavTitle('dashboard', lang),
        );
      case 1:
        return BottomBarItemData(
          icon: Icons.grid_view_rounded,
          label: AppTranslations.pick(lang, en: 'Requests', mr: 'विनंत्या', hi: 'अनुरोध'),
        );
      case 2:
        return BottomBarItemData(
          icon: Icons.notifications_rounded,
          label: AppTranslations.getNavTitle('letters', lang),
        );
      case 3:
      default:
        return BottomBarItemData(
          icon: Icons.person_rounded,
          label: AppTranslations.pick(lang, en: 'Profile', mr: 'प्रोफाईल', hi: 'प्रोफाइल'),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    const double kTopOverhang = 22.0;
    const double kBarHeight = 64.0;
    const double kFabOuterSize = 56.0;
    const double kFabInnerSize = 44.0;
    const double kHorizontalMargin = 16.0;
    final double bottomMargin = bottomPadding > 0 ? bottomPadding : 12.0;
    final totalHeight = kTopOverhang + kBarHeight + bottomMargin;

    return ValueListenableBuilder<String>(
      valueListenable: appLanguageValueNotifier,
      builder: (context, lang, _) {
        final totalCount = widget.customItems != null
            ? widget.customItems!.length.clamp(2, 4)
            : 4;
        final resolvedItems = List<BottomBarItemData>.generate(
          totalCount,
          (i) => _getItem(i, lang),
        );
        final leftCount = totalCount <= 3 ? 1 : 2;
        final leftItems = resolvedItems.sublist(0, leftCount);
        final rightItems = resolvedItems.sublist(leftCount);

        final totalBarHeight = kTopOverhang + kBarHeight;

        return SizedBox(
          height: totalHeight,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              // 1) Floating Curved White Background Bar merged seamlessly with center cradle
              Positioned(
                left: kHorizontalMargin,
                right: kHorizontalMargin,
                bottom: bottomMargin,
                height: totalBarHeight,
                child: CustomPaint(
                  size: Size(double.infinity, totalBarHeight),
                  painter: _MergedCurvedBarPainter(
                    topOverhang: kTopOverhang,
                    barColor: Colors.white,
                    borderColor: const Color(0xFFE2E8F0),
                    fabOuterRadius: kFabOuterSize / 2,
                    fabCenterY: 2.0 + (kFabOuterSize / 2),
                    cornerRadius: 24.0,
                  ),
                ),
              ),

              // 2) Navigation Tab Items inside Floating Bar (balanced on both sides of center cradle)
              Positioned(
                left: kHorizontalMargin,
                right: kHorizontalMargin,
                bottom: bottomMargin,
                height: kBarHeight,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          for (int i = 0; i < leftItems.length; i++)
                            Expanded(
                              child: _buildNavItem(
                                index: i,
                                icon: leftItems[i].icon,
                                label: leftItems[i].label,
                              ),
                            ),
                        ],
                      ),
                    ),

                    // Center gap for the FAB
                    const SizedBox(width: 72),

                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          for (int i = 0; i < rightItems.length; i++)
                            Expanded(
                              child: _buildNavItem(
                                index: leftCount + i,
                                icon: rightItems[i].icon,
                                label: rightItems[i].label,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

          // 3) Merged Center Action Button (no inner ring border line separating it from the bar)
          Positioned(
            top: 2.0,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) {
                setState(() => _isFabPressed = true);
                HapticFeedback.heavyImpact();
                widget.onFabPointerDown?.call(e);
              },
              onPointerMove: (e) {
                widget.onFabPointerMove?.call(e);
              },
              onPointerUp: (e) {
                setState(() => _isFabPressed = false);
                widget.onFabPointerUp?.call(e);
              },
              onPointerCancel: (_) {
                setState(() => _isFabPressed = false);
                widget.onFabPointerCancel?.call();
              },
              child: AnimatedScale(
                scale: _isFabPressed ? 0.90 : 1.0,
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOutBack,
                child: SizedBox(
                  width: kFabOuterSize,
                  height: kFabOuterSize,
                  child: Center(
                    child: Container(
                      width: kFabInnerSize,
                      height: kFabInnerSize,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0284C7), Color(0xFF0369A1)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF0284C7).withValues(alpha: _isFabPressed ? 0.42 : 0.30),
                            blurRadius: _isFabPressed ? 14 : 10,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.bolt_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
      },
    );
  }

  Widget _buildNavItem({
    required int index,
    required IconData icon,
    required String label,
  }) {
    final isSelected = widget.currentIndex == index;
    final activeColor = const Color(0xFF0284C7); // Krishnaniti Civic Blue
    final inactiveColor = const Color(0xFF64748B); // Slate grey

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap(index);
        },
        splashColor: activeColor.withValues(alpha: 0.08),
        highlightColor: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: isSelected
                      ? activeColor.withValues(alpha: 0.12)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  size: 21,
                  color: isSelected ? activeColor : inactiveColor,
                ),
              ),
              const SizedBox(height: 1.5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? activeColor : inactiveColor,
                  letterSpacing: -0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MergedCurvedBarPainter extends CustomPainter {
  final double topOverhang;
  final Color barColor;
  final Color borderColor;
  final double fabOuterRadius;
  final double fabCenterY;
  final double cornerRadius;

  _MergedCurvedBarPainter({
    required this.topOverhang,
    required this.barColor,
    required this.borderColor,
    required this.fabOuterRadius,
    required this.fabCenterY,
    required this.cornerRadius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final y0 = topOverhang;
    final cx = w / 2;
    final r = cornerRadius;
    final rb = fabOuterRadius;
    final cy = fabCenterY;

    // Join the bar's top edge seamlessly into the raised circular center halo
    // so there is zero internal stroke or gap between the circle and bar.
    const double joinAngle = 0.38; // ~21.8 deg above circle equator
    final double joinDx = rb * math.cos(joinAngle);
    final double joinY = cy - rb * math.sin(joinAngle);
    final double shoulderStartX = cx - (joinDx + 16.0);
    final double shoulderEndX = cx + (joinDx + 16.0);

    final path = Path()
      ..moveTo(0, y0 + r)
      ..arcToPoint(
        Offset(r, y0),
        radius: Radius.circular(r),
        clockwise: true,
      )
      ..lineTo(shoulderStartX, y0)
      ..cubicTo(
        cx - joinDx - 7.0,
        y0,
        cx - joinDx - 3.0,
        joinY + 1.5,
        cx - joinDx,
        joinY,
      )
      ..arcTo(
        Rect.fromCircle(center: Offset(cx, cy), radius: rb),
        math.pi + joinAngle,
        math.pi - (2 * joinAngle),
        false,
      )
      ..cubicTo(
        cx + joinDx + 3.0,
        joinY + 1.5,
        cx + joinDx + 7.0,
        y0,
        shoulderEndX,
        y0,
      )
      ..lineTo(w - r, y0)
      ..arcToPoint(
        Offset(w, y0 + r),
        radius: Radius.circular(r),
        clockwise: true,
      )
      ..lineTo(w, h - r)
      ..arcToPoint(
        Offset(w - r, h),
        radius: Radius.circular(r),
        clockwise: true,
      )
      ..lineTo(r, h)
      ..arcToPoint(
        Offset(0, h - r),
        radius: Radius.circular(r),
        clockwise: true,
      )
      ..lineTo(0, y0 + r)
      ..close();

    // 1) Soft unified ambient shadow underneath the merged bar
    canvas.drawShadow(
      path,
      Colors.black.withValues(alpha: 0.09),
      10,
      false,
    );

    // 2) Fill entire merged silhouette in pure white (zero inner seams)
    final paint = Paint()
      ..color = barColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, paint);

    // 3) Single outer perimeter border
    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _MergedCurvedBarPainter oldDelegate) {
    return oldDelegate.topOverhang != topOverhang ||
        oldDelegate.barColor != barColor ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.fabOuterRadius != fabOuterRadius ||
        oldDelegate.fabCenterY != fabCenterY ||
        oldDelegate.cornerRadius != cornerRadius;
  }
}
