import 'package:flutter/widgets.dart';

/// Ambient-effects settings for translucent surfaces (UI-001 pilot).
///
/// [reduceTransparency] is the user's persisted "Reduce transparency"
/// preference (Settings → Appearance, via `ThemeProvider`). When it is on —
/// or when the platform reports high contrast — glass surfaces must fall
/// back to opaque fills with no backdrop blur and no sheen: a translucent
/// surface over scrolling content is exactly the legibility problem those
/// settings exist to remove.
///
/// Absent a scope (bare widget tests, embedded previews) the default is
/// effects allowed, matching the pre-pilot behaviour.
class AppEffectsScope extends InheritedWidget {
  final bool reduceTransparency;

  const AppEffectsScope({
    super.key,
    required this.reduceTransparency,
    required super.child,
  });

  static AppEffectsScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppEffectsScope>();

  static bool reducedOf(BuildContext context) =>
      maybeOf(context)?.reduceTransparency ?? false;

  /// True when translucent glass must give way to solid surfaces: the user
  /// preference, or platform high contrast (`MediaQuery.highContrast`).
  static bool isReduced(BuildContext context) =>
      reducedOf(context) ||
      (MediaQuery.maybeOf(context)?.highContrast ?? false);

  @override
  bool updateShouldNotify(covariant AppEffectsScope oldWidget) =>
      oldWidget.reduceTransparency != reduceTransparency;
}
