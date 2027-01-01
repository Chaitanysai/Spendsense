// SS-COMP-001 — AppRollingNumber
// Adapted for native Flutter/Dart from UI Stacks "rolling-number"
// (https://uistacks.dev/r/rolling-number), licensed under the MIT License:
// Copyright (c) 2026 UI Stacks / Meya Lab Studio.
// See docs/THIRD_PARTY_NOTICES.md for the full license text.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import '../utils/formatters.dart';

/// Visual scale preset for [AppRollingNumber].
enum RollingNumberSize { md, lg }

/// Semantic meaning of a numeric change for the optional delta chip.
///
/// * [up] — increases are favorable (e.g., income, savings, remaining budget).
/// * [down] — decreases are favorable (e.g., expenses, debt, over-budget).
/// * [neutral] — neither direction is universally positive or negative.
enum RollingDeltaDirection { up, down, neutral }

/// Reusable presentation-only financial number that smoothly interpolates from
/// its currently displayed value to the latest authoritative value.
///
/// Key guarantees:
/// * Interpolated intermediate values are **never** exposed outside painting;
///   business logic, storage, totals and announcements always use [value].
/// * Interrupted updates continue from the live interpolated value instead of
///   jumping back to an earlier start value.
/// * Tabular numerals prevent horizontal jitter during counting.
/// * Unrelated widget rebuilds do not restart the animation.
/// * Privacy [hidden] masks the figure, hides monetary delta chips, and
///   suppresses sensitive semantic labels/announcements.
/// * Announces the settled formatted value once via a polite semantics update
///   (debounced across rapid updates), never per animation frame.
class AppRollingNumber extends StatefulWidget {
  /// Authoritative numeric value (e.g. integer paise when using
  /// [Formatters.currency.format], or rupee double with a custom [format]).
  final double value;

  /// Formats any presentation value (including interpolated frames).
  /// Defaults to Indian currency formatting via [Formatters.currency.format].
  final String Function(double value)? format;

  /// Optional preset size ([md] or [lg]). Overridden by explicit [style].
  final RollingNumberSize size;

  /// Optional explicit text style. Tabular figures are always applied.
  final TextStyle? style;

  /// Optional explicit text color (useful on forest-green or pastel hero cards).
  final Color? color;

  /// Explicit comparison delta (e.g., period-over-period change). Kept distinct
  /// from an automatic last-update delta. Ignored when [showDelta] is false.
  final double? delta;

  /// Optional formatter for the unsigned delta amount. Defaults to [format].
  final String Function(double absDelta)? formatDelta;

  /// Whether to show a change chip when [delta] is provided or when
  /// [autoDelta] derives a change between consecutive [value] updates.
  final bool showDelta;

  /// When true and [delta] is null, derives the delta chip from the previous
  /// authoritative [value] after an update (never on initial render).
  final bool autoDelta;

  /// Optional suffix appended to the delta chip (e.g. "vs last cycle").
  final String? deltaLabel;

  /// Whether higher values are favorable ([up]), lower values are favorable
  /// ([down]), or ambiguous ([neutral]).
  final RollingDeltaDirection goodDirection;

  /// Forces the chip onto a high-contrast white pill (matching pastel cards).
  final bool pillOnColor;

  /// Masks the figure, hides monetary delta chips, and suppresses sensitive
  /// semantic output.
  final bool hidden;

  /// Placeholder string shown when [hidden] is true.
  final String hiddenText;

  /// Enables one polite announcement after each settled value change.
  final bool announce;

  /// Optional spoken prefix for accessibility (e.g. "Total spent this cycle").
  final String? semanticLabel;

  /// Animation duration for ordinary value transitions.
  final Duration duration;

  /// Wrap alignment when the delta chip drops beneath the figure on narrow
  /// screens.
  final WrapAlignment alignment;

