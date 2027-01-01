import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import '../utils/app_effects.dart';
import '../utils/app_spacing.dart';

/// Barrier behind every modal sheet. One value so no sheet dims more than
/// another; it is the shared [AppColors.scrim].
const Color kSheetBarrierColor = AppColors.scrim;

/// Sheet motion: [AppMotion.base] in, [AppMotion.fast] out, both zero when the
/// platform asks for reduced motion.
AnimationStyle appSheetAnimation(BuildContext context) {
  final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
  return AnimationStyle(
    duration: reduced ? Duration.zero : AppMotion.sheet,
    reverseDuration: reduced ? Duration.zero : AppMotion.fast,
    curve: AppMotion.emphasized,
    reverseCurve: AppMotion.easeOut,
  );
}

/// The one way the app opens a bottom sheet.
///
/// Every sheet gets the same entry/exit motion, barrier, safe-area handling and
/// drag/tap dismissal:
/// * `useSafeArea` keeps the sheet below the status bar.
/// * A sheet that uses the themed (opaque) surface is wrapped in a bottom-only
///   [SafeArea], so the last row clears the system navigation bar while the
///   surface still paints underneath it. A sheet with a *transparent*
///   background paints its own surface and handles the inset itself (the
///   Add, SMS date and salary sheets); wrapping those would leave a see-through
///   strip under the sheet, so they are not wrapped. Flutter's
///   `MediaQuery.padding` already shrinks while the keyboard is open, so
///   neither case doubles up with `viewInsets` padding.
/// * `isScrollControlled` lets a sheet grow past half height for large text and
///   rise above the keyboard; content still sizes to itself.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? backgroundColor,
  ShapeBorder? shape,
  bool isDismissible = true,
  bool enableDrag = true,
}) {
  final ownsSurface = backgroundColor == Colors.transparent;
  // UI-003 modal chrome: a themed sheet (no explicit background) goes
  // slightly translucent over one bounded backdrop blur — the sheet is a
  // floating surface, while rows/cards inside it stay solid. Explicit or
  // transparent backgrounds are never overridden (only the blur layer
  // joins those sheets, visible at their margins). Reduced transparency /
  // high contrast keep the previous opaque themed surface verbatim.
  // Geometry, safe-area handling and dismissal are unchanged.
  final glass = !AppEffectsScope.isReduced(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    backgroundColor: glass && backgroundColor == null
        ? AppColors.overlaySurface(context)
            .withValues(alpha: AppColors.sheetFillAlpha)
        : backgroundColor,
    shape: shape ??
        (AppColors.isPastelPalette
            ? const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(AppRadius.sheet),
                ),
              )
            : null),
    barrierColor: kSheetBarrierColor,
    sheetAnimationStyle: appSheetAnimation(context),
    builder: (ctx) {
      final content = ownsSurface
          ? builder(ctx)
          : SafeArea(top: false, child: builder(ctx));
      if (!glass) return content;
      return Stack(
        children: [
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: AppColors.glassBlurSigma,
                sigmaY: AppColors.glassBlurSigma,
              ),
              child: const SizedBox.expand(),
            ),
          ),
          content,
        ],
      );
    },
  );
}

/// Shared visual handle. The modal route owns drag and dismissal semantics.
class AppSheetHandle extends StatelessWidget {
  const AppSheetHandle({super.key, this.margin = EdgeInsets.zero});
  final EdgeInsetsGeometry margin;
  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: AppSpacing.wellSize,
          height: AppSpacing.xs,
          margin: margin,
          decoration: BoxDecoration(
            color: AppColors.border(context),
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
        ),
      );
}
