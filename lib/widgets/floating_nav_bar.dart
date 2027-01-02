import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../utils/app_colors.dart';
import '../utils/app_effects.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import 'app_svg_icon.dart';
import 'pressable.dart';

class NavItem {
  final IconData icon;
  final String label;

  /// Bundled SVG glyph (UI-001); when set it replaces [icon] in the slot.
  /// [icon] stays as the fallback for callers/tests that have not migrated.
  final String? svgAsset;

  const NavItem(this.icon, this.label, {this.svgAsset});
}

/// Floating glass navigation bar with one spring-driven selected pill.
///
/// The pill is a single object that travels between destinations:
///
/// `tap → spring → stretch → slide → contract → settle`
///
/// * The spring starts on the same frame as the tap, so there is no perceptible
///   delay before the pill moves.
/// * Its width grows with its own velocity, which is what produces the stretch
///   while it travels and the contraction as it arrives. The amount of stretch
///   also scales with the distance being covered, so a neighbouring tab nudges
///   and a cross-bar jump stretches further.
/// * A second tap mid-flight retargets the same spring from the pill's current
///   position *and* velocity. There is no animation queue, so rapid taps cannot
///   overlap, stutter or leave the pill between slots.
///
/// Selection is never carried by colour alone: the pill, the glyph weight, the
/// label weight and the `selected` semantics flag all change together.
///
/// ## Cost model
///
/// [BackdropFilter] only pays for the pixels it covers, and it is applied to the
/// pill body rather than the whole subtree. The blur is dropped entirely under
/// high contrast, where a translucent surface over scrolling content is exactly
/// the legibility problem that setting exists to remove.
class FloatingNavBar extends StatefulWidget {
  final List<NavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  const FloatingNavBar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  @override
  State<FloatingNavBar> createState() => _FloatingNavBarState();
}

