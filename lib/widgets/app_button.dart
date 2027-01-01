import 'package:flutter/material.dart';

import '../services/sound_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import 'pressable.dart';
import 'app_svg_icon.dart';
import 'sound_scope.dart';

/// Primary action button — solid high-contrast fill, press feedback and
/// an inline loading state. Uses a real [Material] + [InkWell] for accessibility.
class AppPrimaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool loading;
  final bool expand;
  final Gradient? gradient;

  /// Cue fired when pressed. Defaults to [SoundEventType.buttonTap]; pass
  /// `null` on buttons whose real feedback is a state-changing cue.
  final SoundEventType? sound;

  const AppPrimaryButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.loading = false,
    this.expand = true,
    this.gradient,
    this.sound = SoundEventType.buttonTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final ink = gradient == null
        ? AppColors.resolveInk(Colors.white, AppColors.filledBrand)
        : AppColors.inkOnGradient(gradient!);
    final borderRadius = BorderRadius.circular(AppRadius.button);

    // The InkWell below is the only tap handler, so a press can never run the
    // callback twice. PressFeedback only observes the pointer for the scale.
    void handle() {
      final event = sound;
      if (event != null) SoundScope.play(context, event);
      onPressed!();
    }

    return Opacity(
      opacity: enabled || loading ? 1 : 0.55,
      child: PressFeedback(
        enabled: enabled,
        child: Container(
          width: expand ? double.infinity : null,
          constraints: const BoxConstraints(minHeight: AppSpacing.buttonHeight),
          decoration: BoxDecoration(
            color: gradient == null ? AppColors.filledBrand : null,
            gradient: gradient,
            borderRadius: borderRadius,
            boxShadow: enabled ? AppShadows.floating(context) : null,
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: borderRadius,
              onTap: enabled ? handle : null,
              child: Center(
                child: loading
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: ink,
                          semanticsLabel: label,
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (icon != null) ...[
                            AppGlyphIcon(icon!,
                                color: ink, size: AppSpacing.wellGlyph),
                            const SizedBox(width: AppSpacing.sm),
                          ],
                          Flexible(
                            child: Text(
                              label,
                              textAlign: TextAlign.center,
                              style: AppText.button(ink),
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

/// Subtle secondary action — tinted fill, brand ink.
class AppGhostButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  /// See [AppPrimaryButton.sound].
  final SoundEventType? sound;

  const AppGhostButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.sound = SoundEventType.buttonTap,
  });

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(AppRadius.button);

    // Single cue owner, exactly as on the primary button.
    void handle() {
      final event = sound;
      if (event != null) SoundScope.play(context, event);
      onPressed!();
    }

    final enabled = onPressed != null;

    return PressFeedback(
      enabled: enabled,
      child: Container(
        constraints: const BoxConstraints(minHeight: AppSpacing.touchTarget),
        decoration: BoxDecoration(
          color: AppColors.surfaceColor(context),
          borderRadius: borderRadius,
          border: Border.all(
            color: AppColors.border(context),
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: borderRadius,
            onTap: enabled ? handle : null,
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    AppGlyphIcon(icon!,
                        color: AppColors.brandInk(context), size: 18),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: AppText.button(AppColors.brandInk(context)),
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
