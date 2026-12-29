import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import '../utils/budget_math.dart';
import '../utils/formatters.dart';
import 'animated_progress_bar.dart';
import 'app_badge.dart';

/// Enterprise monthly budget utilization card body: period, limit, spent,
/// horizontal progress bar, and contrast-safe status indicator.
class BudgetSummary extends StatelessWidget {
  final BudgetProgress progress;

  /// Heading for the budget period, e.g. "1 Oct – 31 Oct".
  final String periodLabel;

  const BudgetSummary({
    super.key,
    required this.progress,
    required this.periodLabel,
  });

  @override
  Widget build(BuildContext context) {
    final hasBudget = progress.hasBudget;
    final over = progress.isOver;
    final full =
        hasBudget && !over && progress.spentMinor == progress.budgetMinor;
    final nearLimit = hasBudget && !over && !full && progress.percentUsed >= 80;

    final Color tone = !hasBudget
        ? AppColors.textTertiary(context)
        : over
            ? AppColors.expenseRed
            : (full || nearLimit)
                ? AppColors.warning
                : AppColors.incomeGreen;
    final IconData icon = !hasBudget
        ? Icons.tune_rounded
        : over
            ? Icons.error_outline_rounded
            : (full || nearLimit)
                ? Icons.warning_amber_rounded
                : Icons.check_circle_outline_rounded;
    final String status = !hasBudget
        ? 'Set a budget'
        : over
            ? '${Formatters.currency.format(progress.overMinor)} over budget '
                '(+${progress.overPercent}%)'
            : full
                ? 'Budget fully used'
                : '${Formatters.currency.format(progress.remainingMinor)} left';

    final spentText = 'Spent ${Formatters.currency.format(progress.spentMinor)}'
        '${hasBudget ? ' · ${progress.percentUsed}% used' : ''}';

    final barTone = !hasBudget
        ? AppColors.textTertiary(context)
        : over
            ? AppColors.expenseRed
            : (full || nearLimit)
                ? AppColors.warning
                : AppColors.brand;

    return Semantics(
      container: true,
      label: !hasBudget
          ? 'No budget set. $spentText'
          : '$spentText of '
              '${Formatters.currency.format(progress.budgetMinor)}. $status',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      periodLabel.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.overline(context),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Budget limit',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.label(context),
                    ),
                  ],
                ),
              ),
              if (hasBudget) ...[
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      '${progress.percentUsed}%',
                      maxLines: 1,
                      style: AppText.amount(
                        context,
                        size: 16,
                        weight: FontWeight.w800,
                        color: over
                            ? AppColors.expenseRed
                            : AppColors.brandInk(context),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              hasBudget
                  ? Formatters.currency.format(progress.budgetMinor)
                  : 'No budget set',
              maxLines: 1,
              style: AppText.amount(context, size: 22),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _UsageBar(
            fraction: hasBudget ? progress.ringFraction : 0,
            tone: barTone,
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                spentText,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.bodySmall(context).copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary(context),
                ),
              ),
              AppBadge(
                label: status,
                tone: tone,
                icon: icon,
                fontSize: 11,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _UsageBar extends StatelessWidget {
  final double fraction;
  final Color tone;

  const _UsageBar({required this.fraction, required this.tone});

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final isPastel = AppColors.isPastelPalette;
    final track = isPastel
        ? (dark ? const Color(0xFF2B3D34) : AppPastel.softGrey)
        : (dark
            ? Colors.white.withValues(alpha: 0.10)
            : AppColors.surfaceMuted);

    return AnimatedProgressBar(
      fraction: fraction.isNaN ? 0 : fraction,
      height: isPastel ? 12 : 10,
      trackColor: track,
      semanticLabel: 'Budget used',
      color: tone,
    );
  }
}
