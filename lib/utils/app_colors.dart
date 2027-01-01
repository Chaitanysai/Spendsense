import 'package:flutter/material.dart';

import 'app_palette.dart';

/// Central read point for SpendSense design tokens (**Pocket Edition**, UI-009).
///
/// Mirrors the active [AppPalette] into mutable statics so widgets read the
/// active world cleanly.
///
/// * **Dark mode (all 6 palettes):** pure-black `#000000` AMOLED foundation,
///   neutral `#121212` / `#1C1C1E` / `#242426` surfaces, `#292929` dividers,
///   `#303033` subtle borders, `#FFFFFF` / `#A1A1AA` / `#71717A` text tiers.
///   ZERO hue-tinting of dark backgrounds, cards, or borders!
/// * **Financial semantics (palette-invariant):**
///   Dark: Income `#61D6A0`, Expense `#FF8993`, Warning `#FFD166`, Info `#82BDFF`.
///   Light: Income `#0B6B43`, Expense `#C42A48`, Warning `#9A6700`, Info `#1D5EC4`.
class AppColors {
  AppColors._();

  static AppPalette _palette = AppPalette.defaultPalette;

  static AppPalette get palette => _palette;

  /// Mirrors [next] into all static token fields before listeners rebuild.
  static void applyPalette(AppPalette next) {
    _palette = next;

    navyDeep = next.deep;
    brand = next.brand;
    brandBright = next.bright;
    azure = next.mid;
    cyan = next.accent;
    amber = next.warm;
    lime = next.limeAccent;

    background = next.background;
    surface = next.surface;
    surfaceMuted = next.surfaceMuted;
    borderLight = next.borderLight;

    // Neutral pure-black AMOLED foundation across EVERY palette — zero tinting.
    darkBackground = AppPalette.amoledBackground;
    darkSurface = AppPalette.amoledSurface;
    darkSurfaceAlt = AppPalette.amoledSurfaceAlt;
    darkSurfaceElevated = AppPalette.amoledSurfaceElevated;
    darkDivider = AppPalette.amoledDivider;
    borderDark = AppPalette.amoledBorder;

    brandGradient = next.brandGradient;
    heroGradient = next.heroGradient;
    balanceGradient = next.balanceGradient;
    actionGradient = next.actionGradient;
    filledBrand = next.filledBrand;
    electricGradient = next.electricGradient;
    amberGradient = next.amberGradient;
    gaugeGradient = next.gaugeGradient;
    chartPalette = next.chartPalette;
    successGradient = AppPalette.incomeGradient;

    final limeAccent = next.limeAccent;
    _limeInk = next.onLimeInk ??
        (_contrast(limeAccent, next.inkLight) >= 4.5
            ? next.inkLight
            : Colors.black);
  }

  static Color _limeInk = AppPalette.defaultPalette.inkLight;

  static const Color warning = Color(0xFFFFD166);
  static const Color lightWarning = AppPalette.lightWarning;
  static const Color darkWarning = AppPalette.darkWarning;

  static bool get isAmoledCanvas => true;

  static bool get isGlassPalette => _palette.glass;

  /// True for all six UI-009 Pocket Edition palettes (enables the cohesive
  /// hero + summary boxes + rounded quick tiles + staggered bill grid + 2-col
  /// category card layout uniformly across the whole app).
  static bool get isPastelPalette => _palette.isPastel;

  // ── Brand ramp ─────────────────────────────────────────────────────────────
  static Color navyDeep = AppPalette.defaultPalette.deep;
  static Color brand = AppPalette.defaultPalette.brand;
  static Color brandBright = AppPalette.defaultPalette.bright;
  static Color azure = AppPalette.defaultPalette.mid;
  static Color cyan = AppPalette.defaultPalette.accent;
  static Color lime = AppPalette.defaultPalette.limeAccent;
  static Color amber = AppPalette.defaultPalette.warm;

  // ── Palette-invariant financial semantics ──────────────────────────────────
  static const Color expenseRed = AppPalette.expenseRed;
  static const Color incomeGreen = AppPalette.incomeGreen;
  static const Color danger = AppPalette.danger;

  static Color incomeColor(BuildContext context) =>
      incomeColorFor(isDark(context));
  static Color incomeColorFor(bool dark) =>
      dark ? AppPalette.darkIncome : AppPalette.lightIncome;

