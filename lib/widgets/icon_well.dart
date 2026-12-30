import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';
import 'app_svg_icon.dart';

/// The one tinted plate every leading glyph sits on.
///
/// Settings rows, the dock and any list that puts an icon before its title use
/// this so a well is the same size, radius and ink everywhere. A well is a
/// 12% (light) / 22% (dark) tint of the icon's own colour, so painting the
/// glyph in that colour measured ~2-3:1 and some icons effectively vanished.
/// [AppColors.inkOn] lifts the glyph until it clears AA against the well it
/// actually sits on — always route the colour through it.
///
/// [color] is a palette role (`AppColors.azure`, `brandBright`, …), not a fixed
/// hue: it resolves per palette, so check the result in every theme.
///
/// UI-001: pass [svgAsset] (an `AppIcons` glyph) instead of [icon] to paint
/// the bundled SVG family. The plate, size and ink resolution are identical;
/// only the rasterizer changes.
class IconWell extends StatelessWidget {
  final IconData? icon;
  final String? svgAsset;
  final Color color;

  /// Corner shape of the plate. Defaults to the squircle used by list rows;
  /// pass `BorderRadius.circular(AppRadius.pill)` for a circle.
  final BorderRadius? borderRadius;

  const IconWell({
    super.key,
    this.icon,
    required this.color,
    this.borderRadius,
    this.svgAsset,
  }) : assert(
          icon != null || svgAsset != null,
          'IconWell needs a Material icon or an SVG asset',
        );

  /// The well's fill for the current theme. Exposed so a caller that also
  /// tints a neighbouring element matches the plate exactly.
  static Color fill(Color color, bool isDark) =>
      color.withValues(alpha: isDark ? 0.22 : 0.12);

  /// Lowest plate-to-card contrast at which a well still reads as a plate.
  ///
  /// Light wells are a 12% tint on white and measure about 1.16-1.18:1 in every
  /// palette, which has always read as a soft plate, so the floor there only
  /// rejects a well with no plate at all. Dark wells are a 22% tint on a dark
  /// card; Deep Navy's slate `brand` measured about 1.1:1 and the plate
  /// disappeared, so the dark floor is stricter.
  static double minPlateContrast(bool isDark) => isDark ? 1.18 : 1.10;

  /// The colour the well is actually tinted with.
  ///
  /// A palette role such as `brand` can be a dark slate (Deep Navy's is
  /// #253745), and 22% of it over a #11212D card is invisible: the row then
  /// shows a floating glyph with no plate while its neighbours have one. When
  /// the requested tint would not separate from the card, the accent takes its
  /// place so every row in a section keeps the same plate.
  static Color plateTint(Color color, bool isDark) {
    final base = AppColors.glassBase(isDark);
    final plate = Color.alphaBlend(fill(color, isDark), base);
    if (AppColors.contrastRatio(plate, base) >= minPlateContrast(isDark)) {
      return color;
    }
    return AppColors.navAccentFor(isDark);
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final isPastel = AppColors.isPastelPalette;
    final tint = plateTint(color, dark);
    final tinted = fill(tint, dark);
    final pastelPlate = isPastel && borderRadius == null
        ? Color.alphaBlend(
            color.withValues(alpha: dark ? 0.18 : 0.22),
            dark ? AppColors.darkSurfaceElevated : Colors.white,
          )
        : tinted;
    // Measure against the card the plate is composited onto.
    final ink = AppColors.inkOn(
      isPastel && borderRadius == null
          ? (dark ? tint : AppColors.palette.inkLight)
          : tint,
      pastelPlate,
      AppColors.glassBase(dark),
    );
    final wellRadius = borderRadius ??
        BorderRadius.circular(isPastel ? AppRadius.well : AppRadius.sm);
    // UI-003: wells fed a Material [icon] paint its bundled-SVG equivalent
    // where one exists (see `svgForMaterialIcon`); explicit [svgAsset] wins.
    final mapped =
        svgAsset == null && icon != null ? svgForMaterialIcon(icon!) : null;
    return Container(
      width: AppSpacing.wellSize,
      height: AppSpacing.wellSize,
      decoration: BoxDecoration(
        color: isPastel && borderRadius == null ? pastelPlate : tinted,
        borderRadius: wellRadius,
      ),
      child: svgAsset != null
          ? AppSvgIcon(
              svgAsset!,
              size: AppSpacing.wellGlyph,
              color: ink,
            )
          : mapped != null
              ? AppSvgIcon(
                  mapped.asset,
                  size: AppSpacing.wellGlyph,
                  color: ink,
                  rotationDegrees: mapped.rotationDegrees,
                )
              : Icon(
                  icon!,
                  size: AppSpacing.wellGlyph,
                  color: ink,
                ),
    );
  }
}
