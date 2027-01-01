// SS-COMP-005 — AppSquishSwitch
// Independent Flutter-native elastic capsule switch implementation.
//
// Behavioral reference reviewed: React Bits "SquishSwitch"
// (commit 2d616b2e0428225537d51d1ddaae00fa7f50b050,
// license: MIT + Commons Clause License Condition v1.0, Copyright (c) 2026 David Haz).
//
// Per owner licensing decision, NO code or CSS was copied or translated from
// React Bits. This widget is written from scratch using native Flutter SDK
// AnimationController, SpringSimulation, GestureDetector, and semantics.
// It is part of the SpendSense application only.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';

/// Elastic capsule toggle switch with velocity-coupled horizontal stretch,
/// area-preserving vertical compression, spring settling, and **safe
/// commit-once-on-release** callback semantics.
///
/// Key safety properties:
/// * Dragging moves the thumb smoothly without firing side effects mid-drag.
/// * [onChanged] is invoked **at most once** per completed tap or drag release,
///   and only when the final settled side differs from the press-start value.
/// * Canceled drags spring back to the original value with zero callbacks.
/// * Always renders the authoritative controlled [value]; if an async provider
///   rejects a toggle, the thumb smoothly springs back to the actual state.
/// * Minimum 48×48 logical-pixel touch target, keyboard Space/Enter activation,
///   visible focus ring, and full reduced-motion collapse.
class AppSquishSwitch extends StatefulWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  /// Track width and height in logical pixels.
  final double trackWidth;
  final double trackHeight;

  /// Optional custom enabled/disabled track and thumb colors. Defaults derive
  /// from [AppColors] and [AppPastel].
  final Color? activeTrackColor;
  final Color? inactiveTrackColor;
  final Color? activeThumbColor;
  final Color? inactiveThumbColor;

  /// Semantic settings domain used to pick a Pastel track accent when
  /// [activeTrackColor] is omitted (`appearance`, `privacy`, `sync`,
  /// `notifications`, `accessibility`, `ai`, `general`).
  final String domain;

  /// Elastic stretch intensity (0 = rigid circle, 1 = pronounced squash).
  final double stretchIntensity;

  /// Spring response speed factor (0.5 = relaxed, 1.0 = balanced, 1.5 = crisp).
  final double speedFactor;

  const AppSquishSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
    this.trackWidth = 56,
    this.trackHeight = 32,
    this.activeTrackColor,
    this.inactiveTrackColor,
    this.activeThumbColor,
    this.inactiveThumbColor,
    this.domain = 'general',
    this.stretchIntensity = 0.36,
    this.speedFactor = 1.0,
  });

  @override
  State<AppSquishSwitch> createState() => _AppSquishSwitchState();
}