  const AppRollingNumber({
    super.key,
    required this.value,
    this.format,
    this.size = RollingNumberSize.lg,
    this.style,
    this.color,
    this.delta,
    this.formatDelta,
    this.showDelta = false,
    this.autoDelta = false,
    this.deltaLabel,
    this.goodDirection = RollingDeltaDirection.up,
    this.pillOnColor = false,
    this.hidden = false,
    this.hiddenText = '••••••',
    this.announce = true,
    this.semanticLabel,
    this.duration = AppMotion.rollingDigits,
    this.alignment = WrapAlignment.start,
  });

  @override
  State<AppRollingNumber> createState() => _AppRollingNumberState();
}

class _AppRollingNumberState extends State<AppRollingNumber>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late double _fromValue;
  late double _toValue;
  double? _lastAutoDelta;
  bool _reduceMotion = false;
  bool _initialized = false;
  Timer? _announceTimer;
  String? _lastAnnouncedText;

  String _format(double v) =>
      widget.format != null ? widget.format!(v) : Formatters.currency.format(v);

  String _formatDelta(double absDelta) => widget.formatDelta != null
      ? widget.formatDelta!(absDelta)
      : _format(absDelta);

  double get _currentValue {
    if (!_controller.isAnimating && _controller.value >= 1.0) return _toValue;
    final t = AppMotion.emphasized.transform(_controller.value.clamp(0.0, 1.0));
    return _fromValue + (_toValue - _fromValue) * t;
  }

  @override
  void initState() {
    super.initState();
    _fromValue = widget.value;
    _toValue = widget.value;
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: 1.0,
    );
    _lastAnnouncedText = widget.hidden ? null : _format(widget.value);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    _reduceMotion = reduced;
    if (!_initialized) {
      _initialized = true;
      _controller.value = 1.0;
    } else if (reduced && _controller.isAnimating) {
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant AppRollingNumber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }

    if (widget.value == oldWidget.value && widget.hidden == oldWidget.hidden) {
      // Unrelated rebuild or identical value: do not restart animation.
      return;
    }

    if (widget.hidden) {
      _announceTimer?.cancel();
      _fromValue = widget.value;
      _toValue = widget.value;
      _controller.value = 1.0;
      _lastAnnouncedText = null;
      return;
    }

    if (oldWidget.hidden && !widget.hidden) {
      // Unmasking snaps straight to authoritative value without revealing a
      // stale transition.
      _fromValue = widget.value;
      _toValue = widget.value;
      _controller.value = 1.0;
      _scheduleAnnouncement();
      return;
    }

    if (widget.value != oldWidget.value) {
      // Continue from whatever interpolated value is currently painted.
      final live = _currentValue;
      _fromValue = live;
      _toValue = widget.value;
      if (widget.autoDelta) {
        _lastAutoDelta = widget.value - oldWidget.value;
      }
      if (_reduceMotion || widget.duration == Duration.zero) {
        _controller.value = 1.0;
      } else {
        _controller.forward(from: 0.0);
      }
      _scheduleAnnouncement();
    }
  }

  void _scheduleAnnouncement() {
    _announceTimer?.cancel();
    if (!widget.announce || widget.hidden) return;
    final settledText = _format(widget.value);
    if (settledText == _lastAnnouncedText) return;
    final delay = _reduceMotion
        ? Duration.zero
        : widget.duration + const Duration(milliseconds: 60);
    _announceTimer = Timer(delay, () {
      if (!mounted || widget.hidden || !widget.announce) return;
      final latestText = _format(widget.value);
      if (latestText == _lastAnnouncedText) return;
      _lastAnnouncedText = latestText;
      final prefix =
          widget.semanticLabel != null && widget.semanticLabel!.isNotEmpty
              ? '${widget.semanticLabel}: '
              : '';
      final view = View.maybeOf(context);
      final direction = Directionality.maybeOf(context) ?? TextDirection.ltr;
      if (view != null) {
        SemanticsService.sendAnnouncement(
          view,
          '$prefix$latestText',
          direction,
        );
      }
    });
  }

  @override
  void dispose() {
    _announceTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  double? _resolvedDelta() {
    if (!widget.showDelta || widget.hidden) return null;
    if (widget.delta != null) return widget.delta;
    if (widget.autoDelta && _lastAutoDelta != null && _lastAutoDelta != 0) {
      return _lastAutoDelta;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final baseStyle = widget.style ??
        (widget.size == RollingNumberSize.lg
            ? AppText.amount(context, size: 34, weight: FontWeight.w800)
                .copyWith(letterSpacing: -1.0, height: 1.1)
            : AppText.amount(context, size: 20, weight: FontWeight.w800)
                .copyWith(letterSpacing: -0.4, height: 1.2));

    final effectiveStyle = baseStyle.copyWith(
      color: widget.color ?? baseStyle.color,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final finalText = widget.hidden ? widget.hiddenText : _format(widget.value);
    final semantic = widget.hidden
        ? '${widget.semanticLabel != null ? '${widget.semanticLabel}: ' : ''}Amount hidden'
        : '${widget.semanticLabel != null ? '${widget.semanticLabel}: ' : ''}$finalText';

    final deltaValue = _resolvedDelta();

    return Semantics(
      label: semantic,
      excludeSemantics: true,
      child: Wrap(
        spacing: widget.size == RollingNumberSize.lg ? AppSpacing.sm : 6,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: widget.alignment,
        children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final shownText = widget.hidden
                  ? widget.hiddenText
                  : (_controller.value >= 1.0
                      ? _format(widget.value)
                      : _format(_currentValue));
              return Text(
                shownText,
                maxLines: 1,
                softWrap: false,
                style: effectiveStyle,
              );
            },
          ),
          if (deltaValue != null) _buildDeltaChip(context, deltaValue),
        ],
      ),
    );
  }

  Widget _buildDeltaChip(BuildContext context, double deltaValue) {
    final isZero = deltaValue.abs() < 0.0001;
    final isUp = deltaValue > 0;
    final sign = isZero ? '' : (isUp ? '+' : '−');
    final suffix = widget.deltaLabel != null && widget.deltaLabel!.isNotEmpty
        ? ' ${widget.deltaLabel}'
        : '';
    final text = '$sign${_formatDelta(deltaValue.abs())}$suffix';

    final bool? favorable =
        isZero || widget.goodDirection == RollingDeltaDirection.neutral
            ? null
            : (isUp == (widget.goodDirection == RollingDeltaDirection.up));

    final dark = AppColors.isDark(context);
    final Color bg;
    final Color fg;
    if (widget.pillOnColor) {
      bg = dark ? AppColors.darkSurfaceElevated : AppPastel.pillFill;
      fg = favorable == null
          ? (dark ? AppColors.textPrimary(context) : AppPastel.pillInk)
          : favorable
              ? AppColors.incomeColorFor(dark)
              : AppColors.expenseColorFor(dark);
    } else if (favorable == null) {
      bg = dark ? AppColors.darkSurfaceAlt : AppPastel.neutralDeltaBg;
      fg = AppColors.textSecondary(context);
    } else if (favorable) {
      bg = dark
          ? AppColors.incomeColorFor(true).withValues(alpha: 0.16)
          : (AppColors.palette.id == 'pastel'
              ? AppPastel.mint
              : AppColors.wash(context, AppColors.incomeColorFor(false)));
      fg = AppColors.incomeColorFor(dark);
    } else {
      bg = dark
          ? AppColors.expenseColorFor(true).withValues(alpha: 0.16)
          : (AppColors.palette.id == 'pastel'
              ? AppPastel.coral
              : AppColors.wash(context, AppColors.expenseColorFor(false)));
      fg = AppColors.expenseColorFor(dark);
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: widget.size == RollingNumberSize.lg ? 10 : 8,
        vertical: widget.size == RollingNumberSize.lg ? 4 : 2.5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: AppText.weight(AppText.label(context), FontWeight.w700).copyWith(
          fontSize: widget.size == RollingNumberSize.lg ? 12 : 11,
          color: fg,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
