import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import 'app_svg_icon.dart';

/// Badge glyphs paint via [AppGlyphIcon]: SVG family where an equivalent
/// exists (directional/verification glyphs), Material otherwise.
Widget _badgeGlyph(IconData icon, double size, Color color) =>
    AppGlyphIcon(icon, size: size, color: color);

/// Semantic pill badge with contrast-safe foreground resolved against its wash.
class AppBadge extends StatelessWidget {
  final String label;
  final Color tone;
  final IconData? icon;
  final double fontSize;

  const AppBadge({
    super.key,
    required this.label,
    required this.tone,
    this.icon,
    this.fontSize = 11,
  });

  @override
  Widget build(BuildContext context) {
    final ink = AppColors.inkOnWash(context, tone);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: AppColors.wash(context, tone),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            _badgeGlyph(icon!, fontSize + 2, ink),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.weight(AppText.label(context), FontWeight.w700)
                  .copyWith(
                fontSize: fontSize,
                color: ink,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact directional delta pill (e.g. `↗ 5.2%` or `↘ 2.6%`) for hero and
/// analytics cards.
class TrendBadge extends StatelessWidget {
  final String label;
  final bool positive;
  final bool onDark;
  final IconData? icon;

  const TrendBadge({
    super.key,
    required this.label,
    required this.positive,
    this.onDark = false,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final tone = positive ? AppColors.incomeGreen : AppColors.expenseRed;
    final resolvedIcon = icon ??
        (positive ? Icons.north_east_rounded : Icons.south_east_rounded);

    if (onDark) {
      final dark = AppColors.isDark(context);
      final isPastel = AppColors.isPastelPalette;
      final bg = dark
          ? (positive
              ? AppColors.incomeColorFor(true).withValues(alpha: 0.16)
              : AppColors.expenseColorFor(true).withValues(alpha: 0.16))
          : (isPastel
              ? AppPastel.pillFill
              : Colors.white.withValues(alpha: 0.12));
      final fg = dark
          ? (positive
              ? AppColors.incomeColorFor(true)
              : AppColors.expenseColorFor(true))
          : (isPastel
              ? (positive ? AppPastel.positiveInk : AppPastel.negativeInk)
              : (positive ? const Color(0xFF4ADE80) : const Color(0xFFFB7185)));
      return Container(
        padding: EdgeInsets.symmetric(
          horizontal: isPastel ? 11 : 7,
          vertical: isPastel ? 4 : 3,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _badgeGlyph(resolvedIcon, 11, fg),
            const SizedBox(width: 3),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.weight(AppText.label(context), FontWeight.w700)
                    .copyWith(fontSize: 10.5, color: fg, height: 1.1),
              ),
            ),
          ],
        ),
      );
    }

    return AppBadge(
      label: label,
      tone: tone,
      icon: resolvedIcon,
      fontSize: 10.5,
    );
  }
}
