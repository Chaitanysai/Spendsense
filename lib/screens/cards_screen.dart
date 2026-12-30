import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../providers/period_provider.dart';
import '../providers/transaction_provider.dart';
import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import '../utils/formatters.dart';
import '../widgets/animated_progress_bar.dart';
import '../widgets/app_badge.dart';
import '../widgets/app_donut_chart.dart';
import '../widgets/app_expanding_search.dart';
import '../widgets/app_rolling_number.dart';
import '../widgets/app_states.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_hero_card.dart';
import '../widgets/page_entry.dart';
import '../widgets/section_header.dart';import '../widgets/app_svg_icon.dart';


/// Payment-instrument roll-ups.
///
/// SpendSense has no card or bank integration, so this screen deliberately
/// reports only what the SMS parser and manual entries already record per
/// transaction: the payment method, the issuing bank, and the account. Nothing
/// here is a live balance and the screen says so.
class CardsScreen extends StatefulWidget {
  const CardsScreen({super.key});

  @override
  State<CardsScreen> createState() => _CardsScreenState();
}

class _CardsScreenState extends State<CardsScreen> {
  String _searchQuery = '';
  bool _searchExpanded = false;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TransactionProvider>();
    final period = context.watch<PeriodProvider>().currentPeriod;
    final tracked = provider.trackedTransactions.toList();

