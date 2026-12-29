import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import '../utils/app_effects.dart';

/// Quiet, theme-aware canvas that keeps financial content in focus.
///
/// UI-003: two very soft ambient glows (brand top-right, cyan bottom-left)
/// give the canvas depth and give floating glass something to refract.
/// Decoration only — no pointer/semantics — and removed entirely under
/// reduced transparency/high contrast or when [showGlow] is false,
/// returning the previous solid canvas verbatim.
class AppBackground extends StatelessWidget {
  final Widget child;
  final bool showGlow;

  const AppBackground({super.key, required this.child, this.showGlow = true});

  @override
  Widget build(BuildContext context) {
    if (!showGlow ||
        AppColors.isPastelPalette ||
        AppEffectsScope.isReduced(context)) {
      return DecoratedBox(
        decoration: BoxDecoration(color: AppColors.scaffold(context)),
        child: child,
      );
    }
    final dark = AppColors.isDark(context);
    return DecoratedBox(
      decoration: BoxDecoration(color: AppColors.scaffold(context)),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: CustomPaint(
                  painter: _AmbientGlowPainter(
                    primary: AppColors.brand,
                    secondary: AppColors.cyan,
                    alpha: dark ? 0.16 : 0.09,
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _AmbientGlowPainter extends CustomPainter {
  final Color primary;
  final Color secondary;
  final double alpha;

  const _AmbientGlowPainter({
    required this.primary,
    required this.secondary,
    required this.alpha,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final topRight = Rect.fromCircle(
      center: Offset(size.width * 1.05, -size.height * 0.15),
      radius: size.width * 0.85,
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          colors: [
            primary.withValues(alpha: alpha),
            primary.withValues(alpha: 0),
          ],
        ).createShader(topRight),
    );
    final bottomLeft = Rect.fromCircle(
      center: Offset(-size.width * 0.15, size.height * 1.1),
      radius: size.width * 0.8,
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          colors: [
            secondary.withValues(alpha: alpha * 0.55),
            secondary.withValues(alpha: 0),
          ],
        ).createShader(bottomLeft),
    );
  }

  @override
  bool shouldRepaint(_AmbientGlowPainter old) =>
      old.primary != primary ||
      old.secondary != secondary ||
      old.alpha != alpha;
}