  static Color expenseColor(BuildContext context) =>
      expenseColorFor(isDark(context));
  static Color expenseColorFor(bool dark) =>
      dark ? AppPalette.darkExpense : AppPalette.lightExpense;

  static Color warningColor(BuildContext context) =>
      warningColorFor(isDark(context));
  static Color warningColorFor(bool dark) =>
      dark ? AppPalette.darkWarning : AppPalette.lightWarning;

  static Color infoColor(BuildContext context) => infoColorFor(isDark(context));
  static Color infoColorFor(bool dark) =>
      dark ? AppPalette.darkInfo : AppPalette.lightInfo;

  // ── Gradients ──────────────────────────────────────────────────────────────
  static LinearGradient brandGradient = AppPalette.defaultPalette.brandGradient;
  static LinearGradient heroGradient = AppPalette.defaultPalette.heroGradient;
  static LinearGradient balanceGradient =
      AppPalette.defaultPalette.balanceGradient;
  static LinearGradient actionGradient =
      AppPalette.defaultPalette.actionGradient;
  static LinearGradient electricGradient =
      AppPalette.defaultPalette.electricGradient;
  static LinearGradient amberGradient = AppPalette.defaultPalette.amberGradient;
  static Color filledBrand = AppPalette.defaultPalette.filledBrand;
  static LinearGradient successGradient = AppPalette.incomeGradient;
  static LinearGradient gaugeGradient = AppPalette.defaultPalette.gaugeGradient;

