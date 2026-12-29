import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/transaction_model.dart';
import '../services/spending_insights.dart';
import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import '../utils/formatters.dart';
import '../utils/period_math.dart';
import 'app_badge.dart';
import 'app_compare_bars.dart';
import 'app_donut_chart.dart';
import 'app_rolling_number.dart';
import 'category_spending_bars.dart';
import 'glass_card.dart';

/// "12.3% more" / "5.0% less" text for a tenths-of-percent change.
String describeChange(int? tenths, {String basis = 'last period'}) {
  if (tenths == null) return 'No spending in the comparison period';
  if (tenths == 0) return 'Same as $basis';
  final value = (tenths.abs() / 10).toStringAsFixed(1);
  return '$value% ${tenths > 0 ? 'more' : 'less'} than $basis';
}

/// Week/month comparisons, category breakdown, largest expenses and a
/// six-month trend — all recomputed from [transactions] on every build.
class InsightComparisons extends StatelessWidget {
  final List<TransactionModel> transactions;
  final DateTime? now;

  const InsightComparisons({super.key, required this.transactions, this.now});

  @override
  Widget build(BuildContext context) {
    final clock = now ?? DateTime.now();
    final week = SpendingInsights.weekOverWeek(transactions, clock);
    final month = SpendingInsights.monthOverMonth(transactions, clock);
    final monthRange = PeriodMath.calendarMonth(clock);
    final breakdown =
        SpendingInsights.categoryBreakdown(transactions, monthRange);
    final largest = SpendingInsights.largestExpenses(transactions, monthRange);
    final trend = SpendingInsights.monthlyTrend(transactions, clock);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ComparisonCard(week: week, month: month),
        const SizedBox(height: AppSpacing.lg),
        _BreakdownCard(shares: breakdown),
        const SizedBox(height: AppSpacing.lg),
        _LargestCard(expenses: largest),
        const SizedBox(height: AppSpacing.lg),
        _TrendCard(months: trend),
      ],
    );
  }
}

String _range(DateTimeRange r) {
  final f = DateFormat('d MMM');
  return r.start == r.end
      ? f.format(r.start)
      : '${f.format(r.start)} – ${f.format(r.end)}';
}

class _ComparisonCard extends StatelessWidget {
  final PeriodComparison week;
  final PeriodComparison month;

  const _ComparisonCard({required this.week, required this.month});

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Comparisons', style: AppText.title(context)),
          const SizedBox(height: AppSpacing.md),
          _line(context, 'This week', week, 'last week'),
          const SizedBox(height: AppSpacing.md),
          _line(context, 'This month', month, 'last month'),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Each period is compared with the same number of days earlier, '
            'so a partly finished week or month is never judged against a '
            'full one. Income is not subtracted from spending.',
            style: AppText.caption(context),
          ),
        ],
      ),
    );
  }

  Widget _line(
      BuildContext context, String title, PeriodComparison c, String basis) {
    final tenths = c.changeTenthsOfPercent;
    final dark = AppColors.isDark(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkSurfaceAlt : AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: AppText.label(context))),
              Text(Formatters.currency.format(c.currentMinor),
                  style: AppText.amount(context, size: 16)),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_range(c.current)}  vs  ${_range(c.previous)} '
                  '(${Formatters.currency.format(c.previousMinor)})',
                  style: AppText.caption(context),
                ),
              ),
              if (tenths != null && tenths != 0)
                TrendBadge(
                  label: '${(tenths.abs() / 10).toStringAsFixed(1)}%',
                  positive: tenths <= 0,
                  icon: tenths < 0
                      ? Icons.south_east_rounded
                      : Icons.north_east_rounded,
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            describeChange(tenths, basis: basis),
            style: AppText.bodySmall(context),
          ),
        ],
      ),
    );
  }
}

class _BreakdownCard extends StatelessWidget {
  final List<CategoryShare> shares;

  const _BreakdownCard({required this.shares});

