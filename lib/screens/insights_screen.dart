import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/transaction_model.dart';
import '../providers/transaction_provider.dart';
import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import '../utils/budget_math.dart';
import '../utils/formatters.dart';
import '../utils/period_math.dart';
import '../widgets/animated_progress_bar.dart';
import '../widgets/app_badge.dart';
import '../widgets/app_logo.dart';
import '../widgets/app_page_route.dart';
import '../widgets/app_rolling_number.dart';
import '../widgets/fade_slide_in.dart';
import '../widgets/gradient_hero_card.dart';
import '../widgets/glass_card.dart';
import '../widgets/insight_cards.dart';
import 'assistant_screen.dart';
import 'summary_screen.dart';import '../widgets/app_svg_icon.dart';


class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TransactionProvider>();
    // The shell keeps this tab mounted, so it no longer rebuilds on every visit.
    // The month totals below are derived from DateTime.now(), so subscribe to
    // the tab's ticker state: the screen rebuilds when the tab is shown again
    // and cannot display a stale month after the clock rolled over.
    TickerMode.valuesOf(context);
    final metrics = _buildMetrics(provider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.md,
            AppSpacing.page,
            AppSpacing.tabBottomInset(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: const [AppLogo(size: 34, showWordmark: true)]),
              const SizedBox(height: AppSpacing.xl),
              Text('Insights', style: AppText.h1(context)),
              const SizedBox(height: 4),
              Text('Understand your spending at a glance',
                  style: AppText.body(context)),
              const SizedBox(height: AppSpacing.xl),
              FadeSlideIn(
                index: 0,
                child: _monthlySummary(context, metrics, provider.monthlyBudgetMinor),
              ),
              const SizedBox(height: AppSpacing.lg),
              FadeSlideIn(
                index: 2,
                child: InsightComparisons(transactions: provider.transactions),
              ),
              const SizedBox(height: AppSpacing.lg),
              FadeSlideIn(
                index: 5,
                child: GlassCard(
                  onTap: () => Navigator.of(context).push(
                    AppPageRoute(builder: (_) => const SummaryScreen()),
                  ),
                  child: Row(
                    children: [
                      AppGlyphIcon(Icons.summarize_rounded,
                          color: AppColors.brandInk(context)),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text('Financial summary',
                            style: AppText.title(context)),
                      ),
                      AppGlyphIcon(Icons.chevron_right_rounded,
                          color: AppColors.textTertiary(context)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              FadeSlideIn(index: 6, child: _buildSmartTip(context, metrics)),
              const SizedBox(height: AppSpacing.lg),
              FadeSlideIn(
                index: 7,
                child: _buildAssistantLauncherCard(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  _InsightMetrics _buildMetrics(TransactionProvider provider) {
    // Calendar-month reporting, deliberately separate from the salary cycle.
    // Both months are derived from ONE captured "now" so the pair can never
    // straddle a midnight rollover, and membership is decided on the LOCAL
    // calendar day.
    final now = DateTime.now();
    final thisMonth = PeriodMath.calendarMonth(now);
    final lastMonth =
        PeriodMath.calendarMonth(DateTime(now.year, now.month - 1));

    bool inMonthExpense(TransactionModel t, DateTimeRange month) =>
        !t.isExcluded &&
        t.type == TransactionType.expense &&
        PeriodMath.containsLocalDate(month, t.date);

    bool inMonthIncome(TransactionModel t, DateTimeRange month) =>
        !t.isExcluded &&
        t.type == TransactionType.income &&
        PeriodMath.containsLocalDate(month, t.date);

    final currentMonthTx = provider.transactions
        .where((t) => inMonthExpense(t, thisMonth))
        .toList();
    final lastMonthTx =
        provider.transactions.where((t) => inMonthExpense(t, lastMonth)).toList();

    final currentTotal =
        currentMonthTx.fold<int>(0, (sum, t) => sum + t.amountMinor);
    final lastTotal = lastMonthTx.fold<int>(0, (sum, t) => sum + t.amountMinor);
    final currentIncomeTotal = provider.transactions
        .where((t) => inMonthIncome(t, thisMonth))
        .fold<int>(0, (sum, t) => sum + t.amountMinor);

    double percentChange = 0;
    if (lastTotal > 0) {
      percentChange = (currentTotal - lastTotal) * 100.0 / lastTotal;
    }

    final categoryMap = <String, int>{};
    for (final t in currentMonthTx) {
      categoryMap[t.category] = (categoryMap[t.category] ?? 0) + t.amountMinor;
    }

    final sortedCategories = categoryMap.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final topCategory =
        sortedCategories.isEmpty ? 'No data' : sortedCategories.first.key;

    return _InsightMetrics(
      currentTotal: currentTotal,
      currentIncomeTotal: currentIncomeTotal,
      percentChange: percentChange,
      hasPreviousMonth: lastTotal > 0,
      topCategory: topCategory,
    );
  }

  Widget _monthlySummary(
    BuildContext context,
    _InsightMetrics metrics,
    int monthlyBudgetMinor,
  ) {
    final dark = AppColors.isDark(context);
    final changeValue = !metrics.hasPreviousMonth
        ? null
        : '${metrics.percentChange > 0 ? '+' : ''}'
            '${metrics.percentChange.toStringAsFixed(1)}%';
    final netMinor = metrics.currentIncomeTotal - metrics.currentTotal;
    final budgetProgress = BudgetProgress(
      spentMinor: metrics.currentTotal,
      budgetMinor: monthlyBudgetMinor,
    );

    return GlassCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Cash flow · ${DateFormat('MMMM yyyy').format(DateTime.now())}',
                  style: AppText.title(context),
                ),
              ),
              if (changeValue != null)
                TrendBadge(
                  label: changeValue,
                  positive: metrics.percentChange <= 0,
                  icon: metrics.percentChange <= 0
                      ? Icons.south_east_rounded
                      : Icons.north_east_rounded,
                )
              else
                AppGlyphIcon(Icons.calendar_month_rounded,
                    color: AppColors.brandInk(context), size: 20),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text('Monthly spending', style: AppText.label(context)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AppRollingNumber(
              value: metrics.currentTotal.toDouble(),
              format: (v) => Formatters.currency.format(v),
              semanticLabel: 'Monthly spending',
              style: AppText.amount(context, size: 32, weight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.isPastelPalette
                  ? (dark ? AppPastel.darkSurfaceAlt : AppPastel.lightBg)
                  : (dark ? AppColors.darkSurfaceAlt : AppColors.surfaceMuted),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _cashFlowCell(
                    context,
                    label: 'Income',
                    numericMinor: metrics.currentIncomeTotal,
                    color: AppColors.isPastelPalette
                        ? (dark ? AppPastel.mint : AppPastel.positiveInk)
                        : AppColors.incomeGreen,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _cashFlowCell(
                    context,
                    label: 'Net flow',
                    numericMinor: netMinor,
                    color: AppColors.isPastelPalette
                        ? (netMinor >= 0
                            ? (dark ? AppPastel.mint : AppPastel.positiveInk)
                            : (dark
                                ? const Color(0xFFFF9AA5)
                                : AppPastel.negativeInk))
                        : (netMinor >= 0
                            ? AppColors.incomeGreen
                            : AppColors.expenseRed),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _cashFlowCell(
                    context,
                    label: 'Top category',
                    value: metrics.topCategory,
                    color: AppColors.textPrimary(context),
                  ),
                ),
              ],
            ),
          ),
          if (budgetProgress.hasBudget) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Budget utilization',
                    style: AppText.label(context),
                  ),
                ),
                Text(
                  '${budgetProgress.percentUsed}% of ${Formatters.currency.format(budgetProgress.budgetMinor)}',
                  style: AppText.label(context).copyWith(
                    color: budgetProgress.isOver
                        ? AppColors.expenseRed
                        : AppColors.textPrimary(context),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            AnimatedProgressBar(
              fraction: budgetProgress.ringFraction,
              height: 8,
              color:
                  budgetProgress.isOver ? AppColors.expenseRed : AppColors.brand,
              trackColor: AppColors.border(context),
              semanticLabel: 'Monthly budget utilization',
            ),
          ],
        ],
      ),
    );
  }

  Widget _cashFlowCell(
    BuildContext context, {
    required String label,
    String? value,
    int? numericMinor,
    required Color color,
  }) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.caption(context)),
          const SizedBox(height: 2),
          if (numericMinor != null)
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: AppRollingNumber(
                value: numericMinor.toDouble(),
                format: (v) => Formatters.currency.format(v),
                announce: false,
                size: RollingNumberSize.md,
                style: AppText.amount(
                  context,
                  size: 13.5,
                  weight: FontWeight.w700,
                  color: color,
                ),
              ),
            )
          else
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value ?? '—',
                maxLines: 1,
                style: AppText.weight(AppText.bodyStrong(context), FontWeight.w700)
                    .copyWith(color: color),
              ),
            ),
        ],
      );

  Widget _buildAssistantLauncherCard(BuildContext context) {
    return GradientHeroCard(
      sheen: true,
      onTap: () => _openAssistant(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.heroChipFill(context),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: AppGlyphIcon(Icons.smart_toy_rounded,
                    color: AppColors.onHero(context)),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.heroChipFill(context),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text('Tap to open',
                    style:
                        AppText.onGradient(size: 11, weight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('Ask SpendSense AI',
              style: AppText.onGradient(size: 24, weight: FontWeight.w800)),
          const SizedBox(height: AppSpacing.sm),
          // `height: 1.4` was the clipping cause: a 1.4x line box over two
          // lines needs 2.8 * fontSize of vertical space, which overran the
          // card's 2-line budget and cut the third line mid-glyph instead of
          // drawing an ellipsis. Dropping `height` (the font's natural metrics
          // fit two lines) keeps the type size and weight intact and lets
          // `maxLines: 2` ellipsize as intended for any future longer copy.
          Text(
            'Ask about transactions, preview exclusions, or undo a change — '
            'calculated on-device, with optional Gemini assistance.',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppText.onGradient(size: 13, opacity: 0.9),
          ),
        ],
      ),
    );
  }

  Widget _buildSmartTip(BuildContext context, _InsightMetrics metrics) {
    String tip = 'Spending is steady. Ask the bot what drove the month.';

    if (metrics.currentTotal > 10000) {
      tip =
          'High spending detected. Ask the bot for top merchants and trim ideas.';
    } else if (metrics.percentChange > 20) {
      tip =
          'This month jumped sharply. A follow-up about categories will help.';
    } else if (metrics.percentChange < -10) {
      tip = 'You are spending less than last month. Ask what improved most.';
    }

    return GlassCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              gradient: AppColors.accentHeroGradient(context),
              borderRadius: BorderRadius.circular(14),
            ),
            child: AppGlyphIcon(Icons.lightbulb_rounded,
                color: AppColors.onAccentHero(context)),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Smart tip', style: AppText.title(context)),
                const SizedBox(height: 6),
                Text(tip, style: AppText.body(context)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openAssistant(BuildContext context) {
    AppPageRoute.pushOnce(
      context,
      name: AssistantScreen.routeName,
      builder: (_) => const AssistantScreen(),
    );
  }
}

class _InsightMetrics {
  final int currentTotal;
  final int currentIncomeTotal;
  final double percentChange;
  final bool hasPreviousMonth;
  final String topCategory;

  const _InsightMetrics({
    required this.currentTotal,
    required this.currentIncomeTotal,
    required this.percentChange,
    required this.hasPreviousMonth,
    required this.topCategory,
  });
}