  static const LinearGradient glassSheen = LinearGradient(
    colors: [Color(0x18FFFFFF), Color(0x00FFFFFF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static List<Color> chartPalette = AppPalette.defaultPalette.chartPalette;

  // ── Surfaces ───────────────────────────────────────────────────────────────
  static Color background = AppPalette.defaultPalette.background;
  static Color surface = AppPalette.defaultPalette.surface;
  static Color surfaceMuted = AppPalette.defaultPalette.surfaceMuted;
  static Color borderLight = AppPalette.defaultPalette.borderLight;

  static Color darkBackground = AppPalette.amoledBackground; // #000000
  static Color darkSurface = AppPalette.amoledSurface; // #121212
  static Color darkSurfaceAlt = AppPalette.amoledSurfaceAlt; // #1C1C1E
  static Color darkSurfaceElevated =
      AppPalette.amoledSurfaceElevated; // #242426
  static Color darkDivider = AppPalette.amoledDivider; // #292929
  static Color borderDark = AppPalette.amoledBorder; // #303033

  // ── Context-aware helpers ──────────────────────────────────────────────────
  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color scaffold(BuildContext context) =>
      isDark(context) ? darkBackground : background;

  static Color surfaceColor(BuildContext context) =>
      isDark(context) ? darkSurface : surface;

  static Color surfaceAlt(BuildContext context) =>
      isDark(context) ? darkSurfaceAlt : surfaceMuted;

  static Color surfaceElevated(BuildContext context) =>
      isDark(context) ? darkSurfaceElevated : surface;

  static Color panel(BuildContext context) =>
      isDark(context) ? darkSurfaceAlt : surfaceMuted;

  static Color divider(BuildContext context) =>
      isDark(context) ? darkDivider : borderLight;

  static Color textPrimary(BuildContext context) =>
      textPrimaryFor(isDark(context));

  static Color textSecondary(BuildContext context) =>
      textSecondaryFor(isDark(context));

  static Color textTertiary(BuildContext context) =>
      textTertiaryFor(isDark(context));

  static Color textDisabled(BuildContext context) =>
      textDisabledFor(isDark(context));

  static Color textPrimaryFor(bool isDark) =>
      isDark ? AppPalette.amoledTextPrimary : _palette.inkLight;

  static Color textSecondaryFor(bool isDark) => isDark
      ? AppPalette.amoledTextSecondary
      : Color.lerp(_palette.inkLight, Colors.white, 0.18) ??
          const Color(0xFF4B5563);

  /// Readable metadata tier (clears WCAG AA 4.5:1 on `#000000`, `#121212`,
  /// `#1C1C1E`, and light `#FFFFFF` / palette canvases & muted surfaces).
  static Color textTertiaryFor(bool isDark) => isDark
      ? AppPalette.amoledTextSecondary
      : Color.lerp(_palette.inkLight, Colors.white, 0.24) ??
          const Color(0xFF4B5563);

  /// Strictly for disabled controls/hints.
  static Color textDisabledFor(bool isDark) =>
      isDark ? AppPalette.amoledTextDisabled : const Color(0xFF737882);

  static Color border(BuildContext context) =>
      isDark(context) ? borderDark : borderLight;

  static Color borderDarkOrLight(bool isDark) =>
      isDark ? borderDark : borderLight;

  static Color shadow(BuildContext context) => isDark(context)
      ? Colors.black.withValues(alpha: 0.65)
      : _palette.inkLight.withValues(alpha: 0.08);

  /// Accessible brand colour for text/icons on the active canvas.
  static Color brandInk(BuildContext context) => brandInkFor(isDark(context));

  static Color brandInkFor(bool isDark) => isDark
      ? resolveInk(brandBright, darkSurfaceElevated, minContrast: 4.5)
      : resolveInk(filledBrand, background, minContrast: 4.5);

  static double brandWellAlpha(bool isDark) => isDark ? 0.16 : 0.14;

  static Color brandWellInk(BuildContext context) {
    final dark = isDark(context);
    final capsule = Color.alphaBlend(
      (dark ? brandBright : brand).withValues(alpha: brandWellAlpha(dark)),
      dark ? darkSurface : surface,
    );
    final preferred = dark ? brandBright : _palette.inkLight;
    return resolveInk(preferred, capsule, minContrast: 4.5);
  }

  static Color inkOn(Color tint, Color tinted, Color base) =>
      resolveInk(tint, Color.alphaBlend(tinted, base));

  static double contrastRatio(Color a, Color b) => _contrast(a, b);

  static Color resolveInk(
    Color preferred,
    Color background, {
    double minContrast = 4.5,
  }) {
    if (_contrast(preferred, background) >= minContrast) return preferred;
    final toward = _contrast(Colors.white, background) >=
            _contrast(Colors.black, background)
        ? Colors.white
        : Colors.black;
    final targetContrast = minContrast + 0.05;
    for (var t = 0.02; t <= 1.0; t += 0.02) {
      final candidate = Color.lerp(preferred, toward, t) ?? preferred;
      if (_contrast(candidate, background) >= targetContrast) return candidate;
    }
    return toward;
  }

  static double _contrast(Color a, Color b) {
    final l1 = a.computeLuminance();
    final l2 = b.computeLuminance();
    final hi = l1 > l2 ? l1 : l2;
    final lo = l1 > l2 ? l2 : l1;
    return (hi + 0.05) / (lo + 0.05);
  }

  static Color navSelected(BuildContext context) => brandInk(context);

  static Color onLime(BuildContext context) => _limeInk;

  static Color get onLimeInk => _limeInk;

  static Color deepFill(BuildContext context) => filledBrand;

  /// Hero surface gradient:
  /// * **Light mode:** active palette's authored hero surface (Coral `#FF9F8F`
  ///   on Pastel, Orange `#FF884D` on Orange + Milk, Blue `#2960C7` on Ocean
  ///   Blue, Indigo `#5558B8` on Midnight Indigo, Emerald `#13856B` on Emerald,
  ///   Graphite `#515761` on Graphite). Zero hardcoded forest green!
  /// * **Dark mode:** neutral `#121212` / `#1C1C1E` surface with selective
  ///   palette accent border/chips — NO bright pastel slab, NO full-card tint!
  static LinearGradient heroSurfaceGradient(BuildContext context) {
    if (isDark(context)) {
      return const LinearGradient(
        colors: [AppPalette.amoledSurface, AppPalette.amoledSurfaceAlt],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );
    }
    return _palette.balanceGradient;
  }

  /// Active palette accent colour safe against the dark or light hero.
  static Color heroAccent(BuildContext context) => isDark(context)
      ? resolveInk(brandBright, darkSurface)
      : _palette.resolvedLightHeroInk;

  // ── Glass recipe (restrained, pure-black safe) ─────────────────────────────
  static const double glassBlurSigma = 14;
  static const double glassFillAlpha = 0.88;
  static const double glassBorderAlpha = 0.12;
  static const double glassHighlightAlpha = 0.10;
  static const double navFillAlpha = 0.60;
  static const double navBlurSigma = 2.5;
  static const double sheetFillAlpha = 0.90;
  static const double navIdleAlpha = 1.0;
  static const Color switchTrackOff = Color(0xFFDAD7D2);

  static Color emptyStateSurfaceFor(bool dark) =>
      dark ? darkSurfaceAlt : palette.softTints[2 % palette.softTints.length];

  // Use a lighter rose on dark brand fills and deep red on coral and milk.
  static Color overrunBarFor(bool dark) {
    final surface = dark ? darkSurfaceAlt : palette.resolvedLightHeroFill;
    return resolveInk(
      dark || palette.resolvedLightHeroInk == Colors.white
          ? AppPalette.darkExpense
          : const Color(0xFFA11F39),
      surface,
      minContrast: 3,
    );
  }

  static bool isGlassCanvas(BuildContext context) =>
      isDark(context) && isGlassPalette;

  static Color glassFillFor(bool dark) => dark
      ? AppPalette.amoledSurface.withValues(alpha: glassFillAlpha)
      : surface.withValues(alpha: 0.96);

  static Color glassBorderFor(bool dark) =>
      dark ? AppPalette.amoledBorder : borderLight;

  static Color glassBase(bool dark) => Color.alphaBlend(
        glassFillFor(dark),
        dark ? darkBackground : background,
      );

  static List<BoxShadow> glassShadows(
    BuildContext context, {
    bool floating = false,
  }) =>
      [
        BoxShadow(
          color: isDark(context)
              ? Colors.black.withValues(alpha: floating ? 0.65 : 0.40)
              : const Color(0xFF141821)
                  .withValues(alpha: floating ? 0.09 : 0.04),
          blurRadius: floating ? 20 : 14,
          offset: Offset(0, floating ? 8 : 3),
        ),
        if (!isDark(context) && !floating)
          BoxShadow(
            color: const Color(0xFF141821).withValues(alpha: 0.02),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
      ];

  static Border? heroBorder(BuildContext context) {
    if (!isDark(context)) return null;
    return Border.all(color: AppPalette.amoledBorder);
  }

  static double heroGlowAlpha(BuildContext context) => 0.0;

  static Color glassFill(BuildContext context) => glassFillFor(isDark(context));

  static Color glassBorder(BuildContext context) =>
      glassBorderFor(isDark(context));

  // ── Overlays ───────────────────────────────────────────────────────────────
  static const Color scrim = Color(0x88000000);

  static Color overlaySurfaceFor(bool dark) =>
      dark ? AppPalette.amoledSurfaceElevated : surface;

  static Color overlaySurface(BuildContext context) =>
      overlaySurfaceFor(isDark(context));

  static BorderSide overlayEdgeFor(bool dark) =>
      dark ? const BorderSide(color: AppPalette.amoledBorder) : BorderSide.none;

  static Color glassSurface(BuildContext context) => glassBase(isDark(context));

  static BoxDecoration panelDecoration(
    BuildContext context, {
    required BorderRadiusGeometry borderRadius,
    bool shadow = true,
  }) =>
      BoxDecoration(
        color: surfaceColor(context),
        borderRadius: borderRadius,
        border: Border.all(color: border(context)),
        boxShadow: shadow ? glassShadows(context) : null,
      );

  static Color inkOnGradient(
    Gradient gradient, {
    double minContrast = 4.5,
  }) {
    double worst(Color ink) => gradient.colors
        .map((stop) => _contrast(ink, stop))
        .reduce((a, b) => a < b ? a : b);
    if (worst(Colors.white) >= minContrast) return Colors.white;
    return worst(Colors.black) > worst(Colors.white)
        ? Colors.black
        : Colors.white;
  }

  static Color onHero(BuildContext context, {double alpha = 1}) {
    final base = isDark(context)
        ? AppPalette.amoledTextPrimary
        : _palette.resolvedLightHeroInk;
    return alpha >= 1 ? base : base.withValues(alpha: alpha);
  }

  /// Switch "on" thumb: the accent ink, which clears >= 3:1 on both the card
  /// and its translucent track across all 6 palettes.
  static Color switchThumbOnFor(bool dark) => brandInkFor(dark);

  /// Switch "on" track: a translucent accent over the card it sits on.
  static Color switchTrackOnFor(bool dark) =>
      navAccentFor(dark).withValues(alpha: dark ? 0.30 : 0.28);

  /// Opaque track colour as painted over the card, for contrast checks.
  static Color switchTrackOnBackdropFor(bool dark) => Color.alphaBlend(
        switchTrackOnFor(dark),
        dark ? darkSurface : surface,
      );

  static Color onAccentHero(BuildContext context) =>
      inkOnGradient(accentHeroGradient(context));

  static Color get onDanger => resolveInk(Colors.white, danger);

  static Color get onBrand => resolveInk(Colors.white, brand);

  // ── Washes ─────────────────────────────────────────────────────────────────
  static double washAlphaFor(bool dark) => dark ? 0.16 : 0.14;

  static Color wash(BuildContext context, Color tone) =>
      tone.withValues(alpha: washAlphaFor(isDark(context)));

  static Color inkOnWash(BuildContext context, Color tone, {double? alpha}) =>
      inkOnWashFor(isDark(context), tone, alpha: alpha);

  static Color inkOnWashFor(bool dark, Color tone, {double? alpha}) => inkOn(
        tone,
        tone.withValues(alpha: alpha ?? washAlphaFor(dark)),
        dark ? darkSurfaceAlt : surface,
      );

  static Color heroChipFill(BuildContext context, {Gradient? gradient}) {
    if (isDark(context)) return AppPalette.amoledSurfaceElevated;
    final ink = gradient != null
        ? inkOnGradient(gradient)
        : _palette.resolvedLightHeroInk;
    return ink.computeLuminance() > 0.5
        ? Colors.black.withValues(alpha: 0.20)
        : Colors.white.withValues(alpha: 0.88);
  }

  static Color pillSelectedFillFor(bool dark) => dark
      ? Colors.white.withValues(alpha: 0.14)
      : _palette.softTints.first.withValues(alpha: 0.55);

  static LinearGradient accentHeroGradient(BuildContext context) {
    if (!isDark(context)) return actionGradient;
    return const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [AppPalette.amoledSurfaceAlt, AppPalette.amoledSurfaceElevated],
    );
  }

  static LinearGradient successHeroGradient(BuildContext context) {
    if (!isDark(context)) return successGradient;
    return const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [AppPalette.amoledSurfaceAlt, AppPalette.amoledSurfaceElevated],
    );
  }

  // ── Floating Add button ────────────────────────────────────────────────────
  static Color fabFillFor(bool dark) => dark
      ? resolveInk(brandBright, darkBackground)
      : _palette.resolvedLightHeroFill;

  static Color fabBackdropFor(bool dark) => fabFillFor(dark);

  static Color fabInkFor(bool dark) => resolveInk(
      dark ? Colors.black : _palette.resolvedLightHeroInk,
      fabBackdropFor(dark));

  // ── Analytics tokens ───────────────────────────────────────────────────────
  /// Compare periods using one series across palette changes. Selection
  /// is also indicated by the existing value marker and label.
  static Color comparisonBarFor(bool dark, {required bool selected}) {
    if (selected) {
      return dark ? AppPalette.darkWarning : const Color(0xFF995117);
    }
    return dark ? AppPalette.darkInfo : const Color(0xFF507BB7);
  }

  static Color chartGrid(BuildContext context) => isDark(context)
      ? Colors.white.withValues(alpha: 0.08)
      : Colors.black.withValues(alpha: 0.06);

  static Color chartLine(BuildContext context) =>
      isDark(context) ? brandBright : brandInk(context);

  static LinearGradient chartArea(BuildContext context) {
    final line = chartLine(context);
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        line.withValues(alpha: isDark(context) ? 0.26 : 0.20),
        line.withValues(alpha: 0.02),
      ],
    );
  }

