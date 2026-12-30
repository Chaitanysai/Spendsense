// SS-COMP-004 — AppCompareBars
// Adapted for native Flutter/Dart from UI Stacks "compare-bars"
// (https://uistacks.dev/r/compare-bars), licensed under the MIT License:
// Copyright (c) 2026 UI Stacks / Meya Lab Studio.
// See docs/THIRD_PARTY_NOTICES.md for the full license text.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/app_colors.dart';
import '../utils/app_palette.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import '../utils/formatters.dart';
import 'app_rolling_number.dart';

/// One period series plotted by [AppCompareBars].
@immutable
class CompareBarsPeriod {
  final String id;
  final String label;
  final String? rangeLabel;

  /// Values in integer minor units (paise). A `null` slot represents a **future
  /// or unavailable day** — never zero spending — and is excluded from the
  /// elapsed count, daily-average denominator, and like-for-like comparison.
  final List<int?> valuesMinor;

  /// Long human-readable day/bucket labels matching [valuesMinor].
  final List<String>? bucketLabels;

  const CompareBarsPeriod({
    required this.id,
    required this.label,
    this.rangeLabel,
    required this.valuesMinor,
    this.bucketLabels,
  });
}

/// Interactive period-comparison bar chart modeled on `SpendSense-Pastel.html`
/// (forest-green chart card, `#8FC7B0` solid bars, `#FFC94D` selected bar,
/// white delta pill, dashed reference outlines, and pastel Biggest day / Daily
/// average stat tiles).
///
/// Financial correctness rules:
/// * Equivalent elapsed comparison: partial current periods compare only their
///   elapsed slots against the same number of slots in the comparison period.
/// * Future/unavailable slots (`null`) render as subtle stubs, never zero bars.
/// * Common honest zero-based scale across compared periods.
/// * Supports keyboard arrow navigation, reduced motion, and privacy masking.
class AppCompareBars extends StatefulWidget {
  final String title;
  final List<String> axisLabels;
  final List<String>? axisSubLabels;
  final List<CompareBarsPeriod> periods;
  final String? selectedPeriodId;
  final ValueChanged<String>? onPeriodChanged;
  final int? selectedIndex;
  final ValueChanged<int>? onBarSelected;
  final String Function(double amountMinor)? format;
  final bool showComparisonOutlines;
  final bool showStatTiles;
  final String biggestDayLabel;
  final String dailyAverageLabel;
  final bool hidden;
  final double barAreaHeight;
  final RollingDeltaDirection goodDirection;

  const AppCompareBars({
    super.key,
    required this.title,
    required this.axisLabels,
    this.axisSubLabels,
    required this.periods,
    this.selectedPeriodId,
    this.onPeriodChanged,
    this.selectedIndex,
    this.onBarSelected,
    this.format,
    this.showComparisonOutlines = true,
    this.showStatTiles = true,
    this.biggestDayLabel = 'Biggest day',
    this.dailyAverageLabel = 'Daily average',
    this.hidden = false,
    this.barAreaHeight = 128,
    this.goodDirection = RollingDeltaDirection.down,
  });

  @override
  State<AppCompareBars> createState() => _AppCompareBarsState();
}

class _AppCompareBarsState extends State<AppCompareBars> {
  String? _internalPeriodId;
  int? _internalSelectedIndex;

  String _fmt(double v) =>
      widget.format != null ? widget.format!(v) : Formatters.currency.format(v);

  CompareBarsPeriod get _activePeriod {
    final targetId = widget.selectedPeriodId ?? _internalPeriodId;
    if (targetId != null) {
      for (final p in widget.periods) {
        if (p.id == targetId) return p;
      }
    }
    return widget.periods.first;
  }

  CompareBarsPeriod? get _comparisonPeriod {
    final idx = widget.periods.indexOf(_activePeriod);
    if (idx >= 0 && idx + 1 < widget.periods.length) {
      return widget.periods[idx + 1];
    }
    return null;
  }

  int _resolvedSelectedIndex(CompareBarsPeriod p) {
    if (widget.selectedIndex != null) {
      return widget.selectedIndex!.clamp(0, p.valuesMinor.length - 1);
    }
    if (_internalSelectedIndex != null) {
      return _internalSelectedIndex!.clamp(0, p.valuesMinor.length - 1);
    }
    // Default to the latest non-null bucket (usually today).
    for (var i = p.valuesMinor.length - 1; i >= 0; i--) {
      if (p.valuesMinor[i] != null) return i;
    }
    return 0;
  }

