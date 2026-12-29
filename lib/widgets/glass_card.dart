import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import '../utils/app_effects.dart';
import '../utils/app_spacing.dart';
import 'pressable.dart';

/// Semantic alias for the shared enterprise card surface.
typedef AppCard = GlassCard;

/// Kept for source compatibility with the floating navigation widget.
class GlassHighlight extends StatelessWidget {
  final double inset;

  const GlassHighlight({super.key, this.inset = 16});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Shared enterprise surface for content groups and interactive cards.
///
/// Glass treatment is deliberately opt-in and restrained (UI-001):
/// * [sheen] overlays the published diagonal highlight — a lit top edge,
///   not a blur. Suppressed when transparency is reduced.
/// * [blur] > 0 adds a single [BackdropFilter] and switches the fill to
///   the translucent glass fill. Default 0: cards live in scrolling lists,
///   where a blur per row is the expensive nested-blur pattern the design
///   standard forbids. The pilot's one real blur sits on the floating
///   navigation bar, over scrolling content.
/// * Reduced transparency (preference or high contrast) always returns
///   the opaque enterprise surface, whatever the caller asked for.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final double blur;
  final VoidCallback? onTap;
  final bool sheen;
  final Color? tint;
  final Gradient? gradient;
  final bool elevated;

  const GlassCard({
    super.key,
    required this.child,
    this.padding,
    this.radius = AppRadius.lg,
    this.blur = 0,
    this.onTap,
    this.sheen = false,
    this.tint,
    this.gradient,
    this.elevated = true,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveRadius =
        AppColors.isPastelPalette && radius == AppRadius.lg
            ? AppRadius.card
            : radius;
    final borderRadius = BorderRadius.circular(effectiveRadius);
    final resolvedPadding = padding ?? const EdgeInsets.all(AppSpacing.xl);
    final reduced = AppEffectsScope.isReduced(context);
    final glassBlur = blur > 0 && !reduced;
    final fill = tint ??
        (glassBlur
            ? AppColors.glassFill(context)
            : AppColors.surfaceColor(context));

    Widget inner = onTap == null
        ? Padding(padding: resolvedPadding, child: child)
        : Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: borderRadius,
              onTap: onTap,
              child: Padding(padding: resolvedPadding, child: child),
            ),
          );
    if (sheen && !reduced && gradient == null) {
      inner = Stack(
        children: [
          inner,
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: AppColors.glassSheen),
              ),
            ),
          ),
        ],
      );
    }
    if (glassBlur) {
      inner = BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: inner,
      );
    }

    final content = Container(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        gradient: gradient,
        color: gradient == null ? fill : null,
        border: Border.all(
          color:
              gradient == null ? AppColors.border(context) : Colors.transparent,
        ),
        boxShadow:
            elevated && gradient == null ? AppShadows.card(context) : null,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: inner,
      ),
    );
    return onTap == null ? content : PressFeedback(child: content);
  }
}