  static Color categoryTrack(Color color, BuildContext context) =>
      color.withValues(alpha: isDark(context) ? 0.22 : 0.16);

  static Color skeletonBase(BuildContext context) =>
      isDark(context) ? AppPalette.amoledSurfaceAlt : _palette.surfaceMuted;

  static Color skeletonHighlight(BuildContext context) => isDark(context)
      ? AppPalette.amoledSurfaceElevated
      : Colors.white.withValues(alpha: 0.85);

  // ── Navigation capsule ─────────────────────────────────────────────────────
  static Color navAccentFor(bool dark) => dark ? brandBright : filledBrand;

  static Color navFillFor(bool dark) => dark
      ? AppPalette.amoledSurface.withValues(alpha: navFillAlpha)
      : surface.withValues(alpha: navFillAlpha);

  static Color navBackdropFor(bool dark) => Color.alphaBlend(
        navFillFor(dark),
        dark ? darkBackground : background,
      );

  static Color navSelectedFillFor(bool dark) {
    if (dark) {
      return Color.alphaBlend(
        brandBright.withValues(alpha: 0.20),
        AppPalette.amoledSurfaceAlt,
      );
    }
    return Color.alphaBlend(
      _palette.resolvedLightHeroFill.withValues(alpha: 0.40),
      surface,
    );
  }

