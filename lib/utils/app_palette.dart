import 'package:flutter/material.dart';

/// An immutable, curated colour scheme for **SpendSense — Pocket Edition** (UI-009).
///
/// SpendSense ships **exactly six** visible palettes in owner-approved order:
/// 1. [pastel] (default for new installs & appearance resets)
/// 2. [orangeMilk]
/// 3. [oceanBlue]
/// 4. [midnightIndigoVanilla] (label: `Midnight Indigo`)
/// 5. [emerald]
/// 6. [graphite]
///
/// All six palettes share a **true pure-black AMOLED dark foundation**
/// (`#000000` canvas, `#121212` primary surface, `#1C1C1E` secondary surface,
/// `#242426` elevated surface, `#292929` divider, `#303033` subtle border,
/// `#FFFFFF` / `#A1A1AA` / `#71717A` text tiers). Palette colours appear
/// selectively as accents in dark mode — never tinting entire dark pages.
///
/// Historical retired palette IDs are deterministically mapped via
/// [legacyMigrations] inside [byId], preserving user choices without database
/// migrations or enum-index fragility.
@immutable
class AppPalette {
  final String id;
  final String label;

  // Brand & accent ramp
  final Color deep;
  final Color brand;
  final Color bright;
  final Color mid;
  final Color accent;
  final Color warm;
  final Color? lime;

  // Light-mode foundation
  final Color background;
  final Color surface;
  final Color surfaceMuted;
  final Color borderLight;
  final Color inkLight;

  // Dark-mode foundation (always neutral pure-black AMOLED across all 6)
  final Color darkBackground;
  final Color darkSurface;
  final Color darkSurfaceAlt;
  final Color darkSurfaceElevated;
  final Color borderDark;
  final Color dividerDark;

  /// Soft coordinated accent fills for light-mode cards (quick actions, bills,
  /// summary highlights, category tiles). In dark mode, tiles stay neutral
  /// `#1C1C1E` and use these hues strictly as low-opacity icon wells / accents.
  final List<Color> softTints;

  /// Optional explicit hero fill for light mode (when null, derived from
  /// [brand] / [mid] → [deep]). Dark mode heroes stay neutral `#121212` with
  /// selective palette accents.
  final Color? lightHeroFill;
  final Color? lightHeroInk;

  /// Enables restrained Liquid Glass chrome on the floating navigation bar and
  /// modal sheets (dropped automatically under reduced transparency / high
  /// contrast).
  final bool glass;

  /// Selects the Pocket Edition colourful card composition in light mode
  /// (hero + paired summary boxes, rounded action tiles, staggered bill grid,
  /// 2-col category grid). Enabled across all six UI-009 palettes so every
  /// palette delivers the same unified, cohesive SpendSense design.
  final bool isPastel;

  /// Explicit ink for text/icons drawn on [limeAccent] when needed.
  final Color? onLimeInk;

  const AppPalette({
    required this.id,
    required this.label,
    required this.deep,
    required this.brand,
    required this.bright,
    required this.mid,
    required this.accent,
    required this.warm,
    this.lime,
    required this.background,
    required this.surface,
    required this.surfaceMuted,
    required this.borderLight,
    required this.inkLight,
    this.darkBackground = amoledBackground,
    this.darkSurface = amoledSurface,
    this.darkSurfaceAlt = amoledSurfaceAlt,
    this.darkSurfaceElevated = amoledSurfaceElevated,
    this.borderDark = amoledBorder,
    this.dividerDark = amoledDivider,
    required this.softTints,
    this.lightHeroFill,
    this.lightHeroInk,
    this.glass = true,
    this.isPastel = true,
    this.onLimeInk,
  });

  // ── Shared true AMOLED dark foundation ──────────────────────────────────────
  static const Color amoledBackground = Color(0xFF000000);
  static const Color amoledSurface = Color(0xFF121212);
  static const Color amoledSurfaceAlt = Color(0xFF1C1C1E);
  static const Color amoledSurfaceElevated = Color(0xFF242426);
  static const Color amoledDivider = Color(0xFF292929);
  static const Color amoledBorder = Color(0xFF303033);
  static const Color amoledTextPrimary = Color(0xFFFFFFFF);
  static const Color amoledTextSecondary = Color(0xFFA1A1AA);
  static const Color amoledTextDisabled = Color(0xFF71717A);

  // ── Palette-invariant financial semantic colours ────────────────────────────
  // Dark mode (high legibility on #000000 / #121212 / #1C1C1E)
  static const Color darkIncome = Color(0xFF61D6A0);
  static const Color darkExpense = Color(0xFFFF8993);
  static const Color darkWarning = Color(0xFFFFD166);
  static const Color darkInfo = Color(0xFF82BDFF);

