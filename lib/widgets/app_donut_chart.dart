// SS-COMP-003 — AppDonutChart
// Adapted for native Flutter/Dart from UI Stacks "donut-chart"
// (https://uistacks.dev/r/donut-chart), licensed under the MIT License:
// Copyright (c) 2026 UI Stacks / Meya Lab Studio.
// See docs/THIRD_PARTY_NOTICES.md for the full license text.

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import '../utils/category_style.dart';
import '../utils/formatters.dart';
import 'app_rolling_number.dart';

/// One authoritative category bucket fed into [AppDonutChart].
@immutable
class DonutCategorySlice {
  final String label;

  /// Integer minor units (paise). Signed values are preserved so negative or
  /// refund-adjusted datasets trigger an honest alternative view rather than a
  /// misleading proportional ring.
  final int amountMinor;

  /// Optional explicit chart arc color (defaults to semantic Pastel/palette
  /// category color).
  final Color? color;

  /// Underlying categories when this slice aggregates smaller entries into
  /// "Other". Preserves drill-down transparency and exact totals.
  final List<DonutCategorySlice>? members;

  const DonutCategorySlice({
    required this.label,
    required this.amountMinor,
    this.color,
    this.members,
  });
}

/// Interactive financial donut chart powered by SpendSense's existing
/// `fl_chart` dependency, paired with [AppRollingNumber] in the center and a
/// synchronized interactive legend.
///
/// Financial integrity guards:
/// * Empty or zero-total datasets render a clear empty state.
/// * Signed/negative datasets switch to a clearly labeled net-adjustment list
///   because a proportional donut cannot truthfully represent negative values.
/// * Small slices are never artificially inflated to misleading proportions.
/// * Grouping past [maxVisibleSlices] keeps the total exact and reveals the
///   grouped categories when tapped.
/// * Respects [hidden] privacy masking in center, legend and semantics.
class AppDonutChart extends StatefulWidget {
  final List<DonutCategorySlice> slices;
  final String totalLabel;
  final String Function(double amountMinor)? format;
  final double size;
  final double thickness;
  final int maxVisibleSlices;
  final String? selectedLabel;
  final ValueChanged<String?>? onSelect;
  final ValueChanged<String>? onDrillDown;
  final bool hidden;
  final bool showLegend;

  const AppDonutChart({
    super.key,
    required this.slices,
    this.totalLabel = 'Total',
    this.format,
    this.size = 180,
    this.thickness = 24,
    this.maxVisibleSlices = 6,
    this.selectedLabel,
    this.onSelect,
    this.onDrillDown,
    this.hidden = false,
    this.showLegend = true,
  });

  @override
  State<AppDonutChart> createState() => _AppDonutChartState();
}

class _AppDonutChartState extends State<AppDonutChart> {
  String? _internalSelected;
  bool _showAllOther = false;

  String? get _selected => widget.selectedLabel ?? _internalSelected;

  String _fmt(double v) =>
      widget.format != null ? widget.format!(v) : Formatters.currency.format(v);

  void _toggle(String label) {
    final next = _selected == label ? null : label;
    if (widget.selectedLabel == null) {
      setState(() => _internalSelected = next);
    }
    widget.onSelect?.call(next);
  }

  List<DonutCategorySlice> _effectiveSlices() {
    final positive = widget.slices.where((s) => s.amountMinor > 0).toList()
      ..sort((a, b) => b.amountMinor.compareTo(a.amountMinor));

    if (_showAllOther || positive.length <= widget.maxVisibleSlices) {
      return positive;
    }

    final keepCount = (widget.maxVisibleSlices - 1).clamp(1, positive.length);
    final head = positive.take(keepCount).toList();
    final tail = positive.skip(keepCount).toList();
    final tailSum = tail.fold<int>(0, (sum, s) => sum + s.amountMinor);
    head.add(
      DonutCategorySlice(
        label: 'Other',
        amountMinor: tailSum,
        color: AppColors.isPastelPalette
            ? AppPastel.categoryChartColor('Other')
            : AppColors.textTertiary(context),
        members: tail,
      ),
    );
    return head;
  }