  static Color navSelectedBackdropFor(bool dark) => Color.alphaBlend(
        navSelectedFillFor(dark),
        navBackdropFor(dark),
      );

  static Color navSelectedInkFor(bool dark) => dark
      ? resolveInk(brandBright, navSelectedBackdropFor(dark))
      : resolveInk(_palette.deep, navSelectedBackdropFor(dark));

  static Color navIdleInkFor(bool dark) =>
      textSecondaryFor(dark).withValues(alpha: navIdleAlpha);

  static Color navFill(BuildContext context) => navFillFor(isDark(context));
  static Color navSelectedFill(BuildContext context) =>
      navSelectedFillFor(isDark(context));
  static Color navSelectedInk(BuildContext context) =>
      navSelectedInkFor(isDark(context));
  static Color navIdleInk(BuildContext context) =>
      navIdleInkFor(isDark(context));

  static LinearGradient navPillGradient(BuildContext context) {
    final fill = navSelectedFill(context);
    return LinearGradient(colors: [fill, fill]);
  }

  static Color onNavPill(BuildContext context) => navSelectedInk(context);

  static AppTokens tokens(BuildContext context) =>
      AppTokens.forBrightness(isDark(context));
}

/// Role-based semantic view over the active [AppPalette] and brightness.
@immutable
class AppTokens {
  final Color background;
  final Color backgroundElevated;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceGlass;
  final Color surfaceGlassElevated;

  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;

