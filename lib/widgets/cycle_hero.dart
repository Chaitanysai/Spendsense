import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import '../utils/app_icons.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import '../utils/formatters.dart';
import 'animated_amount.dart';
import 'animated_progress_bar.dart';
import 'app_badge.dart';
import 'app_svg_icon.dart';
import 'gradient_hero_card.dart';
import 'pressable.dart';

/// Enterprise banking hero card: summarizes the active salary cycle with
/// primary spending/balance visibility, income vs. spending context, and
/// budget utilization at a glance.
class CycleHero extends StatelessWidget {
  /// Spending in paise for the current salary cycle.
  final int spentMinor;

  /// Income in paise for the current salary cycle.
  final int incomeMinor;

  /// Monthly budget in paise. Zero means "no budget", which is a prompt, not a
  /// divide-by-zero.
  final int budgetMinor;

  /// Empty-ledger count and leading category, used when there is no budget to
  /// compare against. Never fabricated: both come from the tracked ledger.
  final int transactionCount;
  final String topCategory;

  final String periodLabel;
  final DateTime periodEnd;

  /// Spending in the comparable previous cycle, or null when the period mode
  /// has no predecessor. Null suppresses the cycle-over-cycle pill.
  final int? previousSpentMinor;

  final bool visible;
  final VoidCallback onToggleVisibility;
  final VoidCallback onSetBudget;
  final bool ledgerError;

  const CycleHero({
    super.key,
    required this.spentMinor,
    this.incomeMinor = 0,
    required this.budgetMinor,
    required this.transactionCount,
    required this.topCategory,
    required this.periodLabel,
    required this.periodEnd,
    required this.visible,
    required this.onToggleVisibility,
    required this.onSetBudget,
    this.previousSpentMinor,
    this.ledgerError = false,
  });

  bool get _hasBudget => budgetMinor > 0;

  double get _fraction =>
      _hasBudget ? (spentMinor / budgetMinor).clamp(0.0, 1.0) : 0.0;

  bool get _over => _hasBudget && spentMinor > budgetMinor;

  bool get _nearLimit =>
      _hasBudget && !_over && spentMinor / budgetMinor >= 0.8;

  /// Days remaining in the cycle, inclusive of today. Calendar arithmetic in
  /// UTC so a DST shift can never move the answer by a day.
  int get _daysLeft {
    final now = DateTime.now();
    final end = DateTime.utc(periodEnd.year, periodEnd.month, periodEnd.day);
    final today = DateTime.utc(now.year, now.month, now.day);
    final diff = end.difference(today).inDays + 1;
    return diff < 1 ? 1 : diff;
  }

  String _summary() {
    if (!visible) return 'Balance hidden.';
    if (ledgerError) {
      return 'Spending summary unavailable. Your saved transactions could not '
          'be read.';
    }
    if (!_hasBudget) {
      return _withDelta(
        'Spent ${Formatters.currency.format(spentMinor)} this '
        'cycle. No budget set.',
      );
    }
    final left = budgetMinor - spentMinor;
    if (left < 0) {
      return _withDelta(
        'Spent ${Formatters.currency.format(spentMinor)} this '
        'cycle, ${Formatters.currency.format(-left)} over the '
        '${Formatters.currency.format(budgetMinor)} budget.',
      );
    }
    return _withDelta(
      'Spent ${Formatters.currency.format(spentMinor)} this '
      'cycle of a ${Formatters.currency.format(budgetMinor)} budget. '
      '${Formatters.currency.format(left)} left.',
    );
  }

  String _withDelta(String base) {
    final previous = previousSpentMinor;
    if (previous == null || previous <= 0) return base;
    final delta = (spentMinor - previous) * 100.0 / previous;
    if (delta.abs() <= 0.05) return '$base Same as the previous cycle.';
    return '$base ${delta.abs().toStringAsFixed(1)} percent '
        '${delta > 0 ? 'more' : 'less'} than the previous cycle.';
  }

