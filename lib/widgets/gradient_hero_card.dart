import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import '../utils/app_effects.dart';
import '../utils/app_spacing.dart';
import 'pressable.dart';

/// Subtle diagonal lit-edge sheen for hero surfaces (UI-001). Kept well
/// below [AppColors.glassSheen]: this paints over a saturated gradient that
/// carries white figures, so the overlay must not wash out their contrast.
const LinearGradient _heroSheen = LinearGradient(
  colors: [Color(0x24FFFFFF), Color(0x00FFFFFF)],
  stops: [0.0, 0.5],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

/// Theme-led highlight surface reserved for the primary summary on a screen.
class GradientHeroCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final Gradient? gradient;
  final VoidCallback? onTap;
  final bool glow;
  final Color? glowColor;

  /// Overlays the lit-edge [_heroSheen] (UI-001). Off by default so every
  /// existing hero is unchanged; the Home cycle hero opts in. Suppressed
  /// entirely when transparency is reduced.
  final bool sheen;

  const GradientHeroCard({
    super.key,
    required this.child,
    this.padding,
    this.radius = AppRadius.xl,
    this.gradient,
    this.onTap,
    this.glow = false,
    this.glowColor,
    this.sheen = false,
  });

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    final surface = Container(
      padding: padding ?? const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        gradient: gradient ?? AppColors.heroSurfaceGradient(context),
        borderRadius: borderRadius,
        border: AppColors.heroBorder(context),
      ),
      child: child,
    );
    final showSheen = sheen && !AppEffectsScope.isReduced(context);
    final card = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: AppShadows.hero(context),
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: showSheen
            ? Stack(
                children: [
                  surface,
                  const Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(gradient: _heroSheen),
                      ),
                    ),
                  ),
                ],
              )
            : surface,
      ),
    );
    if (onTap == null) return card;
    return Pressable(onTap: onTap, borderRadius: borderRadius, child: card);
  }
}
