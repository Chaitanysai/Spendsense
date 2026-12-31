import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import '../utils/app_icons.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import '../utils/formatters.dart';
import 'animated_amount.dart';
import 'animated_progress_bar.dart';
import 'app_badge.dart';
import 'app_rolling_number.dart';
import 'app_svg_icon.dart';
import 'gradient_hero_card.dart';
import 'pressable.dart';

/// Primary dashboard hero card summarizing the active salary cycle.
///
/// Palette identity belongs to the hero. Income and over-budget amounts
/// keep their financial meaning in every palette, including AMOLED.
class CycleHero extends StatelessWidget {
  /// Spending in paise for the current salary cycle.
  final int spentMinor;

  /// Income in paise for the current salary cycle.
  final int incomeMinor;

  /// Monthly budget in paise. Zero means "no budget", which is a prompt, not a
  /// divide-by-zero.
  final int budgetMinor;

  final int transactionCount;
  final String topCategory;

  final String periodLabel;
  final DateTime periodEnd;

  /// Spending in the comparable previous cycle, or null when the period mode
  /// has no predecessor.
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

  int get _percentUsed =>
      _hasBudget ? ((spentMinor * 100) / budgetMinor).round() : 0;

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
    if (AppColors.isPastelPalette) {
      return _buildPastelHero(context);
    }
    return _buildLiquidHero(context);
  }

  Widget _buildPastelHero(BuildContext context) {
    final dark = AppColors.isDark(context);
    final heroInk = AppColors.onHero(context);
    final mutedInk = AppColors.onHero(context, alpha: dark ? 0.82 : 1);
    final diffMinor = budgetMinor - spentMinor;
    final over = _hasBudget && diffMinor < 0;
    final tints = AppColors.palette.softTints;
    final tokens = AppTokens.of(context);
    final incomeBg = tokens.incomeSurface;
    final statusBg = over && visible
        ? tokens.expenseSurface
        : dark
            ? AppColors.darkSurfaceAlt
            : AppColors.palette.id == 'pastel'
                ? AppPastel.aqua
                : tints[4 % tints.length];
    final topCatBg = dark
        ? AppColors.darkSurfaceAlt
        : (AppColors.palette.id == 'pastel'
            ? AppPastel.softGrey
            : tints[0 % tints.length]);
    final progressFill = _over
        ? AppColors.overrunBarFor(dark)
        : (dark
            ? AppColors.resolveInk(AppColors.brandBright, AppColors.darkSurface)
            : heroInk);
    final progressTrack = dark
        ? Colors.white.withValues(alpha: 0.12)
        : heroInk.withValues(alpha: 0.22);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          label: _summary(),
          child: GradientHeroCard(
            padding: const EdgeInsets.all(AppSpacing.lg + 2),
            radius: AppRadius.hero,
            sheen: !dark && heroInk != Colors.white,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: _WhitePill(
                        icon: AppIcons.calendar,
                        label: periodLabel,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    _WhitePill(label: '${_daysLeft}d left'),
                  ],
                ),
                const SizedBox(height: AppSpacing.md + 2),
                Text(
                  'Total spent this cycle',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: mutedInk,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: AppRollingNumber(
                          value: spentMinor.toDouble(),
                          format: (v) => Formatters.currency.format(v),
                          hidden: !visible,
                          hiddenText: '••••••',
                          color: heroInk,
                          semanticLabel: 'Total spent this cycle',
                          style: AppText.onGradient(
                            size: 38,
                            weight: FontWeight.w800,
                            letterSpacing: -1.0,
                            height: 1.1,
                          ).copyWith(
                            color: heroInk,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Semantics(
                      button: true,
                      container: true,
                      label: visible ? 'Hide balance' : 'Show balance',
                      onTap: onToggleVisibility,
                      excludeSemantics: true,
                      child: Pressable(
                        onTap: onToggleVisibility,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        child: SizedBox(
                          width: AppSpacing.touchTarget,
                          height: AppSpacing.touchTarget,
                          child: AppGlyphIcon(
                            visible
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 22,
                            color: heroInk,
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
                if (visible && !ledgerError && _hasBudget)
                  AnimatedProgressBar(
                    fraction: _fraction,
                    height: AppSpacing.progressHeight,
                    color: progressFill,
                    trackColor: progressTrack,
                    semanticLabel: 'Budget used',
                    semanticValue: '$_percentUsed%',
                  )
                else
                  const SizedBox(height: AppSpacing.progressHeight),
                const SizedBox(height: AppSpacing.sm),
                if (ledgerError)
                  Row(
                    children: [
                      AppGlyphIcon(
                        Icons.gpp_maybe_rounded,
                        size: 18,
                        color: heroInk,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'Your saved transactions are still on this device. '
                          'Nothing was deleted.',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: mutedInk,
                          ),
                        ),
                      ),
                    ],
                  )
                else if (_hasBudget)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          visible
                              ? 'Budget limit ${Formatters.currency.format(budgetMinor)}'
                              : 'Budget limit ₹ ••••',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: mutedInk),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        visible ? '$_percentUsed% used' : '••% used',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: _over && dark
                              ? AppColors.expenseColor(context)
                              : heroInk,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  )
                else
                  Pressable(
                    onTap: onSetBudget,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: const _WhitePill(
                      icon: AppIcons.addSolid,
                      label: 'Set a budget',
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (!ledgerError) ...[
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: _PastelSummaryBox(
                  surface: incomeBg,
                  accent: tokens.incomeOnSurface,
                  svgAsset: AppIcons.arrowThickUp,
                  rotationDegrees: 45,
                  label: 'Cycle income',
                  valueMinor: incomeMinor.toDouble(),
                  hidden: !visible,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: _hasBudget
                    ? _PastelSummaryBox(
                        surface: statusBg,
                        accent: over && visible
                            ? tokens.expenseOnSurface
                            : tokens.transfer,
                        svgAsset: over && visible
                            ? AppIcons.exclamationSolid
                            : AppIcons.shield,
                        label: !visible
                            ? 'Budget status'
                            : over
                                ? 'Over budget'
                                : 'Budget left',
                        valueMinor: diffMinor.abs().toDouble(),
                        hidden: !visible,
                      )
                    : _PastelSummaryBox(
                        surface: topCatBg,
                        accent: dark
                            ? AppColors.brandBright
                            : AppColors.palette.inkLight,
                        svgAsset: AppIcons.tag,
                        label: 'Top category',
                        textValue: topCategory.isEmpty ? '—' : topCategory,
                        hidden: false,
                      ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildLiquidHero(BuildContext context) {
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
                      container: true,
                      label: visible ? 'Hide balance' : 'Show balance',
                      onTap: onToggleVisibility,
                      excludeSemantics: true,
                      child: Pressable(
                        onTap: onToggleVisibility,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: AppGlyphIcon(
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
                AnimatedProgressBar(
                  fraction: _fraction,
                  height: 6,
                  color: barColor,
                  trackColor: Colors.white.withValues(alpha: 0.16),
                  semanticLabel: 'Budget used',
                ),
                const SizedBox(height: AppSpacing.md),
                Container(
                  height: 1,
                  color: Colors.white.withValues(alpha: 0.14),
                ),
                const SizedBox(height: AppSpacing.md),
                if (ledgerError)
                  Row(
                    children: [
                      AppGlyphIcon(Icons.gpp_maybe_rounded,
                          size: 18, color: heroInk),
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

class _WhitePill extends StatelessWidget {
  final String? icon;
  final String label;

  const _WhitePill({this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final fill =
        dark ? AppColors.darkSurfaceElevated : AppColors.heroChipFill(context);
    final ink = AppColors.resolveInk(
      dark ? AppColors.brandBright : AppPastel.pillInk,
      Color.alphaBlend(
          fill,
          dark
              ? AppColors.darkSurfaceAlt
              : AppColors.palette.resolvedLightHeroFill),
    );
    return Container(
      constraints: const BoxConstraints(minHeight: AppSpacing.badgeHeight),
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md, vertical: AppSpacing.xs),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: dark ? Border.all(color: AppColors.borderDark) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            AppSvgIcon(
              icon!,
              size: 12,
              color: ink,
            ),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PastelSummaryBox extends StatelessWidget {
  final Color surface;
  final Color accent;
  final String svgAsset;
  final double rotationDegrees;
  final String label;
  final double? valueMinor;
  final String? textValue;
  final bool hidden;

  const _PastelSummaryBox({
    required this.surface,
    required this.accent,
    required this.svgAsset,
    this.rotationDegrees = 0,
    required this.label,
    this.valueMinor,
    this.textValue,
    required this.hidden,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final ink =
        dark ? AppColors.textPrimary(context) : AppPastel.inkOn(surface);
    final labelInk =
        dark ? AppColors.textSecondary(context) : ink.withValues(alpha: 0.86);
    final iconColor = AppColors.resolveInk(accent, surface);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: dark ? Border.all(color: AppColors.borderDark) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (dark)
                Container(
                  width: 24,
                  height: 24,
                  margin: const EdgeInsets.only(right: 6),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: AppSvgIcon(
                      svgAsset,
                      size: 13,
                      color: iconColor,
                      rotationDegrees: rotationDegrees,
                    ),
                  ),
                )
              else ...[
                AppSvgIcon(
                  svgAsset,
                  size: 13,
                  color: iconColor,
                  rotationDegrees: rotationDegrees,
                ),
                const SizedBox(width: 5),
              ],
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: labelInk,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (valueMinor != null)
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: AppRollingNumber(
                value: valueMinor!,
                format: (v) => Formatters.currency.format(v),
                hidden: hidden,
                hiddenText: '₹ ••••',
                announce: false,
                size: RollingNumberSize.md,
                style: AppText.amount(
                  context,
                  size: 22,
                  weight: FontWeight.w700,
                  color: hidden ? ink : iconColor,
                ),
              ),
            )
          else
            Text(
              textValue ?? '—',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
        ],
      ),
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