  void _selectPeriod(String id) {
    if (widget.selectedPeriodId == null) {
      setState(() {
        _internalPeriodId = id;
        _internalSelectedIndex = null;
      });
    }
    widget.onPeriodChanged?.call(id);
  }

  void _selectBar(int i) {
    if (widget.selectedIndex == null) {
      setState(() => _internalSelectedIndex = i);
    }
    widget.onBarSelected?.call(i);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.periods.isEmpty || widget.axisLabels.isEmpty) {
      return const SizedBox.shrink();
    }

    final period = _activePeriod;
    final comparison =
        widget.showComparisonOutlines ? _comparisonPeriod : null;
    final n = math.min(widget.axisLabels.length, period.valuesMinor.length);
    final values = period.valuesMinor.take(n).toList(growable: false);
    final refValues = comparison == null
        ? List<int?>.filled(n, null)
        : [
            for (var i = 0; i < n; i++)
              i < comparison.valuesMinor.length
                  ? comparison.valuesMinor[i]
                  : null,
          ];

    final elapsedIndices = [
      for (var i = 0; i < n; i++)
        if (values[i] != null) i,
    ];
    final elapsedTotal = elapsedIndices.fold<int>(0, (s, i) => s + values[i]!);
    final isPartial = elapsedIndices.length < n;

    // Honest common zero-based maximum across active and compared periods.
    var maxMinor = 0;
    for (final v in values) {
      if (v != null && v > maxMinor) maxMinor = v;
    }
    for (final v in refValues) {
      if (v != null && v > maxMinor) maxMinor = v;
    }

    final selectedIdx = _resolvedSelectedIndex(period);
    final selectedVal = selectedIdx < values.length ? values[selectedIdx] : null;

    // Peak & daily average computed ONLY over elapsed (non-null) days.
    int? peakIdx;
    int peakMinor = -1;
    for (final i in elapsedIndices) {
      if (values[i]! > peakMinor) {
        peakMinor = values[i]!;
        peakIdx = i;
      }
    }
    final avgMinor = elapsedIndices.isEmpty
        ? 0.0
        : elapsedTotal / elapsedIndices.length;

    // Like-for-like comparison using matching elapsed slot indices only.
    int? comparedTotal;
    int? deltaMinor;
    if (comparison != null && elapsedIndices.isNotEmpty) {
      var refSum = 0;
      var hasRefData = false;
      for (final i in elapsedIndices) {
        final rv = refValues[i];
        if (rv != null) {
          refSum += rv;
          hasRefData = true;
        }
      }
      if (hasRefData) {
        comparedTotal = refSum;
        deltaMinor = elapsedTotal - refSum;
      }
    }

    final refElapsed = [
      for (var i = 0; i < n; i++)
        if (refValues[i] != null) refValues[i]!,
    ];
    final refPeak = refElapsed.isEmpty ? null : refElapsed.reduce(math.max);
    final refAvg = refElapsed.isEmpty
        ? null
        : refElapsed.fold<int>(0, (s, v) => s + v) / refElapsed.length;

    final dark = AppColors.isDark(context);
    final cardBg = AppColors.surfaceColor(context);
    final primaryInk = AppColors.textPrimary(context);
    final mutedInk = AppColors.textSecondary(context);
    final barFill = dark
        ? AppColors.resolveInk(AppColors.brandBright, cardBg)
        : (AppColors.palette.id == 'pastel'
            ? const Color(0xFF9AC5F4)
            : AppColors.palette.brand);
    final selectedBarFill = dark
        ? AppPalette.darkWarning
        : AppPastel.chartBarSelected;
    final outlineColor = dark
        ? Colors.white.withValues(alpha: 0.42)
        : AppColors.textSecondary(context).withValues(alpha: 0.55);
    final stubColor = dark
        ? AppColors.darkSurfaceElevated
        : AppColors.border(context);
    final tints = AppColors.palette.softTints;
    final statA = dark
        ? null
        : (AppColors.palette.id == 'pastel'
            ? AppPastel.yellow
            : tints[0 % tints.length]);
    final statB = dark
        ? null
        : (AppColors.palette.id == 'pastel'
            ? AppPastel.mint
            : tints[1 % tints.length]);
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;

    final dayName = period.bucketLabels != null &&
            selectedIdx < period.bucketLabels!.length
        ? period.bucketLabels![selectedIdx]
        : widget.axisLabels[selectedIdx];