  @override
  Widget build(BuildContext context) {
    final barColor = _over
        ? const Color(0xFFFB7185)
        : _nearLimit
            ? AppColors.warning
            : const Color(0xFF60A5FA);

    final heroInk = AppColors.onHero(context);
    final mutedInk = AppColors.onHero(context, alpha: 0.74);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          label: _summary(),
          child: GradientHeroCard(
            padding: const EdgeInsets.all(AppSpacing.xl),
            radius: AppRadius.xl,
            sheen: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top bar: cycle pill + eye toggle
                Row(
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.heroChipFill(context),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppSvgIcon(
                              AppIcons.calendar,
                              size: AppSpacing.chipGlyph,
                              color: heroInk,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                periodLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.onGradient(
                                  size: 11.5,
                                  weight: FontWeight.w600,
                                ).copyWith(color: heroInk),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        '${_daysLeft}d left',
                        style: AppText.onGradient(
                          size: 11,
                          weight: FontWeight.w600,
                          opacity: 0.85,
                        ).copyWith(color: heroInk),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),

                // Primary balance / cycle spending label + figure + inline eye toggle
                Text(
                  'Total spent this cycle',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.onGradient(
                    size: 12.5,
                    weight: FontWeight.w500,
                    opacity: 0.78,
                  ).copyWith(color: mutedInk),
                ),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: visible
                            ? AnimatedAmount(
                                value: spentMinor.toDouble(),
                                format: (v) => Formatters.currency.format(v),
                                style: AppText.onGradient(
                                  size: 34,
                                  weight: FontWeight.w800,
                                  letterSpacing: -1.0,
                                  height: 1.1,
                                ).copyWith(
                                  color: heroInk,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                ),
                              )
                            : Text(
                                '••••••',
                                style: AppText.onGradient(
                                  size: 34,
                                  weight: FontWeight.w800,
                                  letterSpacing: 2.0,
                                  height: 1.1,
                                ).copyWith(color: heroInk),
                              ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Semantics(
                      button: true,
                      label: visible ? 'Hide balance' : 'Show balance',
                      excludeSemantics: true,
                      child: Pressable(
                        onTap: onToggleVisibility,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          // Intentionally Material: tests and assistive
                          // expectations address this toggle by icon.
                          child: Icon(
                            visible
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: AppSpacing.heroGlyph,
                            color: mutedInk,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (visible &&
                    previousSpentMinor != null &&
                    previousSpentMinor! > 0) ...[
                  const SizedBox(height: 6),
                  _CycleDelta(
                    currentMinor: spentMinor,
                    previousMinor: previousSpentMinor!,
                  ),
                ],
                const SizedBox(height: AppSpacing.md),

                // Inline budget utilization bar (always present so budget utilization
                // is readable immediately without needing a radial dial).
                AnimatedProgressBar(
                  fraction: _fraction,
                  height: 6,
                  color: barColor,
                  trackColor: Colors.white.withValues(alpha: 0.16),
                  semanticLabel: 'Budget used',
                ),
                const SizedBox(height: AppSpacing.md),

                // Subtle separator
                Container(
                  height: 1,
                  color: Colors.white.withValues(alpha: 0.14),
                ),
                const SizedBox(height: AppSpacing.md),

                if (ledgerError)
                  Row(
                    children: [
                      AppGlyphIcon(Icons.gpp_maybe_rounded, size: 18, color: heroInk),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'Your saved transactions are still on this device. '
                          'Nothing was deleted.',
                          style: AppText.onGradient(
                            size: 12,
                            weight: FontWeight.w500,
                            opacity: 0.85,
                          ).copyWith(color: heroInk),
                        ),
                      ),
                    ],
                  )
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _HeroMetricColumn(
                          label: 'Cycle income',
                          value: visible
                              ? Formatters.currency.format(incomeMinor)
                              : '••••',
                          svgAsset: AppIcons.arrowThickUp,
                          rotationDegrees: 45,
                          iconColor: const Color(0xFF4ADE80),
                          labelColor: mutedInk,
                          valueColor: heroInk,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: _hasBudget
                            ? _HeroMetricColumn(
                                label: budgetMinor - spentMinor >= 0 || !visible
                                    ? 'Budget left'
                                    : 'Over budget',
                                value: visible
                                    ? Formatters.currency.format(
                                        (budgetMinor - spentMinor).abs(),
                                      )
                                    : '••••',
                                svgAsset: budgetMinor - spentMinor >= 0
                                    ? AppIcons.shield
                                    : AppIcons.exclamationSolid,
                                iconColor: budgetMinor - spentMinor >= 0
                                    ? const Color(0xFF93C5FD)
                                    : const Color(0xFFFB7185),
                                labelColor: mutedInk,
                                valueColor: heroInk,
                              )
                            : _HeroMetricColumn(
                                label: 'Top category',
                                value: topCategory.isEmpty ? '—' : topCategory,
                                svgAsset: AppIcons.tag,
                                iconColor: const Color(0xFF93C5FD),
                                labelColor: mutedInk,
                                valueColor: heroInk,
                              ),
                      ),
                    ],
                  ),

                if (!_hasBudget && !ledgerError) ...[
                  const SizedBox(height: AppSpacing.md),
                  Pressable(
                    onTap: onSetBudget,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.heroChipFill(context),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppSvgIcon(
                            AppIcons.addSolid,
                            size: AppSpacing.metricGlyph,
                            color: heroInk,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Set a budget',
                            style: AppText.onGradient(
                              size: 12,
                              weight: FontWeight.w700,
                            ).copyWith(color: heroInk),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroMetricColumn extends StatelessWidget {
  final String label;
  final String value;
  final String svgAsset;
  final double rotationDegrees;
  final Color iconColor;
  final Color labelColor;
  final Color valueColor;

  const _HeroMetricColumn({
    required this.label,
    required this.value,
    required this.svgAsset,
    required this.iconColor,
    required this.labelColor,
    required this.valueColor,
    this.rotationDegrees = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.onGradient(
            size: 11.5,
            weight: FontWeight.w500,
          ).copyWith(color: labelColor),
        ),
        const SizedBox(height: 3),
        Row(
          children: [
            AppSvgIcon(
              svgAsset,
              size: AppSpacing.metricGlyph,
              color: iconColor,
              rotationDegrees: rotationDegrees,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  style: AppText.onGradient(
                    size: 15,
                    weight: FontWeight.w700,
                  ).copyWith(
                    color: valueColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CycleDelta extends StatelessWidget {
  final int currentMinor;
  final int previousMinor;

  const _CycleDelta({
    required this.currentMinor,
    required this.previousMinor,
  });

  @override
  Widget build(BuildContext context) {
    final delta = (currentMinor - previousMinor) * 100.0 / previousMinor;
    final rising = delta > 0.05;
    final falling = delta < -0.05;
    final label = !rising && !falling
        ? 'Same as last cycle'
        : '${delta.abs().toStringAsFixed(1)}% '
            '${rising ? 'more' : 'less'} than last cycle';

    return TrendBadge(
      label: label,
      positive: falling,
      onDark: true,
      icon: rising
          ? Icons.trending_up_rounded
          : falling
              ? Icons.trending_down_rounded
              : Icons.remove_rounded,
    );
  }
}
