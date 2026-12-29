import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// One bundled SVG glyph from the [AppIcons] family, tinted to [color].
///
/// Flutter has no built-in SVG renderer, and writing a path parser for six
/// path commands would duplicate `flutter_svg` (MIT, pure Dart — no native
/// code, no Android/Gradle changes, no `minSdk` impact). The bundled files
/// keep `fill="currentColor"`; the [ColorFilter] below repaints them in the
/// caller's resolved ink, so contrast math stays in `AppColors` exactly as
/// it does for Material glyphs.
///
/// Semantics are always excluded: every call site already carries its label
/// (nav slot, dock slot, tile, hero toggle), and a decorative glyph must
/// never become a second TalkBack stop.
class AppSvgIcon extends StatelessWidget {
  final String asset;
  final double? size;
  final Color? color;

  /// Clockwise rotation in degrees. The dock reuses the thick up/down pair
  /// turned 45 degrees (north-east income, south-west expense) instead of
  /// bundling four near-duplicate diagonal glyphs. Layout size is unchanged;
  /// the parent wells do not clip.
  final double rotationDegrees;

  const AppSvgIcon(
    this.asset, {
    super.key,
    this.size,
    this.color,
    this.rotationDegrees = 0,
  });

  @override
  Widget build(BuildContext context) {
    Widget child = ExcludeSemantics(
      child: SvgPicture.asset(
        asset,
        width: size,
        height: size,
        colorFilter: color == null
            ? null
            : ColorFilter.mode(color!, BlendMode.srcIn),
      ),
    );
    if (size != null) {
      // A tight parent (a fixed 40dp well) otherwise wins over the SVG's
      // requested size and the glyph renders at well size. Unconstrain the
      // exact-size box so [size] is honoured everywhere; the parent's own
      // alignment/centering then positions it, exactly like a Material Icon.
      child = UnconstrainedBox(
        child: SizedBox(width: size, height: size, child: child),
      );
    }
    if (rotationDegrees != 0) {
      child = Transform.rotate(
        angle: rotationDegrees * math.pi / 180,
        child: child,
      );
    }
    return child;
  }
}
