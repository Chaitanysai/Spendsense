import 'package:spendsense/utils/startup_trace.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/transaction_model.dart';
import '../providers/auth_provider.dart';
import '../providers/period_provider.dart';
import '../providers/planner_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/transaction_provider.dart';
import '../services/bill_detection_service.dart';
import '../services/sound_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_icons.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import '../utils/budget_math.dart';
import '../utils/dashboard_sections.dart';
import '../utils/formatters.dart';
import '../utils/period_math.dart';
import '../widgets/app_page_route.dart';
import '../widgets/app_states.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/budget_summary.dart';
import '../widgets/category_breakdown_card.dart';
import '../widgets/cycle_hero.dart';
import '../widgets/glass_card.dart';
import '../widgets/home_action_dock.dart';
import '../widgets/home_update_banner.dart';
import '../widgets/icon_well.dart';
import '../widgets/page_entry.dart';
import '../widgets/pressable.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/quick_action_tile.dart';
import '../widgets/section_header.dart';
import '../widgets/sms_import_prompt.dart';
import '../widgets/spending_week_card.dart';
import '../widgets/theme_toggle.dart';
import '../widgets/transaction_tile.dart';
import '../widgets/upcoming_bills_card.dart';
import 'activity_screen.dart';
import 'add_transaction_screen.dart';
import 'bills_screen.dart';
import 'budgets_screen.dart';
import 'voice_payment_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _didCheckSmsStartDate = false;

  /// Whether the Home tab was visible at the last dependency change. The shell
  /// keeps this screen alive across tab switches, so it is no longer rebuilt on
  /// every visit. The start-date check used to run on each return as a side
  /// effect of that rebuild, so it is re-armed here when the tab reappears.
  bool _tabActive = true;

  /// Local privacy toggle for the headline figure. Deliberately not persisted:
  /// it is a "hide it while someone is looking" affordance, not a preference.
  bool _balanceVisible = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = TickerMode.valuesOf(context).enabled;
    // This runs just before build in the same frame, so build picks up the
    // re-armed check immediately.
    if (active && !_tabActive) _didCheckSmsStartDate = false;
    _tabActive = active;
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<TransactionProvider>(context);
    final auth = context.watch<AuthProvider>();

    if (!_didCheckSmsStartDate &&
        !provider.isLoadingCache &&
        !provider.hasLedgerInitError) {
      _didCheckSmsStartDate = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || provider.hasSmsScanStartDate) return;
        SmsImportPrompt.show(context);
      });
    }

    // Section visibility and history are display preferences only. Absent
    // provider (e.g. an embedded preview) means "show everything".
    final prefs = context.watch<ThemeProvider?>();
    final period = context.watch<PeriodProvider>();
    final showHistory = prefs?.includeHistory ?? false;

    if (provider.isLoadingCache && provider.transactions.isEmpty) {
      return const Scaffold(
          body: Center(
              child: CircularProgressIndicator(
                  semanticsLabel: 'Loading encrypted ledger')));
    }
    StartupTrace.mark('homeBuild');
    final activePeriod = period.currentPeriod;
    final allTransactions = provider.trackedTransactions.toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final allExpenses = allTransactions
        .where((t) => t.type == TransactionType.expense)
        .toList();

    // Home is a current-cycle dashboard. When history is off, every card below
    // the hero (category mix, recent list) is filtered to the active salary
    // cycle, so changing the cycle hides earlier transactions without deleting
    // anything from the encrypted ledger.
    final trackedTransactions = showHistory
        ? allTransactions
        : allTransactions
            .where(
              (t) => PeriodMath.containsLocalDate(activePeriod, t.date),
            )
            .toList();
    final trackedExpenses = showHistory
        ? allExpenses
        : allExpenses
            .where(
              (t) => PeriodMath.containsLocalDate(activePeriod, t.date),
            )
            .toList();
    final planner = context.watch<PlannerProvider?>();
    final detectedBills = const BillDetectionService().detect(
      plans: planner?.plans ?? const [],
      transactions: provider.transactions,
      today: DateTime.now(),
      hiddenBillKeys: planner?.hiddenBillKeys ?? const {},
    );
    // Clears the floating navigation bar *and* the Add button stacked above
    // it, using the bar's real height rather than a fixed guess.
    final scrollBottomInset = AppSpacing.tabBottomInset(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBody: true,
      body: Stack(
        children: [
          AppRefreshIndicator(
            onRefresh: () => provider.syncFromSms(userInitiated: true),
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: PageEntrance(
                    duration: Duration.zero,
                    child: _HeaderSection(
                      auth: auth,
                      provider: provider,
                      balanceVisible: _balanceVisible,
                      onToggleBalance: () =>
                          setState(() => _balanceVisible = !_balanceVisible),
                      onEditDashboard:
                          prefs == null ? null : () => _startEditing(prefs),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.homePage,
                    AppSpacing.homeHeaderGap,
                    AppSpacing.homePage,
                    scrollBottomInset,
                  ),
                  sliver: _editing
                      ? _editSliver(context)
                      : SliverList(
                          delegate: SliverChildListDelegate([
                            PageEntrance(child: _QuickActions()),
                            const SizedBox(height: AppSpacing.homeSectionGap),
                            PageEntrance(
                              index: 1,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  SectionHeader(
                                    title: 'Upcoming bills',
                                    large: true,
                                    actionLabel: 'View all',
                                    actionIcon: Icons.chevron_right_rounded,
                                    onAction: () => Navigator.of(context).push(
                                      AppPageRoute(
                                        builder: (_) => const BillsScreen(),
                                      ),
                                    ),
                                  ),
                                  UpcomingBillsCard(
                                    bills: detectedBills,
                                    onViewAll: () => Navigator.of(context).push(
                                      AppPageRoute(
                                        builder: (_) => const BillsScreen(),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(
                                      height: AppSpacing.homeSectionGap),
                                ],
                              ),
                            ),
                            for (final (sectionIndex, id)
                                in (prefs?.visibleSectionOrder ??
                                        DashboardSection.ids)
                                    .indexed)
                              ..._section(
                                context,
                                id,
                                provider,
                                trackedTransactions,
                                trackedExpenses,
                              ).map(
                                (widget) => PageEntrance(
                                  index: sectionIndex + 2,
                                  fromScale: 0.985,
                                  child: widget,
                                ),
                              ),
                          ]),
                        ),
                ),
              ],
            ),
          ),
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: HomeUpdateBanner(),
            ),
          ),
        ],
      ),
    );
  }

  // ── Dashboard editing ──────────────────────────────────────────────────────

  /// Full order being edited. Held locally so Cancel can discard it; only Done
  /// writes it to preferences.
  List<String> _draftOrder = const [];
  Set<String> _draftHidden = const {};
  bool _editing = false;

  void _startEditing(ThemeProvider prefs) {
    setState(() {
      _draftOrder = prefs.sectionOrder;
      _draftHidden = prefs.hiddenSections;
      _editing = true;
    });
  }

  void _cancelEditing() => setState(() => _editing = false);

  Future<void> _finishEditing() async {
    final prefs = context.read<ThemeProvider?>();
    final order = _draftOrder;
    setState(() => _editing = false);
    await prefs?.setSectionOrder(order);
  }

  Widget _editSliver(BuildContext context) {
    final visible = DashboardSection.visibleInOrder(_draftOrder, _draftHidden);
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) == true;
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: GlassCard(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Edit dashboard', style: AppText.title(context)),
                  const SizedBox(height: 2),
                  Text(
                    'Drag the handle to reorder. Hidden sections stay hidden; '
                    'show them in Settings → Appearance.',
                    style: AppText.body(context),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _cancelEditing,
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: FilledButton(
                          onPressed: _finishEditing,
                          child: const Text('Done'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        SliverReorderableList(
          itemCount: visible.length,
          onReorderItem: (oldIndex, newIndex) => setState(() {
            // onReorderItem already accounts for the removed item; the helper
            // expects the pre-removal index (ReorderableList.onReorder form).
            _draftOrder = DashboardSection.reorderVisible(
              _draftOrder,
              _draftHidden,
              oldIndex,
              newIndex > oldIndex ? newIndex + 1 : newIndex,
            );
          }),
          proxyDecorator: (child, index, animation) => Material(
            color: Colors.transparent,
            elevation: reduce ? 0 : 6,
            shadowColor: AppColors.shadow(context),
            borderRadius: AppRadius.lgAll,
            child: child,
          ),
          itemBuilder: (context, index) {
            final id = visible[index];
            return Padding(
              key: ValueKey(id),
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: GlassCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.md,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        DashboardSection.label(id),
                        style: AppText.title(context),
                      ),
                    ),
                    ReorderableDragStartListener(
                      index: index,
                      child: Semantics(
                        label: 'Reorder ${DashboardSection.label(id)}',
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          child: AppGlyphIcon(
                            Icons.drag_indicator_rounded,
                            color: AppColors.textSecondary(context),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  /// One dashboard section, keyed by its stable id.
  List<Widget> _section(
    BuildContext context,
    String id,
    TransactionProvider provider,
    List<TransactionModel> trackedTransactions,
    List<TransactionModel> trackedExpenses,
  ) {
    switch (id) {
      case DashboardSection.budget:
        return [
          SectionHeader(
            title: 'Monthly budget',
            large: true,
            actionLabel: 'Manage',
            actionIcon: Icons.chevron_right_rounded,
            onAction: () => Navigator.of(context)
                .push(AppPageRoute(builder: (_) => const BudgetsScreen())),
          ),
          const _BudgetCard(),
          const SizedBox(height: AppSpacing.homeSectionGap),
        ];
      case DashboardSection.categories:
        final totals = <String, int>{};
        for (final t in trackedExpenses) {
          totals[t.category] = (totals[t.category] ?? 0) + t.amountMinor;
        }
        final loading =
            provider.isLoadingCache || (provider.isSyncing && totals.isEmpty);
        return [
          const SectionHeader(title: 'Spending by category', large: true),
          if (loading)
            const CategoryBreakdownSkeleton()
          else
            ContentReveal(
              child: CategoryBreakdownCard(
                totalsMinor: totals,
                hidden: !_balanceVisible,
                onCategoryTap: (_) => AppPageRoute.pushOnce(
                  context,
                  name: ActivityScreen.routeName,
                  builder: (_) => const ActivityScreen(),
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.homeSectionGap),
        ];
      case DashboardSection.weekly:
        final loading = provider.isLoadingCache ||
            (provider.isSyncing && trackedExpenses.isEmpty);
        return [
          const SectionHeader(title: 'Last 7 days', large: true),
          if (loading)
            const SpendingWeekSkeleton()
          else
            ContentReveal(
              child: SpendingWeekCard(
                key: const Key('daily-spend-card'),
                hidden: !_balanceVisible,
                // The header says "Last 7 days", so pass the unfiltered
                // history — the cycle-filtered list would drop older days.
                expenses: provider.trackedExpenses.toList(growable: false),
              ),
            ),
          const SizedBox(height: AppSpacing.homeSectionGap),
        ];
      case DashboardSection.recent:
        return [
          SectionHeader(
            title: 'Recent transactions',
            large: true,
            actionLabel: 'See all',
            actionIcon: Icons.chevron_right_rounded,
            onAction: () => AppPageRoute.pushOnce(
              context,
              name: ActivityScreen.routeName,
              builder: (_) => const ActivityScreen(),
            ),
          ),
          ..._recentSection(context, provider, trackedTransactions),
        ];
      default:
        return const [];
    }
  }

  List<Widget> _recentSection(
    BuildContext context,
    TransactionProvider provider,
    List<TransactionModel> trackedTransactions,
  ) {
    final historyEnabled =
        context.watch<ThemeProvider?>()?.includeHistory ?? false;
    // A genuinely empty ledger and a ledger with hidden older rows must not say
    // the same thing. The former is "nothing found"; the latter is "nothing
    // this cycle" plus a way to reveal history.
    final ledgerEmpty = provider.trackedTransactions.isEmpty;

    return [
      // A ledger that failed closed must never look like a successfully loaded
      // empty ledger — this branch is what makes the two states
      // distinguishable.
      if (provider.hasLedgerInitError)
        AppEmptyState(
          icon: Icons.gpp_maybe_rounded,
          title: "Couldn't load your ledger",
          message: 'Your transactions are still saved and encrypted on '
              'this device, but the ledger could not be read '
              '(${provider.ledgerInitErrorCode}). '
              'Nothing was deleted.',
          actionLabel: 'Try again',
          onAction: () => provider.retryLedgerInit(),
        )
      else if (trackedTransactions.isEmpty && provider.isSyncing)
        const SkeletonList(count: 4)
      else if (!provider.hasSmsScanStartDate)
        AppEmptyState(
          icon: Icons.sms_rounded,
          title: 'No transactions yet',
          message:
              'Pick an SMS start date and SpendSense will build your transactions automatically.',
          actionLabel: 'Choose start date',
          onAction: () => SmsImportPrompt.show(context),
        )
      else if (trackedTransactions.isEmpty)
        AppEmptyState(
          icon: Icons.receipt_long_rounded,
          title: historyEnabled || ledgerEmpty
              ? 'Nothing found'
              : 'Nothing this cycle',
          message: historyEnabled || ledgerEmpty
              ? 'No transactions were detected after your selected SMS start '
                  'date.'
              : 'No transactions in your current salary cycle. Earlier '
                  'transactions are hidden by the Home history setting.',
          actionLabel:
              historyEnabled || ledgerEmpty ? 'Sync now' : 'Show history',
          onAction: historyEnabled || ledgerEmpty
              ? () => provider.syncFromSms(userInitiated: true)
              : () {
                  context.read<ThemeProvider?>()?.setIncludeHistory(true);
                },
        )
      else
        PageEntrance(
          offset: 0.03,
          child: _RecentFeed(
            transactions: trackedTransactions.take(20).toList(),
          ),
        ),
      if (trackedTransactions.isNotEmpty && provider.isSyncing)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Center(
            child: CircularProgressIndicator(
              color: AppColors.brandInk(context),
            ),
          ),
        ),
    ];
  }
}

/// Recent transactions as one flat feed rather than a stack of separate tiles.
///
/// The transactions are the content of this surface, not five more cards: hair-
/// line dividers carry the rhythm and the amounts line up in one column. This
/// is the Suno track-list move; it also removes four borders and four shadows
/// per screen from the scroll path.
class _RecentFeed extends StatelessWidget {
  final List<TransactionModel> transactions;

  const _RecentFeed({required this.transactions});

  @override
  Widget build(BuildContext context) {
    if (transactions.isEmpty) return const SizedBox.shrink();
    if (AppColors.isPastelPalette) {
      return Column(
        children: [
          for (var i = 0; i < transactions.length; i++)
            TransactionTile(transaction: transactions[i]),
        ],
      );
    }
    final border = AppColors.border(context);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: AppColors.panelDecoration(
        context,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        shadow: false,
      ),
      child: Column(
        children: [
          for (var i = 0; i < transactions.length; i++) ...[
            TransactionTile(transaction: transactions[i], flat: true),
            if (i < transactions.length - 1)
              Divider(
                height: 1,
                thickness: 1,
                indent: 68,
                endIndent: AppSpacing.md,
                color: border.withValues(alpha: 0.72),
              ),
          ],
        ],
      ),
    );
  }
}

// ── Header ───────────────────────────────────────────────────────────────────

/// Editorial greeting, a quiet sync status, and the one instrument.
///
/// Suno's home opens with a huge line of type and almost nothing else above the
/// fold; GO Club's opens with the number you came for. This block is both: the
/// name is the headline, the ring underneath is the answer.
class _HeaderSection extends StatelessWidget {
  final AuthProvider auth;
  final TransactionProvider provider;
  final bool balanceVisible;
  final VoidCallback onToggleBalance;
  final VoidCallback? onEditDashboard;

  const _HeaderSection({
    required this.auth,
    required this.provider,
    required this.balanceVisible,
    required this.onToggleBalance,
    this.onEditDashboard,
  });

  @override
  Widget build(BuildContext context) {
    final name = auth.greetingName;
    final today = DateFormat('EEE, d MMMM yyyy').format(DateTime.now());
    final displayGreeting = name.isEmpty ? 'Welcome back' : 'Hi, $name!';

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.homePage,
          AppSpacing.md,
          AppSpacing.homePage,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ProfileAvatar(
                  imageBytes: auth.profileImageBytes,
                  name: auth.name,
                  radius: 21,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayGreeting,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.title(context).copyWith(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        today,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption(context).copyWith(
                          fontSize: 12,
                          color: AppColors.textSecondary(context),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                const ThemeToggle(),
                if (onEditDashboard != null) ...[
                  const SizedBox(width: 4),
                  Tooltip(
                    message: 'Edit dashboard',
                    child: Semantics(
                      button: true,
                      label: 'Edit dashboard',
                      onTap: onEditDashboard,
                      excludeSemantics: true,
                      child: Pressable(
                        onTap: onEditDashboard,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        child: Container(
                          width: AppSpacing.wellSize,
                          height: AppSpacing.wellSize,
                          margin: const EdgeInsets.all(AppSpacing.xs),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceColor(context),
                            shape: BoxShape.circle,
                            border:
                                Border.all(color: AppColors.border(context)),
                          ),
                          child: AppSvgIcon(
                            AppIcons.tuning,
                            size: AppSpacing.wellGlyph,
                            color: AppColors.textSecondary(context),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: AppSpacing.sm,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const _SyncButton(),
                Text(
                  'SMART MONEY PILOT',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.overline(context).copyWith(
                    color: AppColors.textSecondary(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            const _SyncStatusStrip(),
            _CycleSection(
              provider: provider,
              visible: balanceVisible,
              onToggleVisibility: onToggleBalance,
            ),
          ],
        ),
      ),
    );
  }
}

/// Wires the provider values into the presentational [CycleHero].
class _CycleSection extends StatelessWidget {
  final TransactionProvider provider;
  final bool visible;
  final VoidCallback onToggleVisibility;

  const _CycleSection({
    required this.provider,
    required this.visible,
    required this.onToggleVisibility,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer<PeriodProvider>(
      builder: (context, period, _) {
        final current = period.currentPeriod;
        final previous = period.previousPeriod;
        StartupTrace.mark('summaryBegin');
        final cycleIncome = provider.trackedTransactions
            .where((t) =>
                t.type == TransactionType.income &&
                PeriodMath.containsLocalDate(current, t.date))
            .fold<int>(0, (sum, t) => sum + t.amountMinor);
        final hero = CycleHero(
          spentMinor: provider.totalExpensesForPeriod(current),
          incomeMinor: cycleIncome,
          budgetMinor: provider.monthlyBudgetMinor,
          transactionCount: provider.trackedTransactions.length,
          topCategory: provider.topTrackedCategory,
          periodLabel: period.periodLabel,
          periodEnd: current.end,
          previousSpentMinor: previous == null
              ? null
              : provider.totalExpensesForPeriod(previous),
          visible: visible,
          onToggleVisibility: onToggleVisibility,
          ledgerError: provider.hasLedgerInitError,
          onSetBudget: () => Navigator.of(context)
              .push(AppPageRoute(builder: (_) => const BudgetsScreen())),
        );
        StartupTrace.mark('summaryEnd');
        if (!provider.hasLedgerInitError && !provider.isLoadingCache) {
          StartupTrace.dashboardFrame();
        }
        return hero;
      },
    );
  }
}

/// Actionable status for a sync that did not complete.
///
/// Renders nothing when the last attempt succeeded, so a healthy app stays
/// quiet. When it does appear it names the cause and offers the one action that
/// can fix it: open Android settings for a denied permission, retry for a scan
/// that threw. Collapsing both into "sync failed" would tell the user nothing.
class _SyncStatusStrip extends StatelessWidget {
  const _SyncStatusStrip();

  @override
  Widget build(BuildContext context) {
    return Consumer<TransactionProvider>(
      builder: (context, provider, _) {
        final failure = provider.syncFailure;
        if (failure == null) return const SizedBox.shrink();

        final denied = failure == SyncFailure.permissionDenied;
        final message = denied
            ? 'SMS permission is off, so new transactions cannot be imported.'
            : 'The last sync did not finish. Your saved transactions are '
                'unchanged.';

        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: AppColors.warning.withValues(alpha: 0.38),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppGlyphIcon(
                  denied
                      ? Icons.sms_failed_outlined
                      : Icons.sync_problem_rounded,
                  size: 18,
                  color: AppColors.textPrimary(context),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    message,
                    style: AppText.bodySmall(context)
                        .copyWith(color: AppColors.textPrimary(context)),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Pressable(
                  onTap: () {
                    // `userInitiated: true` is what allows a permanently denied
                    // permission to open Android settings, and it is correct
                    // here because the user just tapped Retry/Fix themselves.
                    // A failed scan simply runs again.
                    provider.syncFromSms(userInitiated: true);
                  },
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                    child: Text(
                      denied ? 'Fix' : 'Retry',
                      style: AppText.weight(
                              AppText.label(context), FontWeight.w700)
                          .copyWith(
                        color: AppColors.brandInk(context),
                      ),
                    ),
                  ),
                ),
                Pressable(
                  onTap: provider.dismissSyncFailure,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xs),
                    child: AppGlyphIcon(
                      Icons.close_rounded,
                      size: 16,
                      color: AppColors.textSecondary(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Sync affordance: shows a spinner while a scan runs, otherwise how long ago
/// the last successful sync was.
///
/// Tapping it syncs. It only opens the "check SMS from when?" sheet when no
/// scan start date has been chosen yet, because that sheet is first-run setup,
/// not a refresh. Previously the pill always opened the date sheet, so a button
/// that displayed a sync time never actually synced — the label and the action
/// disagreed.
class _SyncButton extends StatelessWidget {
  const _SyncButton();

  @override
  Widget build(BuildContext context) {
    return Consumer<TransactionProvider>(
      builder: (context, provider, _) {
        final last = provider.lastSynced;
        final label = provider.isSyncing
            ? 'Syncing…'
            : last == null
                ? 'Sync messages'
                : 'Synced ${Formatters.relativeTime(last)}';

        return Semantics(
          button: true,
          onTap: provider.isSyncing ? null : () => _onTap(context, provider),
          label: provider.isSyncing
              ? 'Syncing messages'
              : last == null
                  ? 'Sync messages'
                  : 'Synced ${Formatters.relativeTime(last)}. Sync again',
          excludeSemantics: true,
          child: Pressable(
            onTap: () => _onTap(context, provider),
            borderRadius: BorderRadius.circular(AppRadius.pill),
            sound: SoundEventType.buttonTap,
            child: ConstrainedBox(
              // The visual is a quiet line of caption text; the target is still
              // a full touch target.
              constraints:
                  const BoxConstraints(minHeight: AppSpacing.touchTarget),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (provider.isSyncing)
                    SizedBox(
                      width: 13,
                      height: 13,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: AppColors.brandInk(context),
                      ),
                    )
                  else
                    AppSvgIcon(
                      AppIcons.refresh,
                      size: AppSpacing.chipGlyph,
                      color: AppColors.textTertiary(context),
                    ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.weight(
                              AppText.caption(context), FontWeight.w600)
                          .copyWith(
                        fontSize: 12,
                        color: AppColors.brandInk(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// First run asks for the scan window; every run after that is a real sync.
  ///
  /// `userInitiated: true` is what allows a permanently denied SMS permission
  /// to open Android settings — the user just asked for this, so sending them
  /// to the fix is the actionable response rather than a silent no-op.
  ///
  /// This deliberately does NOT consult [TransactionProvider.autoSyncCooldown]:
  /// the cooldown exists to stop background triggers from re-scanning, and a
  /// user tapping Sync is asking for a refresh right now. In-flight
  /// deduplication still applies, so a double tap cannot start two scans.
  static void _onTap(BuildContext context, TransactionProvider provider) {
    if (!provider.hasSmsScanStartDate) {
      SmsImportPrompt.show(context);
      return;
    }
    if (provider.isSyncing) return;
    provider.syncFromSms(userInitiated: true);
  }
}

// ── Quick actions ────────────────────────────────────────────────────────────

/// Four real actions: money out, money in, an SMS sync, and a jump to the full
/// activity list. Every destination already existed; none is a placeholder.
/// They live in one floating dock so the dashboard has a command surface, not
/// another grid of cards to read.
class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    // Subscribe so switching palettes live updates quick-action tints and the
    // Prepare-a-payment card immediately without any stale cached hue.
    context.watch<ThemeProvider?>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _dock(context),
        const SizedBox(height: AppSpacing.sm),
        AppColors.isPastelPalette
            ? Builder(builder: (context) {
                final dark = AppColors.isDark(context);
                final tints = AppColors.palette.softTints;
                final lightBg = AppColors.palette.id == 'pastel'
                    ? AppPastel.sky
                    : tints[4 % tints.length];
                final cardBg = dark ? AppColors.darkSurfaceAlt : lightBg;
                final ink = dark
                    ? AppColors.textPrimary(context)
                    : AppPastel.inkOn(lightBg);
                final subInk = dark
                    ? AppColors.textSecondary(context)
                    : ink.withValues(alpha: 0.78);
                return Material(
                  color: cardBg,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    side: dark
                        ? BorderSide(color: AppColors.borderDark)
                        : BorderSide.none,
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    onTap: () => AppPageRoute.pushOnce(
                      context,
                      name: VoicePaymentScreen.routeName,
                      builder: (_) => const VoicePaymentScreen(),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.md + 2,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: AppSpacing.wellSize,
                            height: AppSpacing.wellSize,
                            decoration: BoxDecoration(
                              color: dark
                                  ? AppColors.infoColorFor(true)
                                      .withValues(alpha: 0.16)
                                  : AppPastel.pillFill,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.well),
                            ),
                            child: AppSvgIcon(
                              AppIcons.creditCard,
                              size: AppSpacing.wellGlyph,
                              color: dark
                                  ? AppColors.infoColorFor(true)
                                  : AppPastel.pillInk,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Prepare a payment',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.bodyStrong(context).copyWith(
                                    color: ink,
                                  ),
                                ),
                                Text(
                                  'Verify recipient & UPI ID before paying',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.caption(context).copyWith(
                                    color: subInk,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          AppGlyphIcon(
                            Icons.chevron_right_rounded,
                            color: dark ? subInk : ink,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              })
            : GlassCard(
                radius: AppRadius.lg,
                sheen: true,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.md,
                ),
                onTap: () => AppPageRoute.pushOnce(
                  context,
                  name: VoicePaymentScreen.routeName,
                  builder: (_) => const VoicePaymentScreen(),
                ),
                child: Row(
                  children: [
                    IconWell(
                      svgAsset: AppIcons.creditCard,
                      color: AppColors.brandInk(context),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Prepare a payment',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.bodyStrong(context),
                          ),
                          Text(
                            'Verify recipient & UPI ID before paying',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.caption(context),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    AppGlyphIcon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textTertiary(context),
                    ),
                  ],
                ),
              ),
      ],
    );
  }

  Widget _dock(BuildContext context) {
    return HomeActionDock(
      actions: [
        QuickAction(
          label: 'Add expense',
          icon: Icons.south_west_rounded,
          svgAsset: AppIcons.arrowThickDown,
          rotationDegrees: 45,
          onTap: () => _open(context, TransactionType.expense),
        ),
        QuickAction(
          label: 'Add income',
          icon: Icons.north_east_rounded,
          svgAsset: AppIcons.arrowThickUp,
          rotationDegrees: 45,
          onTap: () => _open(context, TransactionType.income),
        ),
        QuickAction(
          label: 'Sync SMS',
          icon: Icons.sync_rounded,
          svgAsset: AppIcons.refresh,
          // First run only: the start date is a one-time question. Once it is
          // stored, this action is a plain sync and never re-prompts.
          onTap: () =>
              _SyncButton._onTap(context, context.read<TransactionProvider>()),
        ),
        QuickAction(
          label: 'Activity',
          icon: Icons.receipt_long_rounded,
          svgAsset: AppIcons.viewList,
          onTap: () => AppPageRoute.pushOnce(
            context,
            name: ActivityScreen.routeName,
            builder: (_) => const ActivityScreen(),
          ),
        ),
      ],
    );
  }

  /// Both entry points land on the same shared form, so validation, category
  /// rules and persistence stay in one place.
  void _open(BuildContext context, TransactionType type) {
    showAddTransactionSheet(context, initialType: type);
  }
}
// ── Budget card ──────────────────────────────────────────────────────────────

class _BudgetCard extends StatelessWidget {
  const _BudgetCard();

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      radius: AppRadius.lg,
      child: Consumer2<TransactionProvider, PeriodProvider>(
        builder: (context, txProvider, period, _) {
          final range = period.currentPeriod;
          final progress = BudgetProgress(
            spentMinor: txProvider.totalExpensesForPeriod(range),
            budgetMinor: txProvider.monthlyBudgetMinor,
          );
          final fmt = DateFormat('d MMM');
          return SizedBox(
            width: double.infinity,
            child: BudgetSummary(
              progress: progress,
              periodLabel:
                  '${fmt.format(range.start)} – ${fmt.format(range.end)}',
            ),
          );
        },
      ),
    );
  }
}