  // Light mode (AA-safe on #FFFFFF and soft light surfaces)
  static const Color lightIncome = Color(0xFF0B6B43);
  static const Color lightExpense = Color(0xFFC42A48);
  static const Color lightWarning = Color(0xFF9A6700);
  static const Color lightInfo = Color(0xFF1D5EC4);

  // Backward-compatible semantic aliases
  static const Color expenseRed = Color(0xFFE14B68);
  static const Color incomeGreen = Color(0xFF12B76A);
  static const Color danger = Color(0xFFDC2626);

  // ── Derived helpers ─────────────────────────────────────────────────────────

  Color get limeAccent => lime ?? accent;

  bool get isAmoled => darkBackground == amoledBackground;

  /// Effective hero background colour in light mode.
  Color get resolvedLightHeroFill => lightHeroFill ?? balanceTop;

  /// Effective hero foreground ink in light mode (always >= 4.5:1).
  Color get resolvedLightHeroInk {
    if (lightHeroInk != null) return lightHeroInk!;
    return _contrast(Colors.white, resolvedLightHeroFill) >= 4.5
        ? Colors.white
        : inkLight;
  }

  /// Lightest stop of [balanceGradient] darkened toward [deep] until white
  /// text clears 4.5:1.
  Color get balanceTop {
    if (_contrastWithWhite(mid) >= 4.5) return mid;
    for (var t = 0.05; t <= 1.0; t += 0.05) {
      final candidate = Color.lerp(mid, deep, t) ?? mid;
      if (_contrastWithWhite(candidate) >= 4.5) return candidate;
    }
    return deep;
  }

  LinearGradient get balanceGradient {
    final top = resolvedLightHeroFill;
    if (lightHeroFill != null) {
      return LinearGradient(
        colors: [top, top],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );
    }
    return LinearGradient(
      colors: [
        top,
        Color.lerp(top, deep, 0.45) ?? deep,
        deep,
      ],
      stops: const [0.0, 0.55, 1.0],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );
  }