  final Color iconPrimary;
  final Color iconSecondary;
  final Color iconDisabled;

  final Color accentPrimary;
  final Color accentSecondary;
  final Color accentContainer;
  final Color onAccent;
  final Color onAccentContainer;
  final Color selected;
  final Color focus;

  // Financial meaning is independent of the active brand.
  Color get income => success;
  Color get expense => error;
  Color get transfer => info;
  final Color refund;
  final Color incomeSurface;
  final Color expenseSurface;
  final Color incomeOnSurface;
  final Color expenseOnSurface;
  final Color success;
  final Color warning;
  final Color error;
  final Color info;

  final Color divider;
  final Color border;
  final Color scrim;

  const AppTokens._({
    required this.background,
    required this.backgroundElevated,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceGlass,
    required this.surfaceGlassElevated,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.iconPrimary,
    required this.iconSecondary,
    required this.iconDisabled,
    required this.accentPrimary,
    required this.accentSecondary,
    required this.accentContainer,
    required this.onAccent,
    required this.onAccentContainer,
    required this.selected,
    required this.focus,
    required this.refund,
    required this.incomeSurface,
    required this.expenseSurface,
    required this.incomeOnSurface,
    required this.expenseOnSurface,
    required this.success,
    required this.warning,
    required this.error,
    required this.info,
    required this.divider,
    required this.border,
    required this.scrim,
  });

  factory AppTokens.of(BuildContext context) =>
      AppTokens.forBrightness(AppColors.isDark(context));

  factory AppTokens.forBrightness(bool dark) {
    final canvas = dark ? AppColors.darkBackground : AppColors.background;
    final surface = dark ? AppColors.darkSurface : AppColors.surface;
    final raised = dark ? AppColors.darkSurfaceElevated : AppColors.surface;

    final accent = AppColors.brandInkFor(dark);
    final container = AppColors.navSelectedFillFor(dark);
    final secondary = AppColors.resolveInk(
      dark ? AppColors.cyan : AppColors.azure,
      AppColors.glassBase(dark),
    );
    final textMuted = AppColors.textTertiaryFor(dark);

    return AppTokens._(
      background: canvas,
      backgroundElevated: dark ? AppColors.darkSurface : AppColors.surfaceMuted,
      surface: surface,
      surfaceElevated: raised,
      surfaceGlass: AppColors.glassFillFor(dark),
      surfaceGlassElevated: dark
          ? AppColors.darkSurfaceElevated.withValues(alpha: 0.94)
          : AppColors.surface.withValues(alpha: 0.96),
      textPrimary: AppColors.textPrimaryFor(dark),
      textSecondary: AppColors.textSecondaryFor(dark),
      textMuted: textMuted,
      iconPrimary: AppColors.textPrimaryFor(dark),
      iconSecondary: AppColors.textSecondaryFor(dark),
      iconDisabled: AppColors.textDisabledFor(dark),
      accentPrimary: accent,
      accentSecondary: secondary,
      accentContainer: container,
      onAccent: AppColors.resolveInk(Colors.white, AppColors.filledBrand),
      onAccentContainer: AppColors.resolveInk(accent, container),
      selected: container,
      focus: AppPastel.focusRingFor(dark),
      refund: dark ? const Color(0xFFCCB4FF) : const Color(0xFF6941A5),
      incomeSurface: dark ? AppColors.darkSurfaceAlt : const Color(0xFFD6F4E6),
      expenseSurface: dark ? AppColors.darkSurfaceAlt : const Color(0xFFFFE0E5),
      incomeOnSurface: dark ? AppPalette.darkIncome : const Color(0xFF0B6440),
      expenseOnSurface: dark ? AppPalette.darkExpense : const Color(0xFFA11F39),
      success: AppColors.incomeColorFor(dark),
      warning: AppColors.warningColorFor(dark),
      error: AppColors.expenseColorFor(dark),
      info: AppColors.infoColorFor(dark),
      divider: dark ? AppColors.darkDivider : AppColors.borderLight,
      border: AppColors.borderDarkOrLight(dark),
      scrim: AppColors.scrim,
    );
  }

