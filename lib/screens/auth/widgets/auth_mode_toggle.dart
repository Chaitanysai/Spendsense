import 'package:flutter/material.dart';

import '../../../services/sound_service.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_spacing.dart';
import '../../../widgets/segmented_pill_bar.dart';

/// The two in-place states of the auth screen.
enum AuthMode { signIn, createAccount }

/// Segmented pill toggle between the sign-in and create-account forms.
///
/// Disabled during submission. Both labels can wrap at larger text scales.
class AuthModeToggle extends StatelessWidget {
  final AuthMode mode;
  final ValueChanged<AuthMode> onSelect;

  /// False while a request is in flight, so the mode cannot be swapped out
  /// from under a submit.
  final bool enabled;

  const AuthModeToggle({
    super.key,
    required this.mode,
    required this.onSelect,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: SegmentedTrackControl<AuthMode>(
        selected: mode,
        onSelect: onSelect,
        enabled: enabled,
        expand: true,
        horizontalPadding: AppSpacing.xs,
        sound: SoundEventType.selectionChanged,
        segments: [
          for (final value in AuthMode.values)
            PillSegment(
                value: value,
                label: value == AuthMode.signIn ? 'Sign in' : 'Create account',
                activeSurface: AppColors.navSelectedFill(context),
                activeInk: AppColors.navSelectedInk(context)),
        ],
      ),
    );
  }
}