    final deltaChipText = _deltaPillText(
      deltaMinor: deltaMinor,
      comparedTotal: comparedTotal,
      comparisonLabel: comparison?.label,
      elapsedCount: elapsedIndices.length,
      isPartial: isPartial,
      selectedVal: selectedVal,
      avgMinor: avgMinor,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: AppColors.border(context)),
            boxShadow: AppShadows.card(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header row + optional period segmented control
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: AppText.title(context).copyWith(
                          color: primaryInk,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (period.rangeLabel != null)
                        Text(
                          period.rangeLabel!,
                          style: AppText.caption(context)
                              .copyWith(color: mutedInk),
                        ),
                    ],
                  ),
                  if (widget.periods.length > 1)
                    _buildPeriodSwitcher(context, period, dark),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              // Selected bucket figure + total + white pill comparison
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppRollingNumber(
                        value: (selectedVal ?? elapsedTotal).toDouble(),
                        format: _fmt,
                        hidden: widget.hidden,
                        hiddenText: '₹ ••••',
                        color: primaryInk,
                        size: RollingNumberSize.md,
                        semanticLabel: selectedVal == null
                            ? '${period.label} total'
                            : dayName,
                        style: AppText.amount(
                          context,
                          size: 24,
                          weight: FontWeight.w800,
                          color: primaryInk,
                        ),
                      ),
                      Text(
                        selectedVal == null
                            ? (widget.hidden
                                ? '$dayName · Future day'
                                : '$dayName · Future · Total ${_fmt(elapsedTotal.toDouble())}')
                            : (widget.hidden
                                ? dayName
                                : '$dayName · Total ${_fmt(elapsedTotal.toDouble())}'
                                    '${isPartial ? ' (${elapsedIndices.length} of $n days)' : ''}'),
                        style: AppText.caption(context).copyWith(
                          color: mutedInk,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  if (deltaChipText != null && !widget.hidden)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: dark
                            ? AppColors.darkSurfaceElevated
                            : AppColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: dark
                            ? Border.all(color: AppColors.borderDark)
                            : null,
                      ),
                      child: Text(
                        deltaChipText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.weight(
                          AppText.label(context),
                          FontWeight.w700,
                        ).copyWith(
                          fontSize: 11.5,
                          color: AppColors.textPrimary(context),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              // Interactive 7-bar plot with optional dashed previous-period outlines
              SizedBox(
                height: widget.barAreaHeight + 46,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < n; i++)
                      Expanded(
                        child: _BarSlot(
                          valueMinor: values[i],
                          refValueMinor: refValues[i],
                          maxMinor: maxMinor,
                          barAreaHeight: widget.barAreaHeight,
                          axisLabel: widget.axisLabels[i],
                          axisSubLabel: widget.axisSubLabels != null &&
                                  i < widget.axisSubLabels!.length
                              ? widget.axisSubLabels![i]
                              : null,
                          bucketLabel: period.bucketLabels != null &&
                                  i < period.bucketLabels!.length
                              ? period.bucketLabels![i]
                              : widget.axisLabels[i],
                          selected: i == selectedIdx,
                          barFill: barFill,
                          selectedFill: selectedBarFill,
                          outlineColor: outlineColor,
                          stubColor: stubColor,
                          labelColor: primaryInk,
                          mutedColor: mutedInk,
                          hidden: widget.hidden,
                          format: _fmt,
                          reduced: reduced,
                          onSelect: () => _selectBar(i),
                          onMove: (delta) {
                            final next = (i + delta).clamp(0, n - 1);
                            _selectBar(next);
                          },
                        ),
                      ),
                  ],
                ),
              ),
              if (comparison != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: 4,
                  children: [
                    _legendSwatch(
                      label: period.label,
                      color: barFill,
                      dashed: false,
                      ink: mutedInk,
                    ),
                    _legendSwatch(
                      label: isPartial
                          ? '${comparison.label} (dashed · first ${elapsedIndices.length}d compared)'
                          : '${comparison.label} (dashed)',
                      color: outlineColor,
                      dashed: true,
                      ink: mutedInk,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (widget.showStatTiles) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  label: widget.biggestDayLabel,
                  valueMinor: peakMinor < 0 ? null : peakMinor.toDouble(),
                  subtitle: peakIdx == null
                      ? 'No spending yet'
                      : (period.bucketLabels != null &&
                              peakIdx < period.bucketLabels!.length
                          ? period.bucketLabels![peakIdx]
                          : widget.axisLabels[peakIdx]),
                  comparisonLabel: comparison?.label,
                  comparisonMinor: refPeak?.toDouble(),
                  background: statA,
                  accent: dark ? AppColors.warningColor(context) : null,
                  hidden: widget.hidden,
                  format: _fmt,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatTile(
                  label: widget.dailyAverageLabel,
                  valueMinor: elapsedIndices.isEmpty ? null : avgMinor,
                  subtitle: elapsedIndices.isEmpty
                      ? 'No days elapsed'
                      : (isPartial
                          ? 'over ${elapsedIndices.length} elapsed days'
                          : 'over ${elapsedIndices.length} days'),
                  comparisonLabel: comparison?.label,
                  comparisonMinor: refAvg,
                  background: statB,
                  accent: dark ? AppColors.incomeColor(context) : null,
                  hidden: widget.hidden,
                  format: _fmt,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildPeriodSwitcher(
    BuildContext context,
    CompareBarsPeriod active,
    bool dark,
  ) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkSurfaceElevated : AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final p in widget.periods)
            _PeriodPill(
              label: p.label,
              selected: p.id == active.id,
              dark: dark,
              onTap: () => _selectPeriod(p.id),
            ),
        ],
      ),
    );
  }

  Widget _legendSwatch({
    required String label,
    required Color color,
    required bool dashed,
    required Color ink,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 12,
          height: 12,
          child: CustomPaint(
            painter: _SwatchPainter(color: color, dashed: dashed),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: ink, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }

  String? _deltaPillText({
    required int? deltaMinor,
    required int? comparedTotal,
    required String? comparisonLabel,
    required int elapsedCount,
    required bool isPartial,
    required int? selectedVal,
    required double avgMinor,
  }) {
    if (deltaMinor != null && comparedTotal != null && comparisonLabel != null) {
      if (deltaMinor == 0) return 'Same as $comparisonLabel';
      final sign = deltaMinor > 0 ? '+' : '−';
      final scope = isPartial ? 'same ${elapsedCount}d' : comparisonLabel.toLowerCase();
      return '$sign${_fmt(deltaMinor.abs().toDouble())} vs $scope';
    }
    if (selectedVal != null && avgMinor > 0 && elapsedCount > 1) {
      final diffPct = ((selectedVal - avgMinor) * 100 / avgMinor).round();
      if (diffPct.abs() <= 2) return 'Near daily average';
      return '${diffPct.abs()}% ${diffPct < 0 ? 'below' : 'above'} average';
    }
    return null;
  }
}

class _PeriodPill extends StatelessWidget {
  final String label;
  final bool selected;
  final bool dark;
  final VoidCallback onTap;

  const _PeriodPill({
    required this.label,
    required this.selected,
    required this.dark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = selected
        ? (dark ? AppColors.navSelectedFillFor(true) : AppColors.surfaceColor(context))
        : Colors.transparent;
    final fg = selected
        ? (dark ? AppColors.navSelectedInkFor(true) : AppColors.textPrimary(context))
        : AppColors.textSecondary(context);

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 34),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

class _BarSlot extends StatelessWidget {
  final int? valueMinor;
  final int? refValueMinor;
  final int maxMinor;
  final double barAreaHeight;
  final String axisLabel;
  final String? axisSubLabel;
  final String bucketLabel;
  final bool selected;
  final Color barFill;
  final Color selectedFill;
  final Color outlineColor;
  final Color stubColor;
  final Color labelColor;
  final Color mutedColor;
  final bool hidden;
  final String Function(double) format;
  final bool reduced;
  final VoidCallback onSelect;
  final ValueChanged<int> onMove;

  const _BarSlot({
    required this.valueMinor,
    required this.refValueMinor,
    required this.maxMinor,
    required this.barAreaHeight,
    required this.axisLabel,
    this.axisSubLabel,
    required this.bucketLabel,
    required this.selected,
    required this.barFill,
    required this.selectedFill,
    required this.outlineColor,
    required this.stubColor,
    required this.labelColor,
    required this.mutedColor,
    required this.hidden,
    required this.format,
    required this.reduced,
    required this.onSelect,
    required this.onMove,
  });

  double _barHeight(int? val) {
    if (val == null) return 6;
    if (maxMinor <= 0 || val <= 0) return 6;
    return ((val / maxMinor) * barAreaHeight).clamp(6.0, barAreaHeight);
  }

  @override
  Widget build(BuildContext context) {
    final isFuture = valueMinor == null;
    final h = _barHeight(valueMinor);
    final refH = refValueMinor == null ? null : _barHeight(refValueMinor);
    final semantics = hidden
        ? bucketLabel
        : isFuture
            ? '$bucketLabel, future day, no data yet'
            : '$bucketLabel, ${format(valueMinor!.toDouble())}';

    return Semantics(
      button: true,
      selected: selected,
      label: semantics,
      excludeSemantics: true,
      child: Focus(
        onKeyEvent: (node, event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
            onMove(1);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
            onMove(-1);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.enter ||
              event.logicalKey == LogicalKeyboardKey.space) {
            onSelect();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: InkWell(
          onTap: onSelect,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                SizedBox(
                  height: barAreaHeight,
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      if (refH != null)
                        AnimatedContainer(
                          duration: reduced
                              ? Duration.zero
                              : const Duration(milliseconds: 280),
                          curve: AppMotion.emphasized,
                          width: double.infinity,
                          height: refH,
                          child: CustomPaint(
                            painter: _DashedOutlinePainter(
                              color: outlineColor,
                              radius: AppRadius.bar,
                            ),
                          ),
                        ),
                      AnimatedContainer(
                        duration: reduced
                            ? Duration.zero
                            : const Duration(milliseconds: 280),
                        curve: AppMotion.emphasized,
                        width: double.infinity,
                        height: h,
                        decoration: BoxDecoration(
                          color: isFuture
                              ? stubColor
                              : (selected ? selectedFill : barFill),
                          borderRadius: BorderRadius.circular(AppRadius.bar),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  axisLabel,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected ? labelColor : mutedColor,
                  ),
                ),
                if (axisSubLabel != null)
                  Text(
                    axisSubLabel!,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: mutedColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final double? valueMinor;
  final String subtitle;
  final String? comparisonLabel;
  final double? comparisonMinor;
  final Color? background;
  final Color? accent;
  final bool hidden;
  final String Function(double) format;

  const _StatTile({
    required this.label,
    required this.valueMinor,
    required this.subtitle,
    this.comparisonLabel,
    this.comparisonMinor,
    this.background,
    this.accent,
    required this.hidden,
    required this.format,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final bg = background ??
        (dark ? AppColors.darkSurfaceAlt : AppColors.surfaceColor(context));
    final ink = background != null
        ? AppPastel.inkOn(background!)
        : AppColors.textPrimary(context);
    final muted = background != null
        ? AppPastel.inkOn(background!).withValues(alpha: 0.78)
        : AppColors.textSecondary(context);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md + 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: background != null
            ? null
            : Border.all(color: AppColors.border(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (accent != null) ...[
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: muted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (valueMinor == null)
            Text(
              hidden ? '••••' : '—',
              style: AppText.amount(context, size: 19, color: ink),
            )
          else
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: AppRollingNumber(
                value: valueMinor!,
                format: format,
                hidden: hidden,
                hiddenText: '••••',
                announce: false,
                size: RollingNumberSize.md,
                style: AppText.amount(
                  context,
                  size: 19,
                  weight: FontWeight.w800,
                  color: ink,
                ),
              ),
            ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: muted),
          ),
          if (comparisonLabel != null && comparisonMinor != null && !hidden) ...[
            const SizedBox(height: 6),
            Text(
              '$comparisonLabel: ${format(comparisonMinor!)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DashedOutlinePainter extends CustomPainter {
  final Color color;
  final double radius;

  const _DashedOutlinePainter({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      var dist = 0.0;
      const dash = 4.0;
      const gap = 3.0;
      while (dist < metric.length) {
        final end = math.min(dist + dash, metric.length);
        canvas.drawPath(metric.extractPath(dist, end), paint);
        dist += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedOutlinePainter old) =>
      old.color != color || old.radius != radius;
}

class _SwatchPainter extends CustomPainter {
  final Color color;
  final bool dashed;

  const _SwatchPainter({required this.color, required this.dashed});

  @override
  void paint(Canvas canvas, Size size) {
    if (!dashed) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(3)),
        Paint()..color = color,
      );
      return;
    }
    _DashedOutlinePainter(color: color, radius: 3).paint(canvas, size);
  }

  @override
  bool shouldRepaint(covariant _SwatchPainter old) =>
      old.color != color || old.dashed != dashed;
}