  Map<String, Color> toMap() => {
        'background': background,
        'backgroundElevated': backgroundElevated,
        'surface': surface,
        'surfaceElevated': surfaceElevated,
        'surfaceGlass': surfaceGlass,
        'surfaceGlassElevated': surfaceGlassElevated,
        'textPrimary': textPrimary,
        'textSecondary': textSecondary,
        'textMuted': textMuted,
        'iconPrimary': iconPrimary,
        'iconSecondary': iconSecondary,
        'iconDisabled': iconDisabled,
        'accentPrimary': accentPrimary,
        'accentSecondary': accentSecondary,
        'accentContainer': accentContainer,
        'onAccent': onAccent,
        'onAccentContainer': onAccentContainer,
        'selected': selected,
        'focus': focus,
        'income': income,
        'expense': expense,
        'transfer': transfer,
        'refund': refund,
        'incomeSurface': incomeSurface,
        'expenseSurface': expenseSurface,
        'incomeOnSurface': incomeOnSurface,
        'expenseOnSurface': expenseOnSurface,
        'success': success,
        'warning': warning,
        'error': error,
        'info': info,
        'divider': divider,
        'border': border,
        'scrim': scrim,
      };
}

/// Centralized **Pocket Edition** palette-aware token helpers (UI-009).
///
/// Replaces permanent forest-green styling from UI-006: every accent/surface
/// reads from the active [AppPalette] in light mode and stays on the neutral
/// pure-black AMOLED surface stack (`#000000` / `#121212` / `#1C1C1E` /
/// `#242426`) in dark mode, with financial semantics kept palette-invariant.
class AppPastel {
  AppPastel._();

  // Named Pastel base references (used by Pastel palette & semantic tokens)
  static const Color coralPrimary = Color(0xFFFF9F8F);
  static const Color mint = Color(0xFFBDEBD3);
  static const Color coral = Color(0xFFFFC9CD);
  static const Color rose = Color(0xFFFFB8C7);
  static const Color yellow = Color(0xFFFFE39A);
  static const Color sky = Color(0xFFC4E4FB);
  static const Color lilac = Color(0xFFDDD6FF);
  static const Color peach = Color(0xFFFFD4BB);
  static const Color aqua = Color(0xFFB9EEF0);
  static const Color softGrey = Color(0xFFDBE5EA);

  // Backward-compatible semantic alias — dynamically points to active palette's
  // accent fill instead of hardcoded forest green.
  static Color get forestGreen => AppColors.filledBrand;
  static Color get forestGreenDeep => AppColors.navyDeep;

  // Base light/dark neutral surfaces & ink
  static const Color lightBg = Color(0xFFF8F7F5);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color ink = Color(0xFF202126);
  static const Color inkSecondary = Color(0xFF454852);
  static const Color inkTertiary = Color(0xFF565A66);
  static const Color inkDisabled = Color(0xFF737882);

  static const Color darkBg = AppPalette.amoledBackground; // #000000
  static const Color darkSurface = AppPalette.amoledSurface; // #121212
  static const Color darkSurfaceAlt = AppPalette.amoledSurfaceAlt; // #1C1C1E
  static const Color darkInk = AppPalette.amoledTextPrimary; // #FFFFFF
  static const Color darkInkSecondary = AppPalette.amoledTextSecondary;
  static const Color darkInkTertiary = AppPalette.amoledTextSecondary;
  static const Color darkInkDisabled = AppPalette.amoledTextDisabled;