  @override
  Widget build(BuildContext context) {
    final totals = <String, int>{
      for (final s in shares) s.category: s.amountMinor,
    };
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                  child: Text('Category breakdown',
                      style: AppText.title(context))),
              Text('THIS MONTH', style: AppText.overline(context)),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (shares.isEmpty)
            Text('No spending this month yet.', style: AppText.body(context))
          else if (AppColors.isPastelPalette)
            AppDonutChart(
              slices: [
                for (final s in shares)
                  DonutCategorySlice(
                    label: s.category,
                    amountMinor: s.amountMinor,
                    color: AppPastel.categoryChartColor(s.category),
                  ),
              ],
              totalLabel: 'This month',
            )
          else
            CategorySpendingBars(
              totalsMinor: totals,
              maxRows: 6,
              showComposition: true,
            ),
        ],
      ),
    );
  }
}

class _LargestCard extends StatelessWidget {
  final List<TransactionModel> expenses;

  const _LargestCard({required this.expenses});

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                  child:
                      Text('Largest expenses', style: AppText.title(context))),
              Text('THIS MONTH', style: AppText.overline(context)),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (expenses.isEmpty)
            Text('No expenses this month yet.', style: AppText.body(context))
          else
            for (final t in expenses)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t.merchant,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.label(context).copyWith(
                                  color: AppColors.textPrimary(context))),
                          Text(
                            '${t.category} · ${DateFormat('d MMM').format(t.date)}',
                            style: AppText.caption(context),
                          ),
                        ],
                      ),
                    ),
                    Text(Formatters.currency.format(t.amountMinor),
                        style: AppText.amount(context, size: 14)),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _TrendCard extends StatelessWidget {
  final List<MonthTotal> months;

  const _TrendCard({required this.months});

  @override
  Widget build(BuildContext context) {
    final maxMinor =
        months.fold<int>(0, (m, e) => e.amountMinor > m ? e.amountMinor : m);
    if (AppColors.isPastelPalette && months.isNotEmpty && maxMinor > 0) {
      return AppCompareBars(
        title: 'Spending trend · 6 months',
        axisLabels: [for (final m in months) DateFormat('MMM').format(m.month)],
        periods: [
          CompareBarsPeriod(
            id: '6m',
            label: '6 months',
            valuesMinor: [for (final m in months) m.amountMinor],
            bucketLabels: [
              for (final m in months)
                DateFormat('MMMM yyyy').format(m.month) +
                    (m.isPartial ? ' (in progress)' : ''),
            ],
          ),
        ],
        showComparisonOutlines: false,
        biggestDayLabel: 'Peak month',
        dailyAverageLabel: 'Monthly avg',
        goodDirection: RollingDeltaDirection.down,
      );
    }
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                  child: Text('Spending trend', style: AppText.title(context))),
              Text('6 MONTHS', style: AppText.overline(context)),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (maxMinor == 0)
            Text('No spending recorded in the last six months.',
                style: AppText.body(context))
          else
            SizedBox(
              height: 156,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final m in months)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                m.amountMinor == 0
                                    ? '—'
                                    : Formatters.currency.format(m.amountMinor),
                                maxLines: 1,
                                style: AppText.amount(
                                  context,
                                  size: 10.5,
                                  color: m.isPartial
                                      ? AppColors.brandInk(context)
                                      : AppColors.textSecondary(context),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              height: 92,
                              alignment: Alignment.bottomCenter,
                              decoration: m.amountMinor == 0
                                  ? null
                                  : BoxDecoration(
                                      color: AppColors.brand
                                          .withValues(alpha: 0.06),
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.sm),
                                    ),
                              child: AnimatedContainer(
                                duration: AppMotion.respect(
                                    context, AppMotion.chart),
                                curve: AppMotion.easeOut,
                                width: double.infinity,
                                height: m.amountMinor == 0
                                    ? 4
                                    : (92 * (m.amountMinor / maxMinor))
                                        .clamp(8.0, 92.0),
                                decoration: BoxDecoration(
                                  color: m.amountMinor == 0
                                      ? AppColors.border(context)
                                      : m.isPartial
                                          ? AppColors.brandBright
                                          : AppColors.brand,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.sm),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              DateFormat('MMM').format(m.month),
                              maxLines: 1,
                              softWrap: false,
                              style: AppText.caption(context).copyWith(
                                fontWeight: m.isPartial
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: m.isPartial
                                    ? AppColors.textPrimary(context)
                                    : AppColors.textTertiary(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (months.isNotEmpty && maxMinor > 0) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'The latest month is still in progress.',
              style: AppText.caption(context),
            ),
          ],
        ],
      ),
    );
  }
}