  @override
  Widget build(BuildContext context) {
    final nonZero = widget.slices.where((s) => s.amountMinor != 0).toList();
    if (nonZero.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Text(
          'No spending to chart yet',
          style: AppText.body(context),
          textAlign: TextAlign.center,
        ),
      );
    }

    // Never represent signed/negative values as proportional pie slices.
    final hasNegative = nonZero.any((s) => s.amountMinor < 0);
    if (hasNegative) {
      return _buildSignedFallback(context, nonZero);
    }

    final slices = _effectiveSlices();
    final total = slices.fold<int>(0, (s, e) => s + e.amountMinor);
    if (total <= 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Text(
          'No spending to chart yet',
          style: AppText.body(context),
          textAlign: TextAlign.center,
        ),
      );
    }

    final activeSlice = _selected == null
        ? null
        : slices.where((s) => s.label == _selected).firstOrNull;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    final summary = widget.hidden
        ? 'Spending breakdown hidden'
        : '${widget.totalLabel} ${_fmt(total.toDouble())}. '
            '${slices.map((s) => '${s.label} ${_fmt(s.amountMinor.toDouble())} '
                '(${_pctLabel(s.amountMinor, total)})').join(', ')}';

    final ringWidget = Semantics(
      label: summary,
      excludeSemantics: true,
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            PieChart(
              PieChartData(
                startDegreeOffset: -90,
                sectionsSpace: slices.length > 1 ? 2.5 : 0,
                centerSpaceRadius: (widget.size / 2) - widget.thickness - 6,
                pieTouchData: PieTouchData(
                  touchCallback: (event, response) {
                    if (event is! FlTapUpEvent) return;
                    final idx = response?.touchedSection?.touchedSectionIndex;
                    if (idx == null || idx < 0 || idx >= slices.length) return;
                    _toggle(slices[idx].label);
                  },
                ),
                sections: [
                  for (var i = 0; i < slices.length; i++)
                    _section(slices[i], total, activeSlice, context),
                ],
              ),
              swapAnimationDuration:
                  reduced ? Duration.zero : AppMotion.donutChange,
              swapAnimationCurve: AppMotion.emphasized,
            ),
            SizedBox(
              width: (widget.size - widget.thickness * 2 - 20)
                  .clamp(64.0, widget.size),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: AppRollingNumber(
                      value: (activeSlice?.amountMinor ?? total).toDouble(),
                      format: _fmt,
                      hidden: widget.hidden,
                      hiddenText: '••••',
                      announce: false,
                      size: RollingNumberSize.md,
                      style: AppText.amount(
                        context,
                        size: 18,
                        weight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    activeSlice?.label ?? widget.totalLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: AppText.caption(context).copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary(context),
                    ),
                  ),
                  if (activeSlice != null && !widget.hidden)
                    Text(
                      _pctLabel(activeSlice.amountMinor, total),
                      maxLines: 1,
                      style: AppText.caption(context).copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.brandInk(context),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (!widget.showLegend) {
      return Center(child: ringWidget);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 420;
        final legend = _buildLegend(context, slices, total, activeSlice);
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ringWidget,
              const SizedBox(width: AppSpacing.lg),
              Expanded(child: legend),
            ],
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(child: ringWidget),
            const SizedBox(height: AppSpacing.lg),
            legend,
          ],
        );
      },
    );
  }

  PieChartSectionData _section(
    DonutCategorySlice slice,
    int total,
    DonutCategorySlice? active,
    BuildContext context,
  ) {
    final baseColor = slice.color ?? CategoryStyle.color(slice.label);
    final isSelected = active?.label == slice.label;
    final muted = active != null && !isSelected;
    final displayColor = muted ? baseColor.withValues(alpha: 0.30) : baseColor;
    return PieChartSectionData(
      // True proportional value — never artificially inflated.
      value: slice.amountMinor.toDouble(),
      color: displayColor,
      radius: isSelected ? widget.thickness + 5 : widget.thickness,
      showTitle: false,
    );
  }

  Widget _buildLegend(
    BuildContext context,
    List<DonutCategorySlice> slices,
    int total,
    DonutCategorySlice? active,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in slices) ...[
          _LegendRow(
            slice: s,
            shareLabel: widget.hidden ? '••' : _pctLabel(s.amountMinor, total),
            amountLabel:
                widget.hidden ? '••••' : _fmt(s.amountMinor.toDouble()),
            color: s.color ?? CategoryStyle.color(s.label),
            selected: active?.label == s.label,
            dimmed: active != null && active.label != s.label,
            onTap: () {
              if (s.members != null && s.members!.isNotEmpty) {
                setState(() => _showAllOther = true);
              } else {
                _toggle(s.label);
              }
            },
            onDrillDown: widget.onDrillDown != null && s.members == null
                ? () => widget.onDrillDown!(s.label)
                : null,
          ),
        ],
        if (_showAllOther &&
            widget.slices.where((s) => s.amountMinor > 0).length >
                widget.maxVisibleSlices)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => setState(() => _showAllOther = false),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 48),
                foregroundColor: AppColors.brandInk(context),
              ),
              child: const Text('Group small categories'),
            ),
          ),
      ],
    );
  }

  Widget _buildSignedFallback(
    BuildContext context,
    List<DonutCategorySlice> items,
  ) {
    final sorted = [...items]
      ..sort((a, b) => b.amountMinor.abs().compareTo(a.amountMinor.abs()));
    final net = sorted.fold<int>(0, (sum, s) => sum + s.amountMinor);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: AppColors.isDark(context)
                ? AppColors.warningColor(context).withValues(alpha: 0.16)
                : AppPastel.yellow,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: AppColors.isDark(context)
                ? Border.all(
                    color:
                        AppColors.warningColor(context).withValues(alpha: 0.35),
                  )
                : null,
          ),
          child: Text(
            'Includes refunds or negative adjustments — shown as net values '
            'instead of a proportional donut.',
            style: AppText.caption(context).copyWith(
              color: AppColors.isDark(context)
                  ? AppColors.warningColor(context)
                  : AppPastel.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        for (final s in sorted)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: s.amountMinor < 0
                        ? AppColors.expenseColor(context)
                        : (s.color ?? CategoryStyle.color(s.label)),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    s.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.bodyStrong(context),
                  ),
                ),
                Text(
                  widget.hidden ? '••••' : _fmt(s.amountMinor.toDouble()),
                  style: AppText.amount(
                    context,
                    size: 13.5,
                    color: s.amountMinor < 0
                        ? AppColors.incomeColor(context)
                        : AppColors.textPrimary(context),
                  ),
                ),
              ],
            ),
          ),
        Divider(height: 16, color: AppColors.border(context)),
        Row(
          children: [
            Expanded(
              child: Text('Net total', style: AppText.label(context)),
            ),
            Text(
              widget.hidden ? '••••' : _fmt(net.toDouble()),
              style: AppText.amount(context, size: 15),
            ),
          ],
        ),
      ],
    );
  }

  static String _pctLabel(int value, int total) {
    if (total <= 0) return '0%';
    final pct = value * 100.0 / total;
    if (pct > 0 && pct < 1) return '<1%';
    return '${pct.round()}%';
  }
}

class _LegendRow extends StatelessWidget {
  final DonutCategorySlice slice;
  final String shareLabel;
  final String amountLabel;
  final Color color;
  final bool selected;
  final bool dimmed;
  final VoidCallback onTap;
  final VoidCallback? onDrillDown;

  const _LegendRow({
    required this.slice,
    required this.shareLabel,
    required this.amountLabel,
    required this.color,
    required this.selected,
    required this.dimmed,
    required this.onTap,
    this.onDrillDown,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${slice.label}, $amountLabel, $shareLabel',
      excludeSemantics: true,
      child: Opacity(
        opacity: dimmed ? 0.55 : 1.0,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            onLongPress: onDrillDown,
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.wash(context, color)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 11,
                      height: 11,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: color,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        slice.members != null
                            ? '${slice.label} (${slice.members!.length})'
                            : slice.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.label(context).copyWith(
                          color: AppColors.textPrimary(context),
                          fontWeight:
                              selected ? FontWeight.w800 : FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      amountLabel,
                      maxLines: 1,
                      style: AppText.amount(
                        context,
                        size: 13,
                        weight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    SizedBox(
                      width: 36,
                      child: Text(
                        shareLabel,
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        style: AppText.caption(context).copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary(context),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