class _AppSquishSwitchState extends State<AppSquishSwitch>
    with TickerProviderStateMixin {
  late final AnimationController _travel;
  late final AnimationController _pressScale;
  bool _dragging = false;
  bool _canceled = false;
  bool _dragStartValue = false;
  bool _focused = false;
  bool _reduceMotion = false;
  double _dragStartLocalX = 0;
  double _dragStartTravel = 0;

  bool get _enabled => widget.onChanged != null;

  double get _inset => (widget.trackHeight * 0.11).clamp(3.0, 5.0);
  double get _thumbBase => widget.trackHeight - _inset * 2;
  double get _maxTravel =>
      (widget.trackWidth - _inset * 2 - _thumbBase).clamp(1.0, double.infinity);

  SpringDescription get _spring {
    final factor = widget.speedFactor.clamp(0.4, 2.0);
    return SpringDescription(
      mass: 0.9,
      stiffness: 360 * factor,
      damping: 26 * (0.7 + 0.3 * factor),
    );
  }

  @override
  void initState() {
    super.initState();
    _travel = AnimationController.unbounded(
      vsync: this,
      value: widget.value ? 1.0 : 0.0,
    );
    _pressScale = AnimationController(
      vsync: this,
      duration: AppMotion.switchPress,
      lowerBound: 1.0,
      upperBound: 1.08,
      value: 1.0,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (_reduceMotion) {
      _travel.value = widget.value ? 1.0 : 0.0;
      _pressScale.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant AppSquishSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && oldWidget.value != widget.value) {
      _animateTo(widget.value ? 1.0 : 0.0);
    }
  }

  void _animateTo(double target) {
    if (_reduceMotion) {
      _travel.value = target;
      return;
    }
    _travel.animateWith(
      SpringSimulation(_spring, _travel.value, target, _travel.velocity),
    );
  }

  void _onTap() {
    if (!_enabled) return;
    widget.onChanged!(!widget.value);
  }

  void _onDragStart(DragStartDetails details) {
    if (!_enabled) return;
    _dragging = true;
    _canceled = false;
    _dragStartValue = widget.value;
    _dragStartLocalX = details.localPosition.dx;
    _dragStartTravel = _travel.value.clamp(0.0, 1.0);
    if (!_reduceMotion) _pressScale.forward();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!_dragging || _canceled || !_enabled) return;
    final dx = details.localPosition.dx - _dragStartLocalX;
    final next = (_dragStartTravel + dx / _maxTravel).clamp(0.0, 1.0);
    _travel.value = next;
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_dragging || _canceled) {
      _dragging = false;
      _canceled = false;
      return;
    }
    _dragging = false;
    if (!_reduceMotion) _pressScale.reverse();

    final projected = _travel.value +
        (details.velocity.pixelsPerSecond.dx / (_maxTravel * 12));
    final nextValue = projected >= 0.5;
    if (nextValue != _dragStartValue && _enabled) {
      // Commit exactly once on release. Keep waiting for parent to update
      // widget.value; if parent declines/fails, spring smoothly back.
      widget.onChanged!(nextValue);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_dragging) {
          _animateTo(widget.value ? 1.0 : 0.0);
        }
      });
    } else {
      _animateTo(_dragStartValue ? 1.0 : 0.0);
    }
  }

  void _onDragCancel() {
    if (!_dragging) return;
    _canceled = true;
    _dragging = false;
    if (!_reduceMotion) _pressScale.reverse();
    // Restore press-start visual without invoking onChanged.
    _animateTo(_dragStartValue ? 1.0 : 0.0);
  }

  @override
  void dispose() {
    _travel.dispose();
    _pressScale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);

    final trackOn = widget.activeTrackColor ??
        (dark
            ? AppColors.switchTrackOnFor(true)
            : (AppColors.palette.id == 'pastel'
                ? AppPastel.switchTintFor(widget.domain)
                : AppColors.switchTrackOnFor(false)));
    final trackOff = widget.inactiveTrackColor ??
        (dark ? AppColors.darkSurfaceElevated : AppColors.switchTrackOff);

    final surface = AppColors.surfaceColor(context);
    final thumbOn = widget.activeThumbColor ??
        AppColors.resolveInk(
          !dark && AppColors.palette.id == 'pastel'
              ? AppColors.palette.inkLight
              : AppColors.switchThumbOnFor(dark),
          Color.alphaBlend(trackOn, surface),
          minContrast: 3,
        );
    final thumbOff = widget.inactiveThumbColor ??
        AppColors.resolveInk(
          AppColors.textSecondary(context),
          Color.alphaBlend(trackOff, surface),
          minContrast: 3,
        );

    final focusColor = AppPastel.focusRing(context);

    final colorDuration = _reduceMotion ? Duration.zero : AppMotion.switchTint;

    return Semantics(
      toggled: widget.value,
      enabled: _enabled,
      label: widget.semanticLabel,
      onTap: _enabled ? _onTap : null,
      excludeSemantics: true,
      child: FocusableActionDetector(
        enabled: _enabled,
        onShowFocusHighlight: (f) => setState(() => _focused = f),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _onTap();
              return null;
            },
          ),
        },
        child: Listener(
          onPointerCancel: (_) => _onDragCancel(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onTap: _enabled ? _onTap : null,
            onHorizontalDragStart: _enabled ? _onDragStart : null,
            onHorizontalDragUpdate: _enabled ? _onDragUpdate : null,
            onHorizontalDragEnd: _enabled ? _onDragEnd : null,
            onHorizontalDragCancel: _enabled ? _onDragCancel : null,
            child: ConstrainedBox(
              // Accessible 48dp minimum interactive touch target.
              constraints: BoxConstraints(
                minWidth: widget.trackWidth < AppSpacing.touchTarget
                    ? AppSpacing.touchTarget
                    : widget.trackWidth + AppSpacing.xs,
                minHeight: AppSpacing.touchTarget,
              ),
              child: Center(
                child: Opacity(
                  opacity: _enabled ? 1.0 : 0.48,
                  child: AnimatedContainer(
                    duration: colorDuration,
                    width: widget.trackWidth,
                    height: widget.trackHeight,
                    decoration: BoxDecoration(
                      color: widget.value ? trackOn : trackOff,
                      borderRadius:
                          BorderRadius.circular(widget.trackHeight / 2),
                      border: Border.all(
                        color: _focused
                            ? focusColor
                            : (widget.value
                                ? (dark
                                    ? Colors.white.withValues(alpha: 0.25)
                                    : Colors.black.withValues(alpha: 0.14))
                                : (dark
                                    ? Colors.white.withValues(alpha: 0.18)
                                    : Colors.black.withValues(alpha: 0.16))),
                        width: _focused ? 2.5 : 1.0,
                      ),
                    ),
                    child: AnimatedBuilder(
                      animation: Listenable.merge([_travel, _pressScale]),
                      builder: (context, _) {
                        final t = _travel.value.clamp(0.0, 1.0);
                        // Elastic deformation driven by in-flight spring velocity
                        // (zero when reduced motion is active).
                        final rawSpeed = _reduceMotion
                            ? 0.0
                            : (_travel.isAnimating
                                ? _travel.velocity.abs()
                                : 0.0);
                        final stretchGain =
                            widget.stretchIntensity.clamp(0.0, 0.8);
                        final midBoost =
                            _dragging ? (0.5 - (t - 0.5).abs()) * 0.25 : 0.0;
                        final elong = 1.0 +
                            ((rawSpeed / 14.0).clamp(0.0, 0.42) + midBoost) *
                                stretchGain;
                        // Preserve approximate thumb area (sx * sy ≈ 1).
                        final sx = elong * _pressScale.value;
                        final sy = _pressScale.value / elong;
                        final thumbColor =
                            Color.lerp(thumbOff, thumbOn, t) ?? thumbOn;
                        final x = _inset + _maxTravel * t;

                        return Stack(
                          children: [
                            Positioned(
                              left: x,
                              top: _inset,
                              width: _thumbBase,
                              height: _thumbBase,
                              child: Transform.scale(
                                scaleX: sx,
                                scaleY: sy,
                                alignment: Alignment.center,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: thumbColor,
                                    borderRadius: BorderRadius.circular(
                                      _thumbBase / 2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: dark ? 0.35 : 0.18,
                                        ),
                                        blurRadius: 4,
                                        offset: const Offset(0, 1.5),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Drop-in row pairing title, optional subtitle/leading icon, and
/// [AppSquishSwitch]. Tapping the row toggles the switch once.
class AppSquishSwitchTile extends StatelessWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String domain;
  final EdgeInsetsGeometry contentPadding;

  const AppSquishSwitchTile({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.domain = 'general',
    this.contentPadding = const EdgeInsets.symmetric(
      horizontal: AppSpacing.lg,
      vertical: AppSpacing.sm,
    ),
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: enabled ? () => onChanged!(!value) : null,
        child: Padding(
          padding: contentPadding,
          child: Row(
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: AppSpacing.md),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: AppText.bodyStrong(context),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: AppText.bodySmall(context),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              AppSquishSwitch(
                value: value,
                onChanged: onChanged,
                semanticLabel: title,
                domain: domain,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