    if (tracked.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.lg,
              AppSpacing.page,
              AppSpacing.tabBottomInset(context),
            ),
            children: [
              Text('Payment instruments', style: AppText.h1(context)),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Spending grouped by payment method, bank and account',
                style: AppText.body(context),
              ),
              const SizedBox(height: AppSpacing.xxl),
              AppEmptyState(
                icon: Icons.credit_card_off_rounded,
                title: 'No instruments yet',
                message: 'Once SpendSense has parsed transactions, this screen '
                    'will group your spending by how you paid.',
              ),
            ],
          ),
        ),
      );
    }

    // Canonical scope: the same rows and the same filter Home's cycle card
    // uses, so "Total spend" here reconciles with Home by construction rather
    // than by coincidence. See [TransactionProvider.spendingStatsForPeriod].
    final q = _searchQuery.trim().toLowerCase();
    final allMethods =
        provider.spendingStatsForPeriod(period, (t) => t.paymentMethod);
    final byMethod = q.isEmpty
        ? allMethods
        : Map.fromEntries(
            allMethods.entries.where((e) => e.key.toLowerCase().contains(q)),
          );
    final rawBank = provider.spendingStatsForPeriod(period, (t) => t.bank);
    final byBank = q.isEmpty
        ? rawBank
        : Map.fromEntries(
            rawBank.entries.where((e) => e.key.toLowerCase().contains(q)),
          );
    final rawAccount =
        provider.spendingStatsForPeriod(period, (t) => t.account);
    final byAccount = q.isEmpty
        ? rawAccount
        : Map.fromEntries(
            rawAccount.entries.where((e) => e.key.toLowerCase().contains(q)),
          );
    final totalSpent = provider.spendingTotalForPeriod(period);
    final expenseCount = provider.expensesInPeriod(period).length;
    final periodLabel = _periodLabel(period);

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBody: true,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.lg,
                  AppSpacing.page,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 48,
                      child: Stack(
                        alignment: Alignment.centerRight,
                        children: [
                          Positioned.fill(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 56),
                                child: AnimatedOpacity(
                                  duration: const Duration(milliseconds: 160),
                                  opacity: _searchExpanded ? 0 : 1,
                                  child: IgnorePointer(
                                    ignoring: _searchExpanded,
                                    child: Text(
                                      'Payment instruments',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppText.h1(context),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          AppExpandingSearch(
                            query: _searchQuery,
                            expanded: _searchExpanded,
                            side: ExpandingSearchSide.end,
                            placeholder: 'Filter cards…',
                            onExpandedChanged: (v) =>
                                setState(() => _searchExpanded = v),
                            onChanged: (v) => setState(() => _searchQuery = v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Where your money moved, grouped by how you paid',
                      style: AppText.body(context),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    PageEntrance(
                      child: _HeroSummary(
                        totalSpent: totalSpent,
                        methodCount: allMethods.length,
                        transactionCount: expenseCount,
                        periodLabel: periodLabel,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.xxl,
              AppSpacing.page,
              AppSpacing.tabBottomInset(context),
            ),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                if (totalSpent == 0)
                  GlassCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('No spending in this period',
                            style: AppText.title(context)),
                        const SizedBox(height: 4),
                        Text(
                          'Transactions outside $periodLabel are not included. '
                          'Switch the period in Settings to see another cycle.',
                          style: AppText.body(context),
                        ),
                      ],
                    ),
                  )
                else ...[
                  if (AppColors.isPastelPalette && allMethods.length > 1) ...[
                    PageEntrance(
                      index: 1,
                      child: GlassCard(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: AppDonutChart(
                          slices: [
                            for (final (i, entry) in allMethods.entries.indexed)
                              if (entry.value.spent > 0)
                                DonutCategorySlice(
                                  label: entry.key,
                                  amountMinor: entry.value.spent,
                                  color: AppPastel.instrumentSeries[
                                    i % AppPastel.instrumentSeries.length
                                  ],
                                ),
                          ],
                          totalLabel: 'By method',
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                  ],
                  const PageEntrance(
                    index: 1,
                    child: SectionHeader(title: 'By payment method'),
                  ),
                  PageEntrance(
                    index: 1,
                    child: _InstrumentCard(
                        stats: byMethod, kind: _InstrumentKind.method),
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                  const PageEntrance(
                    index: 2,
                    child: SectionHeader(title: 'By bank'),
                  ),
                  PageEntrance(
                    index: 2,
                    child: _InstrumentCard(
                        stats: byBank, kind: _InstrumentKind.bank),
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                  const PageEntrance(
                    index: 3,
                    child: SectionHeader(title: 'By account'),
                  ),
                  PageEntrance(
                    index: 3,
                    child: _InstrumentCard(
                        stats: byAccount, kind: _InstrumentKind.account),
                  ),
                ],
                const SizedBox(height: AppSpacing.xxl),
                const _SourceNote(),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  /// "1 Oct – 31 Oct" — the exact window every figure on this screen covers.
  static String _periodLabel(DateTimeRange period) {
    final fmt = DateFormat('d MMM');
    return '${fmt.format(period.start)} – ${fmt.format(period.end)}';
  }
}

enum _InstrumentKind { method, bank, account }

class _HeroSummary extends StatelessWidget {
  final int totalSpent;
  final int methodCount;
  final int transactionCount;
  final String periodLabel;

  const _HeroSummary({
    required this.totalSpent,
    required this.methodCount,
    required this.transactionCount,
    required this.periodLabel,
  });

  @override
  Widget build(BuildContext context) {
    return GradientHeroCard(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      gradient: AppColors.heroSurfaceGradient(context),
      glow: false,
      sheen: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'TOTAL SPEND · ${periodLabel.toUpperCase()}',
            style: AppText.onGradient(
              size: 10,
              weight: FontWeight.w700,
              letterSpacing: 1.3,
            ).copyWith(color: AppColors.onHero(context, alpha: 0.78)),
          ),
          const SizedBox(height: AppSpacing.md),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AppRollingNumber(
              value: totalSpent.toDouble(),
              format: (v) => Formatters.currency.format(v),
              color: AppColors.onHero(context),
              semanticLabel: 'Total spend',
              style: AppText.onGradient(size: 34, weight: FontWeight.w800)
                  .copyWith(color: AppColors.onHero(context)),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Container(
            height: 1,
            color: AppColors.onHero(context, alpha: 0.18),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: _HeroStat(
                  label: methodCount == 1
                      ? 'payment method'
                      : '$methodCount payment methods',
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: _HeroStat(label: '$transactionCount transactions'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  final String label;
  const _HeroStat({required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppGlyphIcon(Icons.circle,
            size: 6, color: AppColors.onHero(context, alpha: 0.7)),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.onGradient(size: 12, weight: FontWeight.w600)
                .copyWith(color: AppColors.onHero(context)),
          ),
        ),
      ],
    );
  }
}

class _InstrumentCard extends StatelessWidget {
  final Map<String, InstrumentStat> stats;
  final _InstrumentKind kind;

  const _InstrumentCard({required this.stats, required this.kind});

  @override
  Widget build(BuildContext context) {
    final entries = stats.entries.toList()
      ..sort((a, b) => b.value.spent.compareTo(a.value.spent));

    final grandTotal = entries.fold<int>(0, (s, e) => s + e.value.spent);

    if (entries.isEmpty) {
      return GlassCard(
        child: Text('Nothing recorded yet.', style: AppText.body(context)),
      );
    }

    return GlassCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0)
              Divider(color: AppColors.border(context), height: AppSpacing.xxl),
            _InstrumentRow(
              name: entries[i].key,
              icon: _iconFor(entries[i].key, kind),
              color: AppColors.chartPalette[i % AppColors.chartPalette.length],
              stat: entries[i].value,
              share: grandTotal > 0 ? entries[i].value.spent / grandTotal : 0,
              index: i,
            ),
          ],
        ],
      ),
    );
  }

  static IconData _iconFor(String name, _InstrumentKind kind) {
    final n = name.toLowerCase();
    switch (kind) {
      case _InstrumentKind.method:
        if (n.contains('upi')) return Icons.qr_code_rounded;
        if (n.contains('card') || n.contains('credit')) {
          return Icons.credit_card_rounded;
        }
        if (n.contains('wallet')) return Icons.account_balance_wallet_rounded;
        if (n.contains('net') || n.contains('bank')) {
          return Icons.account_balance_rounded;
        }
        if (n.contains('cash')) return Icons.payments_rounded;
        return Icons.swap_horiz_rounded;
      case _InstrumentKind.bank:
        return Icons.account_balance_rounded;
      case _InstrumentKind.account:
        return Icons.credit_card_rounded;
    }
  }
}

class _InstrumentRow extends StatelessWidget {
  final String name;
  final IconData icon;
  final Color color;
  final InstrumentStat stat;
  final double share;
  final int index;

  const _InstrumentRow({
    required this.name,
    required this.icon,
    required this.color,
    required this.stat,
    required this.share,
    required this.index,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: AppColors.wash(context, color),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: AppGlyphIcon(
            icon,
            size: 20,
            color: AppColors.inkOnWash(context, color),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.bodyStrong(context),
              ),
              const SizedBox(height: 3),
              Text(
                '${stat.count} transaction${stat.count == 1 ? '' : 's'}'
                '${stat.received > 0 ? ' · ${Formatters.currency.format(stat.received)} in' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption(context),
              ),
              const SizedBox(height: 6),
              AnimatedProgressBar(
                fraction: share,
                height: 4,
                color: color,
                trackColor: AppColors.surfaceAlt(context),
                delay: Duration(milliseconds: 30 * (index.clamp(0, 8))),
                semanticLabel: '$name share of spending',
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              Formatters.currency.format(stat.spent),
              style: AppText.amount(context, size: 14),
            ),
            const SizedBox(height: 4),
            AppBadge(
              label: '${(share * 100).toStringAsFixed(1)}%',
              tone: color,
            ),
          ],
        ),
      ],
    );
  }
}

/// States the provenance of these figures so the screen cannot be misread as a
/// bank feed.
class _SourceNote extends StatelessWidget {
  const _SourceNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt(context),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppGlyphIcon(Icons.info_outline_rounded,
              size: 17, color: AppColors.textSecondary(context)),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              'These totals are derived from transactions SpendSense parsed '
              'from your SMS inbox and entries you added manually. SpendSense '
              'does not connect to any bank, card network or UPI directory, so '
              'nothing here is a live balance.',
              style: AppText.bodySmall(context),
            ),
          ),
        ],
      ),
    );
  }
}
