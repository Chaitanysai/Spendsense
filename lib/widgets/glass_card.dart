import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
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
    final borderRadius = BorderRadius.circular(radius);
    final resolvedPadding = padding ?? const EdgeInsets.all(AppSpacing.xl);
    final fill = tint ?? AppColors.surfaceColor(context);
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
        child: onTap == null
            ? Padding(padding: resolvedPadding, child: child)
            : Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: borderRadius,
                  onTap: onTap,
                  child: Padding(padding: resolvedPadding, child: child),
                ),
              ),
      ),
    );
    return onTap == null ? content : PressFeedback(child: content);
  }
}