  // Accents
  static const Color budgetTrack = Color(0xFFFF8993);
  static const Color chartBar = Color(0xFF9AC5F4);
  static const Color chartBarSelected = Color(0xFFFFD166);
  static const Color focusRingLight = Color(0xFF4B5BD7);
  static const Color focusRingDark = Color(0xFF82BDFF);

  static const Color pillFill = Color(0xFFFFFFFF);
  static const Color pillInk = Color(0xFF202126);

  // Palette-invariant semantic inks
  static const Color positiveInk = AppPalette.lightIncome; // #0B6B43
  static const Color negativeInk = AppPalette.lightExpense; // #C42A48
  static const Color neutralDeltaBg = Color(0xFFECEAE6);

  /// Active palette's soft quick-action tile fills (light mode).
  static List<Color> get quickActionTints => AppColors.palette.softTints;

  /// Active palette's staggered upcoming bill tile fills (light mode).
  static List<Color> get billTints => AppColors.palette.softTints;

  static Color focusRingFor(bool dark) => dark ? focusRingDark : focusRingLight;

  static Color focusRing(BuildContext context) =>
      focusRingFor(AppColors.isDark(context));

  /// High-contrast foreground ink for text/icons placed directly on [surface].
  static Color inkOn(Color surface) =>
      AppColors.resolveInk(AppColors.palette.inkLight, surface);

  /// Distinct chart series colours (separable on both light and `#121212` dark).
  static const Map<String, Color> chartColors = {
    'Transfer': Color(0xFF56B894),
    'Cash': Color(0xFF61D6A0),
    'Income': Color(0xFF34A876),
    'Shopping': Color(0xFF8B7AEF),
    'Food': Color(0xFFF2B63D),
    'Fuel': Color(0xFF3BB7C4),
    'Travel': Color(0xFF5797E6),
    'Bills': Color(0xFF4B89DC),
    'Utilities': Color(0xFF62A4F0),
    'UPI': Color(0xFF6C96E8),
    'Entertainment': Color(0xFFF28B5B),
    'Health': Color(0xFFE96E85),
    'Investment': Color(0xFF2D9B7E),
    'Other': Color(0xFF8696A5),
    'Others': Color(0xFF8696A5),
  };

  static const List<Color> instrumentSeries = [
    Color(0xFF5558B8),
    Color(0xFFFF884D),
    Color(0xFF3978E8),
    Color(0xFF13856B),
    Color(0xFF8B7AEF),
    Color(0xFFF2B63D),
    Color(0xFFE96E85),
  ];

  /// Light-mode pastel card surface for a category (follows active palette's
  /// hue family when non-Pastel, or canonical Pastel mapping on Pastel).
  static Color categorySurface(String category) {
    final p = AppColors.palette;
    if (p.id != 'pastel') {
      final t = p.softTints;
      final idx = switch (category) {
        'Food' => 0,
        'Transfer' || 'Cash' || 'Income' || 'Investment' => 1,
        'Shopping' => 2,
        'Entertainment' => 3,
        'Bills' || 'Utilities' || 'UPI' => 4,
        'Fuel' || 'Travel' || 'Health' => 5,
        _ => 0,
      };
      return t[idx % t.length];
    }
    return switch (category) {
      'Transfer' || 'Cash' || 'Income' || 'Investment' => mint,
      'Shopping' => lilac,
      'Food' => yellow,
      'Fuel' || 'Travel' => aqua,
      'Bills' || 'Utilities' || 'UPI' => sky,
      'Entertainment' => peach,
      'Health' => rose,
      _ => softGrey,
    };
  }

  /// Dark-mode neutral tile (`#1C1C1E`) with tinted icon well (`16%` accent).
  static Color categoryDarkWell(String category) => Color.alphaBlend(
        categoryChartColor(category).withValues(alpha: 0.18),
        AppPalette.amoledSurfaceAlt,
      );

  static Color categoryChartColor(String category) =>
      chartColors[category] ?? const Color(0xFF8696A5);

  /// Switch track colour per semantic settings domain (light mode).
  static Color switchTintFor(String domain) => switch (domain) {
        'appearance' => lilac,
        'privacy' => yellow,
        'sync' => mint,
        'notifications' => peach,
        'accessibility' => sky,
        'ai' => aqua,
        _ => AppColors.palette.accent,
      };
}