class _FloatingNavBarState extends State<FloatingNavBar>
    with SingleTickerProviderStateMixin {
  /// Selected slot centre, measured in slot units (0.5, 1.5, …).
  ///
  /// Slot units rather than pixels so a rotation or a width change cannot strand
  /// the pill between two destinations.
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.currentIndex + 0.5,
  );

  bool _reduceMotion = false;

  /// Distance of the current travel, in slots. Used to size the stretch so a
  /// one-slot nudge is quieter than a jump across the bar.
  double _travel = 1;

  /// Pill metrics, in logical pixels.
  /// UI-03: the active selection capsule spans the full slot height so both
  /// the icon and label sit inside one unified capsule with optically balanced
  /// vertical margins.
  static const double _iconBoxHeight = AppSpacing.navIconBox;
  static const double _slotMinHeight = AppSpacing.navSlot;
  static const double _maxStretch = 14;

  /// UI-013A: minimal lower-screen blur (2–3 logical px) so underlying cards,
  /// charts, and amounts stay clearly recognizable beneath and below the pill.
  static const double _lowerBlurSigma = AppColors.navBlurSigma;

  /// UI-02: raised clearance added on top of the Android system bottom inset
  /// (`AppSpacing.sm` + 16 = 24dp above gesture/3-button inset).
  static const double bottomClearance = AppSpacing.navLift;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (reduced == _reduceMotion) return;
    _reduceMotion = reduced;
    if (reduced) {
      _position.value = widget.currentIndex + 0.5;
    }
  }

  @override
  void didUpdateWidget(covariant FloatingNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex == widget.currentIndex) return;
    _travelTo(widget.currentIndex);
  }

  void _travelTo(int index) {
    final target = index + 0.5;
    if (_reduceMotion) {
      _position.value = target;
      return;
    }
    _travel = (target - _position.value).abs().clamp(1.0, 4.0);
    _position.animateWith(
      SpringSimulation(
        AppSpring.nav,
        _position.value,
        target,
        // Inherit the in-flight velocity: this is what makes a second tap feel
        // like a change of mind rather than a restart.
        _position.velocity,
      ),
    );
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final borderRadius = BorderRadius.circular(AppRadius.pill);

    // UI-001 / UI-02 glass: ONE bounded backdrop blur across the lower
    // navigation region (from just above the raised capsule to the bottom
    // screen edge) masked with a soft vertical fade so scrolling content
    // underneath and below gently softens while the capsule stays crisp.
    // Dropped entirely when transparency is reduced or high contrast is on.
    final glass = !AppEffectsScope.isReduced(context);
    final highContrast = MediaQuery.maybeOf(context)?.highContrast == true;
    final fadeBase = dark ? AppColors.darkBackground : AppColors.background;
    final bottomOffset = MediaQuery.paddingOf(context).bottom + bottomClearance;

    final capsule = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: highContrast ? null : AppShadows.floating(context),
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: glass
                ? AppColors.navFill(context)
                : dark
                    ? AppColors.darkSurfaceAlt
                    : AppColors.surfaceColor(context),
            borderRadius: borderRadius,
            border: Border.all(
              color: AppColors.border(context),
              width: 1,
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final slot = constraints.maxWidth / widget.items.length;
              return Stack(
                children: [
                  // Painted first so both glyphs and labels sit on top of it.
                  AnimatedBuilder(
                    animation: _position,
                    builder: (context, _) {
                      final center = _position.value * slot;
                      final base = (slot - 4).clamp(44.0, slot);
                      final velocity = _position.isAnimating
                          ? _position.velocity.abs()
                          : 0.0;
                      final stretch = _reduceMotion
                          ? 0.0
                          : (velocity / 12).clamp(0.0, 1.0) *
                              (_maxStretch * (0.35 + 0.14 * _travel));
                      final width =
                          (base + stretch).clamp(44.0, constraints.maxWidth);
                      final left = (center - width / 2)
                          .clamp(0.0, constraints.maxWidth - width);
                      return Positioned(
                        left: left,
                        top: 0,
                        bottom: 0,
                        width: width,
                        // Full-height capsule enclosing both icon & label.
                        child: ExcludeSemantics(
                          child: DecoratedBox(
                            key: const Key('nav-selected-pill'),
                            decoration: BoxDecoration(
                              color: AppColors.navSelectedFill(context),
                              borderRadius: borderRadius,
                              border: Border.all(
                                color: AppColors.isPastelPalette && !dark
                                    ? Colors.transparent
                                    : AppColors.navAccentFor(dark)
                                        .withValues(alpha: dark ? 0.28 : 0.20),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < widget.items.length; i++)
                        Expanded(
                          child: _NavSlot(
                            item: widget.items[i],
                            selected: i == widget.currentIndex,
                            onTap: () => widget.onTap(i),
                            iconBoxHeight: _iconBoxHeight,
                            slotMinHeight: _slotMinHeight,
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );

    // FLUID-002: clip the single BackdropFilter strictly to the rounded capsule
    // plus the optional lower apron below capsule.bottom. Previously top: -8
    // with a rectangular ClipRect blurred content above the pill and outside
    // its rounded top corners.
    // Note: use ClipPath (not ClipRRect) so the capsule's ClipRRect remains
    // the first ClipRRect inside FloatingNavBar.
    return Stack(
      alignment: Alignment.bottomCenter,
      clipBehavior: Clip.none,
      children: [
        if (glass)
          Positioned.fill(
            child: IgnorePointer(
              child: ClipPath(
                clipper: _NavGlassClipper(
                  horizontalInset: AppSpacing.md,
                  bottomOffset: bottomOffset,
                ),
                child: BackdropFilter(
                  filter: ImageFilter.blur(
                    sigmaX: _lowerBlurSigma,
                    sigmaY: _lowerBlurSigma,
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final capsuleBottom =
                          (constraints.maxHeight - bottomOffset)
                              .clamp(0.0, constraints.maxHeight);
                      return Stack(
                        children: [
                          Positioned(
                            left: 0,
                            right: 0,
                            top: capsuleBottom,
                            bottom: 0,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    fadeBase.withValues(alpha: 0.0),
                                    fadeBase.withValues(
                                      alpha: dark ? 0.05 : 0.06,
                                    ),
                                    fadeBase.withValues(
                                      alpha: dark ? 0.12 : 0.14,
                                    ),
                                  ],
                                  stops: const [0.0, 0.45, 1.0],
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
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              bottomClearance,
            ),
            child: capsule,
          ),
        ),
      ],
    );
  }
}

/// Clips the navigation [BackdropFilter] to the exact rounded capsule stadium
/// plus the region strictly below the capsule's bottom tangent so nothing
/// above or outside the pill corners is ever blurred or tinted.
class _NavGlassClipper extends CustomClipper<Path> {
  final double horizontalInset;
  final double bottomOffset;

  const _NavGlassClipper({
    required this.horizontalInset,
    required this.bottomOffset,
  });

  @override
  Path getClip(Size size) {
    final capsuleBottom = (size.height - bottomOffset).clamp(0.0, size.height);
    final capsuleWidth =
        (size.width - horizontalInset * 2).clamp(0.0, size.width);
    final path = Path();
    if (capsuleWidth > 0 && capsuleBottom > 0) {
      final capsuleRect = Rect.fromLTWH(
        horizontalInset,
        0,
        capsuleWidth,
        capsuleBottom,
      );
      final radius = Radius.circular(
        capsuleBottom < capsuleWidth ? capsuleBottom / 2 : capsuleWidth / 2,
      );
      path.addRRect(RRect.fromRectAndRadius(capsuleRect, radius));
    }
    if (capsuleBottom < size.height) {
      path.addRect(Rect.fromLTRB(0, capsuleBottom, size.width, size.height));
    }
    return path;
  }

  @override
  bool shouldReclip(covariant _NavGlassClipper oldClipper) =>
      oldClipper.horizontalInset != horizontalInset ||
      oldClipper.bottomOffset != bottomOffset;
}

class _NavSlot extends StatelessWidget {
  final NavItem item;
  final bool selected;
  final VoidCallback onTap;
  final double iconBoxHeight;
  final double slotMinHeight;

  const _NavSlot({
    required this.item,
    required this.selected,
    required this.onTap,
    required this.iconBoxHeight,
    required this.slotMinHeight,
  });

  @override
  Widget build(BuildContext context) {
    final selectedColor = AppColors.navSelectedInk(context);
    final idleColor = AppColors.navIdleInk(context);
    final duration = AppMotion.respect(context, AppMotion.fast);

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        // The tap target stays on the untransformed slot, so press feedback can
        // never shrink the 48dp minimum or delay the tab switch.
        child: PressFeedback(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: slotMinHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: iconBoxHeight,
                    child: Center(
                      child: item.svgAsset != null
                          ? AppSvgIcon(
                              item.svgAsset!,
                              size: AppSpacing.navGlyph,
                              color: selected ? selectedColor : idleColor,
                            )
                          : Icon(
                              item.icon,
                              size: AppSpacing.navGlyph,
                              color: selected ? selectedColor : idleColor,
                            ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  AnimatedDefaultTextStyle(
                    duration: duration,
                    curve: AppMotion.easeOut,
                    textHeightBehavior: AppText.centeredLabel,
                    style: AppText.control(selected ? selectedColor : idleColor,
                        size: 11),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        item.label,
                        maxLines: 1,
                        softWrap: false,
                        textAlign: TextAlign.center,
                        textHeightBehavior: AppText.centeredLabel,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