  static const LinearGradient incomeGradient = LinearGradient(
    colors: [Color(0xFF0B6B43), Color(0xFF0F7A4A)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  LinearGradient get brandGradient => LinearGradient(
        colors: [brand, mid, deep],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: const [0.0, 0.52, 1.0],
      );

  LinearGradient get heroGradient => balanceGradient;

  LinearGradient get actionGradient => LinearGradient(
        colors: [actionTop, deep],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  LinearGradient get electricGradient => LinearGradient(
        colors: [bright, mid],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  /// Solid filled button colour guaranteed to hold white text at >= 4.5:1.
  Color get filledBrand {
    if (_contrastWithWhite(brand) >= 4.5) return brand;
    for (var t = 0.05; t <= 1.0; t += 0.05) {
      final candidate = Color.lerp(brand, deep, t) ?? brand;
      if (_contrastWithWhite(candidate) >= 4.5) return candidate;
    }
    return deep;
  }

  Color get actionTop {
    if (_contrastWithWhite(mid) >= 4.5) return mid;
    for (var t = 0.05; t <= 1.0; t += 0.05) {
      final candidate = Color.lerp(mid, deep, t) ?? mid;
      if (_contrastWithWhite(candidate) >= 4.5) return candidate;
    }
    return deep;
  }

  LinearGradient get amberGradient => LinearGradient(
        colors: [Color.lerp(warm, Colors.white, 0.35)!, warm],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  LinearGradient get gaugeGradient => LinearGradient(
        colors: [brand, accent],
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
      );

  List<Color> get chartPalette => [
        brand,
        bright,
        warm,
        accent,
        lightInfo,
        lightIncome,
        lightExpense,
      ];

  static double _contrastWithWhite(Color color) => _contrast(Colors.white, color);

  static double _contrast(Color a, Color b) {
    final l1 = a.computeLuminance();
    final l2 = b.computeLuminance();
    final hi = l1 > l2 ? l1 : l2;
    final lo = l1 > l2 ? l2 : l1;
    return (hi + 0.05) / (lo + 0.05);
  }

  // ── The Six Approved Pocket Edition Palettes (exact order) ──────────────────

  /// 1. **Pastel** (DEFAULT) — colourful, airy, refined, NO dominant forest green.
  static const pastel = AppPalette(
    id: 'pastel',
    label: 'Pastel',
    deep: Color(0xFF8C3B31),
    brand: Color(0xFFFF9F8F),
    bright: Color(0xFFFF9F8F),
    mid: Color(0xFFC24D3C),
    accent: Color(0xFFDDD6FF),
    warm: Color(0xFFFFE39A),
    lime: Color(0xFFBDEBD3),
    background: Color(0xFFF8F7F5),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFEFEDE9),
    borderLight: Color(0xFFE4E1DC),
    inkLight: Color(0xFF202126),
    softTints: [
      Color(0xFFFFE39A), // Butter Yellow
      Color(0xFFBDEBD3), // Mint
      Color(0xFFDDD6FF), // Lavender
      Color(0xFFFFD4BB), // Soft Peach
      Color(0xFFC4E4FB), // Sky
      Color(0xFFFFB8C7), // Rose
    ],
    lightHeroFill: Color(0xFFFF9F8F), // Coral hero — zero forest green!
    lightHeroInk: Color(0xFF202126), // 8.7:1 contrast on #FF9F8F
    onLimeInk: Color(0xFF202126),
  );

  /// 2. **Orange + Milk** — warm, sunny, distinctive favourite (ID retained).
  static const orangeMilk = AppPalette(
    id: 'orange_milk',
    label: 'Orange + Milk',
    deep: Color(0xFF6B2809),
    brand: Color(0xFFFF884D),
    bright: Color(0xFFFFA573),
    mid: Color(0xFFB84312),
    accent: Color(0xFFA8DFEA),
    warm: Color(0xFFFFC5A3),
    lime: Color(0xFFA8DFEA),
    background: Color(0xFFFFF9ED),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFFFF0D8),
    borderLight: Color(0xFFEDE0CC),
    inkLight: Color(0xFF382A23),
    softTints: [
      Color(0xFFFFC5A3), // Soft Peach
      Color(0xFFFFF0D8), // Warm Cream
      Color(0xFFA8DFEA), // Powder Blue
      Color(0xFFFFE1C8), // Light Apricot
      Color(0xFFD5F0F5), // Pale Sky
      Color(0xFFFFD0BD), // Blush Peach
    ],
    lightHeroFill: Color(0xFFFF884D),
    lightHeroInk: Color(0xFF261710), // 7.1:1 contrast on #FF884D
    onLimeInk: Color(0xFF382A23),
  );

  /// 3. **Ocean Blue** — clean, trustworthy, corporate (ID retained).
  static const oceanBlue = AppPalette(
    id: 'ocean_blue',
    label: 'Ocean Blue',
    deep: Color(0xFF15346E),
    brand: Color(0xFF3978E8),
    bright: Color(0xFF70A8FF),
    mid: Color(0xFF2960C7),
    accent: Color(0xFFA8D8FF),
    warm: Color(0xFFBCEBF4),
    lime: Color(0xFFA8D8FF),
    background: Color(0xFFF5F8FC),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFE6F0FF),
    borderLight: Color(0xFFD5E2F2),
    inkLight: Color(0xFF15263F),
    softTints: [
      Color(0xFFE6F0FF), // Pale Blue
      Color(0xFFBCEBF4), // Soft Cyan
      Color(0xFFA8D8FF), // Secondary Sky
      Color(0xFFDBE8FF), // Mist Blue
      Color(0xFFD0F0F7), // Ice Cyan
      Color(0xFFE2E6FF), // Periwinkle Mist
    ],
    lightHeroFill: Color(0xFF2960C7), // Derived AA-safe blue for white ink (5.9:1)
    lightHeroInk: Color(0xFFFFFFFF),
    onLimeInk: Color(0xFF15263F),
  );

  /// 4. **Midnight Indigo** — elegant, sophisticated (retains historical ID
  /// `midnight_indigo_vanilla`).
  static const midnightIndigoVanilla = AppPalette(
    id: 'midnight_indigo_vanilla',
    label: 'Midnight Indigo',
    deep: Color(0xFF232442),
    brand: Color(0xFF5558B8),
    bright: Color(0xFF9B9EFF),
    mid: Color(0xFF474A9E),
    accent: Color(0xFFCBCBFF),
    warm: Color(0xFFF5E7B8),
    lime: Color(0xFFF5E7B8),
    background: Color(0xFFF7F7FC),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFDDD8FA),
    borderLight: Color(0xFFDAD8EC),
    inkLight: Color(0xFF232442),
    softTints: [
      Color(0xFFDDD8FA), // Soft Violet
      Color(0xFFF5E7B8), // Vanilla
      Color(0xFFCBCBFF), // Secondary Lavender
      Color(0xFFE4E6FF), // Pale Indigo
      Color(0xFFC4E4FB), // Soft Sky
      Color(0xFFEDE0F5), // Mist Lilac
    ],
    lightHeroFill: Color(0xFF5558B8), // 6.0:1 contrast with white ink
    lightHeroInk: Color(0xFFFFFFFF),
    onLimeInk: Color(0xFF232442),
  );

  /// 5. **Emerald** — classic financial styling with restrained green (ID retained).
  static const emerald = AppPalette(
    id: 'emerald',
    label: 'Emerald',
    deep: Color(0xFF0B4F40),
    brand: Color(0xFF13856B),
    bright: Color(0xFF4CD1A4),
    mid: Color(0xFF0F6F59),
    accent: Color(0xFFA7E8CE),
    warm: Color(0xFFF5D891),
    lime: Color(0xFFA7E8CE),
    background: Color(0xFFF4F8F6),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFD6F0E3),
    borderLight: Color(0xFFD0E3D9),
    inkLight: Color(0xFF142E25),
    softTints: [
      Color(0xFFD6F0E3), // Soft Sage
      Color(0xFFF5D891), // Warm Gold
      Color(0xFFA7E8CE), // Secondary Mint
      Color(0xFFCAEBE6), // Pale Aqua
      Color(0xFFE3F0D9), // Soft Moss
      Color(0xFFDBE8EE), // Cool Mist
    ],
    lightHeroFill: Color(0xFF13856B), // 4.65:1 contrast with white ink
    lightHeroInk: Color(0xFFFFFFFF),
    onLimeInk: Color(0xFF142E25),
  );

