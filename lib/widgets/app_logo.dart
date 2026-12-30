import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import 'pocket_burst_mark.dart';

/// Canonical SpendSense emblem — Pocket Burst 5E resting composition (UI-009).
class AppLogo extends StatelessWidget {
  final double size;
  final bool showWordmark;
  final TextStyle? titleStyle;
  final TextStyle? subtitleStyle;

  const AppLogo({
    super.key,
    this.size = 42,
    this.showWordmark = false,
    this.titleStyle,
    this.subtitleStyle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final badge = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: PocketBurstPalette.background,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(
          color: AppColors.isDark(context)
              ? Colors.white.withValues(alpha: 0.12)
              : Colors.black.withValues(alpha: 0.08),
          width: 1,
        ),
      ),
      alignment: Alignment.center,
      child: ExcludeSemantics(
        child: SizedBox(
          width: size * 0.88,
          height: size * 0.74,
          child: const CustomPaint(
            painter: PocketBurstPainter(timeMs: 2900),
          ),
        ),
      ),
    );

    if (!showWordmark) return badge;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        badge,
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'SpendSense',
              style: titleStyle ??
                  theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
            ),
            Text(
              'SMART MONEY PILOT',
              style: subtitleStyle ??
                  theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary(context),
                    fontSize: 9.5,
                    letterSpacing: 1.6,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ],
        ),
      ],
    );
  }
}