  /// 6. **Graphite** — minimal, understated, professional (new ID).
  static const graphite = AppPalette(
    id: 'graphite',
    label: 'Graphite',
    deep: Color(0xFF1F2329),
    brand: Color(0xFF515761),
    bright: Color(0xFFAFC5DA),
    mid: Color(0xFF434851),
    accent: Color(0xFFCDD2DA),
    warm: Color(0xFFAFC5DA),
    lime: Color(0xFFCDD2DA),
    background: Color(0xFFF6F7F8),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFE5E7EB),
    borderLight: Color(0xFFD7DBE0),
    inkLight: Color(0xFF17191D),
    softTints: [
      Color(0xFFE5E7EB), // Soft Grey
      Color(0xFFAFC5DA), // Muted Blue
      Color(0xFFCDD2DA), // Secondary Silver
      Color(0xFFECEEF1), // Pale Slate
      Color(0xFFD8E1EA), // Steel Mist
      Color(0xFFE2E4E8), // Cool Fog
    ],
    lightHeroFill: Color(0xFF515761), // 7.2:1 contrast with white ink
    lightHeroInk: Color(0xFFFFFFFF),
    onLimeInk: Color(0xFF17191D),
  );

  /// Default palette for new installations, invalid IDs, and Reset to default.
  static const AppPalette defaultPalette = pastel;

  /// Exactly six visible palettes in the owner-approved order.
  static const List<AppPalette> all = [
    pastel,
    orangeMilk,
    oceanBlue,
    midnightIndigoVanilla,
    emerald,
    graphite,
  ];

  /// Complete compatibility mapping for all 15 retired historical palette IDs
  /// (deterministic, idempotent, never dependent on enum order).
  static const Map<String, String> legacyMigrations = {
    'premium_blue': 'ocean_blue',
    'royal_blue_cream': 'ocean_blue',
    'paper': 'graphite',
    'deep_navy': 'midnight_indigo_vanilla',
    'royal_purple': 'midnight_indigo_vanilla',
    'plum_blush': 'pastel',
    'plum_milk': 'orange_milk',
    'soft_pastel_teal': 'emerald',
    'midnight': 'emerald',
    'forest_green': 'emerald',
    'teal': 'emerald',
    'warm_amber': 'orange_milk',
    'wine_sand': 'orange_milk',
    'rose': 'pastel',
    'cherry_alabaster': 'pastel',
  };

  /// Canonical palette ID after applying [legacyMigrations] (returns
  /// `defaultPalette.id` when null or unrecognized).
  static String migrateId(String? storedId) {
    if (storedId == null || storedId.trim().isEmpty) return defaultPalette.id;
    final trimmed = storedId.trim();
    for (final p in all) {
      if (p.id == trimmed) return p.id;
    }
    return legacyMigrations[trimmed] ?? defaultPalette.id;
  }

  /// Resolves a stored ID (including retired historical IDs) to one of the
  /// six approved palettes. Unknown / null / invalid IDs fall back to [pastel].
  static AppPalette byId(String? id) {
    final target = migrateId(id);
    return all.firstWhere(
      (p) => p.id == target,
      orElse: () => defaultPalette,
    );
  }
}
