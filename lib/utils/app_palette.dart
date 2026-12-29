import 'package:flutter/material.dart';

/// An immutable, curated colour scheme for SpendSense.
///
/// SpendSense ships several palettes rather than a single hard-coded brand ramp,
/// so each one carries the complete set of values the UI reads: the brand ramp,
/// the light-mode surfaces, the dark-mode surfaces and the gradients derived
/// from them. [AppColors] mirrors the active palette into its own static
/// fields, which is why widgets can keep reading `AppColors.brand` and friends
/// without threading a palette through every call site.
///
/// Money semantics are deliberately **not** per-palette. `expenseRed`,
/// `incomeGreen` and `danger` stay constant in every palette so that "red means
/// money out" never changes meaning when a user picks a different theme.
@immutable
class AppPalette {
  final String id;
  final String label;

  // Brand ramp
  final Color deep; // deepest stop, gradient end
  final Color brand; // primary
  final Color bright; // electric / highlight
  final Color mid; // CTA / gradient mid stop
  final Color accent; // selective highlight
  final Color warm; // warm accent for money & salary cues

  /// Optional accent reserved for a single high-energy highlight (the lime in
  /// the green identity). Falls back to [accent] so other palettes are
  /// unaffected when the field is omitted.
  final Color? lime;

  // ── Derived tokens ────────────────────────────────────────────────────────

  /// The one deliberately loud highlight in the palette. Used sparingly: the
  /// balance pill, the selected marker and small positive cues.
  Color get limeAccent => lime ?? accent;

  /// True when the palette's dark canvas is pure black. AMOLED palettes skip
  /// broad glows and tinted washes so the canvas stays genuinely black.
  bool get isAmoled => darkBackground == amoledBackground;

  // ── Shared AMOLED foundation ──────────────────────────────────────────────
  // The legacy identities share one neutral black dark canvas. The 2026
  // premium set deliberately tints its dark canvas and glass surfaces; both
  // kinds use the same money semantics and text tokens.
  static const Color amoledBackground = Color(0xFF000000);
  static const Color amoledSurface = Color(0xFF121212);
  static const Color amoledSurfaceAlt = Color(0xFF1A1A1A);
  static const Color amoledBorder = Color(0xFF2E2E2E);

  /// The balance-card treatment: the primary green into the deep canopy.
  ///
  /// White text sits on this surface, so the lightest stop is *derived* rather
  /// than taken raw from [mid]. Some palettes legitimately ship a bright mid
  /// stop (Ocean Blue's is ~2.8:1 against white); darkening toward [deep] until
  /// the stop clears 4.5:1 keeps every palette legible without changing the
  /// brand ramp the charts and icons read.
  LinearGradient get balanceGradient => LinearGradient(
        colors: [
          balanceTop,
          Color.lerp(balanceTop, deep, 0.48) ?? deep,
          deep,
        ],
        stops: const [0.0, 0.52, 1.0],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  /// The lightest stop of [balanceGradient]: [mid] darkened toward [deep] until
  /// white text on it reaches the 4.5:1 AA threshold.
  Color get balanceTop {
    if (_contrastWithWhite(mid) >= 4.5) return mid;
    for (var t = 0.1; t <= 1.0; t += 0.1) {
      final candidate = Color.lerp(mid, deep, t) ?? mid;
      if (_contrastWithWhite(candidate) >= 4.5) return candidate;
    }
    return deep;
  }

  /// WCAG relative-luminance contrast against white. Kept private to the
  /// palette so the derived stop can be computed where it is defined.
  static double _contrastWithWhite(Color color) {
    final l = color.computeLuminance();
    return 1.05 / (l + 0.05);
  }

  /// Gradient used by the income surfaces. Both stops are deep enough that a
  /// white label clears AA, unlike a bright mint ramp.
  static const LinearGradient incomeGradient = LinearGradient(
    colors: [Color(0xFF0B6B43), Color(0xFF0F7A4A)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // Light-mode surfaces
  final Color background;
  final Color surface;
  final Color surfaceMuted;
  final Color borderLight;

  // Dark-mode surfaces
  final Color darkBackground;
  final Color darkSurface;
  final Color darkSurfaceAlt;
  final Color borderDark;

  /// Dark-mode cards are translucent navy glass with blue-lit hero cards. The
  /// canvas behind them is still [darkBackground], which must stay pure black;
  /// this flag changes only how cards, heroes, borders and overlays look.
  final bool glass;

  /// True for the SpendSense Pastel × Liquid identity (UI-006). Selects
  /// colorful solid pastel cards, forest-green hero surfaces, white pills and
  /// mint navigation selection while preserving all 19 Liquid palettes.
  final bool isPastel;

  /// Explicit ink for text/icons drawn on [limeAccent].
  ///
  /// Most palettes have a *light* highlight, so dark ink is correct. A palette
  /// with a saturated highlight (Paper's ultramarine) needs white instead. When
  /// null the contrast-aware resolver picks the deep stop or black.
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
    required this.darkBackground,
    required this.darkSurface,
    required this.darkSurfaceAlt,
    required this.borderDark,
    this.glass = false,
    this.isPastel = false,
    this.onLimeInk,
  });

  // ── Gradients derived from the ramp ─────────────────────────────────────────

  /// Rich hero gradient used on balance cards, CTAs and the app logo.
  LinearGradient get brandGradient => LinearGradient(
        colors: [brand, mid, deep],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: const [0.0, 0.52, 1.0],
      );

  /// Alias with an explicit, semantic name for the hero treatment.
  LinearGradient get heroGradient => brandGradient;

  /// Fill for primary actions. Runs from the palette's mid stop into the deep
  /// stop so a white label keeps a comfortable contrast on every palette.
  LinearGradient get actionGradient => LinearGradient(
        colors: [actionTop, deep],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  /// Cool electric gradient for secondary highlights and small chips.
  LinearGradient get electricGradient => LinearGradient(
        colors: [bright, mid],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  /// White text on a solid brand fill must clear 4.5:1. Most palettes
  /// already do; for the two shapes whose [brand] was under the bar this
  /// darkens toward [deep] just enough to pass while keeping hue. Palettes
  /// that already clear stay unchanged.
  Color get filledBrand {
    if (_contrastWithWhite(brand) >= 4.5) return brand;
    for (var t = 0.05; t <= 1.0; t += 0.05) {
      final candidate = Color.lerp(brand, deep, t) ?? brand;
      if (_contrastWithWhite(candidate) >= 4.5) return candidate;
    }
    return deep;
  }

  /// Lightest stop of [actionGradient] — [mid] darkened toward [deep] until
  /// white text on it reaches 4.5:1. Palettes whose mid already clears (e.g.
  /// Emerald, Midnight) keep mid unchanged.
  Color get actionTop {
    if (_contrastWithWhite(mid) >= 4.5) return mid;
    for (var t = 0.1; t <= 1.0; t += 0.1) {
      final candidate = Color.lerp(mid, deep, t) ?? mid;
      if (_contrastWithWhite(candidate) >= 4.5) return candidate;
    }
    return deep;
  }

  /// Warm accent gradient for small highlights.
  LinearGradient get amberGradient => LinearGradient(
        colors: [Color.lerp(warm, Colors.white, 0.35)!, warm],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  /// Budget gauge arc.
  LinearGradient get gaugeGradient => LinearGradient(
        colors: [brand, accent],
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
      );

  /// Categorical palette for charts and bubbles. Hues are spaced around the
  /// wheel rather than staying in the brand ramp so adjacent slices stay
  /// separable for colour-blind viewers.
  List<Color> get chartPalette => [
        bright,
        accent,
        mid,
        incomeGreen,
        warm,
        expenseRed,
        Color.lerp(mid, expenseRed, 0.45)!,
      ];

  // ── Palette-invariant money semantics ───────────────────────────────────────
  // Declared here (rather than read from AppColors) so a palette can reference
  // them without a circular import. They are identical in every palette: red
  // must always mean money out.
  static const Color expenseRed = Color(0xFFF0577B);
  static const Color incomeGreen = Color(0xFF12B76A);
  static const Color danger = Color(0xFFDC2626);

  /// Green fintech identity: primary green, deep canopy, one lime highlight on
  /// a true-black AMOLED dark canvas.
  ///
  /// `mid` sits at ~5.2:1 against white so it can back a white label as the
  /// lightest stop of the balance gradient; `bright` is the lighter ink stop
  /// used on dark surfaces.
  static const emerald = AppPalette(
    id: 'emerald',
    label: 'Emerald',
    deep: Color(0xFF0B3B2C),
    brand: Color(0xFF12A150),
    bright: Color(0xFF35C97A),
    mid: Color(0xFF0E7A42),
    accent: Color(0xFFC6F432),
    lime: Color(0xFFC6F432),
    warm: Color(0xFFF0B429),
    background: Color(0xFFF7F9F8),
    surface: Colors.white,
    surfaceMuted: Color(0xFFEEF3F0),
    borderLight: Color(0xFFE1EAE5),
    darkBackground: amoledBackground,
    darkSurface: amoledSurface,
    darkSurfaceAlt: amoledSurfaceAlt,
    borderDark: amoledBorder,
  );

  /// The previous default: the navy → electric-blue → cyan ramp, kept as a
  /// selectable palette so existing users can stay on it.
  static const oceanBlue = AppPalette(
    id: 'ocean_blue',
    label: 'Ocean Blue',
    deep: Color(0xFF071638),
    brand: Color(0xFF1B44C8),
    bright: Color(0xFF2F6BFF),
    mid: Color(0xFF4C9BFF),
    accent: Color(0xFF22D3EE),
    warm: Color(0xFFFFB020),
    background: Color(0xFFF3F6FD),
    surface: Colors.white,
    surfaceMuted: Color(0xFFE9EFFB),
    borderLight: Color(0xFFDDE6F7),
    darkBackground: amoledBackground,
    darkSurface: amoledSurface,
    darkSurfaceAlt: amoledSurfaceAlt,
    borderDark: amoledBorder,
  );

  static const warmAmber = AppPalette(
    id: 'warm_amber',
    label: 'Warm Amber',
    deep: Color(0xFF3B1D02),
    brand: Color(0xFFB45309),
    bright: Color(0xFFF59E0B),
    mid: Color(0xFFFBBF24),
    accent: Color(0xFFFDE68A),
    warm: Color(0xFFEA580C),
    background: Color(0xFFFFF9F0),
    surface: Colors.white,
    surfaceMuted: Color(0xFFFDEEDC),
    borderLight: Color(0xFFF5E2C7),
    darkBackground: amoledBackground,
    darkSurface: amoledSurface,
    darkSurfaceAlt: amoledSurfaceAlt,
    borderDark: amoledBorder,
  );

  static const forestGreen = AppPalette(
    id: 'forest_green',
    label: 'Forest Green',
    deep: Color(0xFF05291B),
    brand: Color(0xFF15803D),
    bright: Color(0xFF22C55E),
    mid: Color(0xFF4ADE80),
    accent: Color(0xFFA7F3D0),
    warm: Color(0xFFEAB308),
    background: Color(0xFFF2FBF5),
    surface: Colors.white,
    surfaceMuted: Color(0xFFE3F5E9),
    borderLight: Color(0xFFCFE9D8),
    darkBackground: amoledBackground,
    darkSurface: amoledSurface,
    darkSurfaceAlt: amoledSurfaceAlt,
    borderDark: amoledBorder,
  );

  static const royalPurple = AppPalette(
    id: 'royal_purple',
    label: 'Royal Purple',
    deep: Color(0xFF1D0B36),
    brand: Color(0xFF6D28D9),
    bright: Color(0xFF8B5CF6),
    mid: Color(0xFFA78BFA),
    accent: Color(0xFFDDD6FE),
    warm: Color(0xFFF59E0B),
    background: Color(0xFFF8F5FE),
    surface: Colors.white,
    surfaceMuted: Color(0xFFEEE7FC),
    borderLight: Color(0xFFE0D6F8),
    darkBackground: amoledBackground,
    darkSurface: amoledSurface,
    darkSurfaceAlt: amoledSurfaceAlt,
    borderDark: amoledBorder,
  );

  static const rose = AppPalette(
    id: 'rose',
    label: 'Rose',
    deep: Color(0xFF3A0A1D),
    brand: Color(0xFFBE123C),
    bright: Color(0xFFF43F5E),
    mid: Color(0xFFFB7185),
    accent: Color(0xFFFECDD3),
    warm: Color(0xFFF59E0B),
    background: Color(0xFFFFF5F7),
    surface: Colors.white,
    surfaceMuted: Color(0xFFFCE7EB),
    borderLight: Color(0xFFF5D2D9),
    darkBackground: amoledBackground,
    darkSurface: amoledSurface,
    darkSurfaceAlt: amoledSurfaceAlt,
    borderDark: amoledBorder,
  );

  static const teal = AppPalette(
    id: 'teal',
    label: 'Teal',
    deep: Color(0xFF04262B),
    brand: Color(0xFF0D9488),
    bright: Color(0xFF14B8A6),
    mid: Color(0xFF2DD4BF),
    accent: Color(0xFF99F6E4),
    warm: Color(0xFFF59E0B),
    background: Color(0xFFF0FBFA),
    surface: Colors.white,
    surfaceMuted: Color(0xFFDFF5F2),
    borderLight: Color(0xFFCDE9E5),
    darkBackground: amoledBackground,
    darkSurface: amoledSurface,
    darkSurfaceAlt: amoledSurfaceAlt,
    borderDark: amoledBorder,
  );

  // ── 2026 premium set ────────────────────────────────────────────────────────
  // Four curated six-colour palettes. Unlike the older identities these tint
  // the dark canvas and their glass surfaces with the palette's own hue, so
  // every screen carries the selected world instead of only its accents.
  // Money semantics (red out / green in) and the warning amber stay invariant.

  /// Soft pastel neutrals with a muted-teal brand and a blush highlight.
  static const softPastelTeal = AppPalette(
    id: 'soft_pastel_teal',
    label: 'Soft Pastel Teal',
    deep: Color(0xFF384A4A),
    brand: Color(0xFF5D6B6B),
    bright: Color(0xFFB0D7D8),
    mid: Color(0xFF7E9A9A),
    accent: Color(0xFFB0D7D8),
    warm: Color(0xFFF7CBCA),
    lime: Color(0xFFF7CBCA),
    background: Color(0xFFF1F7F7),
    surface: Colors.white,
    surfaceMuted: Color(0xFFD5E5E5),
    borderLight: Color(0xFFDDD3D3),
    darkBackground: Color(0xFF0E1818),
    darkSurface: Color(0xFF1B2A29),
    darkSurfaceAlt: Color(0xFF243635),
    borderDark: Color(0xFF3A4C4B),
    glass: true,
  );

  /// Deep navy and cool neutrals — the most restrained of the premium set.
  static const deepNavy = AppPalette(
    id: 'deep_navy',
    label: 'Deep Navy',
    deep: Color(0xFF06141B),
    brand: Color(0xFF253745),
    // `bright` drives the dark-mode ink and every lit accent. It used to be a
    // grey (#9BA8AB), which made the selected nav pill a grey slab. A muted
    // steel blue keeps the palette restrained but gives selection a hue.
    bright: Color(0xFF7BA7C7),
    mid: Color(0xFF4A5C6A),
    // Subtle cyan highlight (was grey #CCD0CF). Reads as a cool glint against
    // the navy rather than as a neutral.
    accent: Color(0xFF4FB6CC),
    warm: Color(0xFFCCD0CF),
    lime: Color(0xFF8FD3E0),
    background: Color(0xFFF2F5F6),
    surface: Colors.white,
    surfaceMuted: Color(0xFFE4E9EA),
    borderLight: Color(0xFFCCD0CF),
    darkBackground: Color(0xFF06141B),
    darkSurface: Color(0xFF11212D),
    darkSurfaceAlt: Color(0xFF253745),
    borderDark: Color(0xFF4A5C6A),
    glass: true,
  );

  /// Deep navy and cobalt blue on clean white/light-grey surfaces; default identity.
  static const premiumBlue = AppPalette(
    id: 'premium_blue',
    label: 'Premium Blue',
    deep: Color(0xFF06143A),
    brand: Color(0xFF1D4ED8),
    bright: Color(0xFF3B82F6),
    mid: Color(0xFF1E40AF),
    accent: Color(0xFF60A5FA),
    warm: Color(0xFFF59E0B),
    lime: Color(0xFFDBEAFE),
    background: Color(0xFFF5F7FA),
    surface: Colors.white,
    surfaceMuted: Color(0xFFE3EAF3),
    borderLight: Color(0xFFE3E8F0),
    darkBackground: Color(0xFF0A101E),
    // Dark cards hold low chroma (~10%) with clear elevation above the canvas.
    darkSurface: Color(0xFF131C2E),
    darkSurfaceAlt: Color(0xFF1B2740),
    borderDark: Color(0xFF283652),
    glass: true,
  );

  /// Plum, mauve and blush — warm, editorial, still high contrast.
  static const plumBlush = AppPalette(
    id: 'plum_blush',
    label: 'Plum & Blush',
    deep: Color(0xFF190019),
    brand: Color(0xFF854F6C),
    bright: Color(0xFFDFB6B2),
    mid: Color(0xFF522B5B),
    accent: Color(0xFFFBE4D8),
    warm: Color(0xFFDFB6B2),
    lime: Color(0xFFDFB6B2),
    background: Color(0xFFFFF7F2),
    surface: Colors.white,
    surfaceMuted: Color(0xFFF6E7E1),
    borderLight: Color(0xFFE8CFC8),
    darkBackground: Color(0xFF1C1020),
    // The card sat at #2B124C: an ultramarine-violet surface on a maroon-black
    // canvas, so the two hues fought and the card read as a purple slab. Keep
    // the plum family, drop the clash and the chroma.
    darkSurface: Color(0xFF2A1E30),
    darkSurfaceAlt: Color(0xFF382A41),
    borderDark: Color(0xFF4C3A57),
    glass: true,
  );

  /// Black-and-charcoal glass with one quiet emerald accent.
  ///
  /// The canvas is pure black. Cards are neutral charcoal (chroma of 6-7 units,
  /// just enough to avoid dead grey) so they read as glass over black, and the
  /// only colour is a muted emerald ramp. Deliberately quieter than the legacy
  /// [emerald] identity: no lime, no brand-tinted cards, desaturated stops.
  /// The id stays `midnight` so stored selections keep working.
  static const midnight = AppPalette(
    id: 'midnight',
    label: 'Midnight',
    deep: Color(0xFF05261C),
    brand: Color(0xFF2B9A74),
    bright: Color(0xFF6CCBA5),
    mid: Color(0xFF1D7F5E),
    accent: Color(0xFF8FDCC0),
    lime: Color(0xFFA7E3CB),
    warm: Color(0xFFFFB020),
    // Light mode drops the old blue wash for neutral off-whites.
    background: Color(0xFFF4F5F5),
    surface: Colors.white,
    surfaceMuted: Color(0xFFEAECEB),
    borderLight: Color(0xFFDADDDC),
    // Pitch-black canvas (AMOLED) with neutral charcoal glass on top.
    darkBackground: amoledBackground,
    darkSurface: Color(0xFF111715),
    darkSurfaceAlt: Color(0xFF19201D),
    borderDark: Color(0xFF2A332F),
    glass: true,
  );

  /// Paper: warm paper-white tiles, black ink and a single ultramarine accent.
  ///
  /// Flat by design — no gradients, no glass, minimal shadow — so numerals and
  /// rules do the work instead of colour. Money semantics stay unchanged.
  static const paper = AppPalette(
    id: 'paper',
    label: 'Paper',
    deep: Color(0xFF141416),
    brand: Color(0xFF2B36FF),
    bright: Color(0xFF5A63FF),
    mid: Color(0xFF2B36FF),
    accent: Color(0xFF2B36FF),
    warm: Color(0xFFB4531E),
    background: Color(0xFFE7E5E0),
    surface: Color(0xFFF8F7F4),
    surfaceMuted: Color(0xFFEFEDE8),
    borderLight: Color(0xFFDDD9D1),
    darkBackground: Color(0xFF111114),
    // Paper's dark state is declared glass, so its cards have to actually lift
    // off the canvas. The previous pair (#121215 canvas / #1B1B1F card) sat at
    // 1.09:1 — a card you cannot see is not a glass card, and it was the one
    // palette whose dark mode still read as flat blocks. These hold the same
    // neutral (hue 240, very low saturation) while separating the layers.
    darkSurface: Color(0xFF1D1D23),
    darkSurfaceAlt: Color(0xFF282830),
    borderDark: Color(0xFF3A3A44),
    // Light mode stays flat, but the dark state is glass like the other
    // palettes: without this the dark canvas rendered as flat opaque blocks,
    // which is the "no glassmorphism in dark mode" the UI pass was about.
    glass: true,
    // Ultramarine is a saturated highlight: white ink is the only readable
    // choice (6.8:1), and dark ink would fail AA.
    onLimeInk: Colors.white,
  );

  // ── 2026 premium set, batch 2 ───────────────────────────────────────────────
  // Six more glass palettes, each built from a product-supplied pair: one
  // Primary and one light neutral. The neutral drives the canvas and the whole
  // light surface stack; the primary drives the ramp; every other stop is
  // derived so the two supplied colours read as a designed world rather than
  // two hex values dropped into the UI. Money semantics stay invariant.
  //
  // Every palette here is `glass: true` on a hue-tinted near-black canvas, with
  // dark cards held at ~10-15% chroma so they read as dark glass and not paint.

  /// Royal blue on a warm bone-cream canvas; gold highlight.
  static const royalBlueCream = AppPalette(
    id: 'royal_blue_cream',
    label: 'Royal Blue + Light Cream',
    deep: Color(0xFF001A3D),
    brand: Color(0xFF014BAA),
    bright: Color(0xFF5AA0F0),
    mid: Color(0xFF2273D6),
    accent: Color(0xFFF5C86B),
    warm: Color(0xFFE8963C),
    background: Color(0xFFF8F3F0),
    surface: Colors.white,
    surfaceMuted: Color(0xFFEFE7E2),
    borderLight: Color(0xFFDED3CC),
    darkBackground: Color(0xFF070C18),
    darkSurface: Color(0xFF131A2C),
    darkSurfaceAlt: Color(0xFF1B2438),
    borderDark: Color(0xFF2C3952),
    glass: true,
  );

  /// Wine red on an unlit-sand canvas; antique-gold highlight.
  ///
  /// The label is spelled exactly as the product owner supplied it, comma
  /// included, so it matches their naming even though it reads unusually.
  static const wineSand = AppPalette(
    id: 'wine_sand',
    label: 'WineRed, UnlightSand',
    deep: Color(0xFF330512),
    brand: Color(0xFF7F011F),
    bright: Color(0xFFE04A6E),
    mid: Color(0xFFA81B3C),
    accent: Color(0xFFEBD08B),
    warm: Color(0xFFE39A45),
    background: Color(0xFFF5EBD0),
    surface: Color(0xFFFFFCF2),
    surfaceMuted: Color(0xFFEDE0C0),
    borderLight: Color(0xFFDFD1AE),
    darkBackground: Color(0xFF150A0C),
    darkSurface: Color(0xFF2E1418),
    darkSurfaceAlt: Color(0xFF3C1C22),
    borderDark: Color(0xFF522C33),
    glass: true,
  );

  /// Burnt orange on a milk-white canvas; ice-blue highlight.
  ///
  /// White on the raw brand measures 3.39:1, under AA. The supplied primary is
  /// kept verbatim as [brand]; filled buttons use the derived [filledBrand]
  /// (darkened toward [deep] until white clears 4.5:1), which is the existing
  /// mechanism every bright palette relies on.
  static const orangeMilk = AppPalette(
    id: 'orange_milk',
    label: 'Orange + milk',
    deep: Color(0xFF4F1403),
    brand: Color(0xFFEC5E27),
    bright: Color(0xFFFFAF78),
    mid: Color(0xFFF5824F),
    accent: Color(0xFF9FDDEC),
    warm: Color(0xFFF0B23E),
    background: Color(0xFFFDFDF1),
    surface: Colors.white,
    surfaceMuted: Color(0xFFF4F2E0),
    borderLight: Color(0xFFE4E1CC),
    darkBackground: Color(0xFF150C06),
    darkSurface: Color(0xFF2A1811),
    darkSurfaceAlt: Color(0xFF382218),
    borderDark: Color(0xFF4E3324),
    glass: true,
  );

  /// Deep plum on a warm-milk canvas; champagne highlight.
  static const plumMilk = AppPalette(
    id: 'plum_milk',
    label: 'Plum + milk',
    deep: Color(0xFF1E0A19),
    brand: Color(0xFF381932),
    bright: Color(0xFFC9A0C4),
    mid: Color(0xFF5E3356),
    accent: Color(0xFFF1D3A0),
    warm: Color(0xFFE0A05E),
    background: Color(0xFFFFF3E6),
    surface: Colors.white,
    surfaceMuted: Color(0xFFF7E9DA),
    borderLight: Color(0xFFEBD9C6),
    darkBackground: Color(0xFF150D14),
    darkSurface: Color(0xFF2F1629),
    darkSurfaceAlt: Color(0xFF3D2035),
    borderDark: Color(0xFF553049),
    glass: true,
  );

  /// Midnight indigo on a vanilla canvas; vanilla-gold highlight.
  static const midnightIndigoVanilla = AppPalette(
    id: 'midnight_indigo_vanilla',
    label: 'Midnight, Indigo, Vanilla',
    deep: Color(0xFF0C0E1E),
    brand: Color(0xFF282B4A),
    bright: Color(0xFFA0A9E2),
    mid: Color(0xFF454C7E),
    accent: Color(0xFFEFE0AE),
    warm: Color(0xFFE7A85E),
    background: Color(0xFFEEEBDA),
    surface: Color(0xFFFCFBF4),
    surfaceMuted: Color(0xFFE2DEC9),
    borderLight: Color(0xFFD3CFB6),
    darkBackground: Color(0xFF0A0C16),
    darkSurface: Color(0xFF181C33),
    darkSurfaceAlt: Color(0xFF222748),
    borderDark: Color(0xFF343C68),
    glass: true,
  );

  /// Cherry on an alabaster canvas; mint highlight.
  static const cherryAlabaster = AppPalette(
    id: 'cherry_alabaster',
    label: 'Cherry and alabaster',
    deep: Color(0xFF2E0018),
    brand: Color(0xFF890149),
    bright: Color(0xFFFF8FBF),
    mid: Color(0xFFB02467),
    accent: Color(0xFF9FE0BC),
    warm: Color(0xFFEFA35A),
    background: Color(0xFFF3F3E7),
    surface: Colors.white,
    surfaceMuted: Color(0xFFEAEADB),
    borderLight: Color(0xFFD9D9C6),
    darkBackground: Color(0xFF150A11),
    darkSurface: Color(0xFF2C1220),
    darkSurfaceAlt: Color(0xFF3C1A2C),
    borderDark: Color(0xFF55283F),
    glass: true,
  );

  /// Pastel × Liquid (UI-006): authoritative colorful pastel palette paired
  /// with restrained Liquid Glass navigation and sheet chrome.
  ///
  /// Uses the exact reference hex tokens from `SpendSense-Pastel.html`:
  /// Forest green `#0F6B4D`, Mint `#BDEBD3`, Coral `#FFC9CD`, Yellow `#FFE29A`,
  /// Sky `#C4E4FB`, Lilac `#DDD6FF`, Peach `#FFD7B5`, Aqua `#B9EEF0`,
  /// Soft grey `#DBE5EA`, light canvas `#F4F6F1` / `#FFFFFF`, dark canvas
  /// `#09110E` / `#15201B`.
  static const pastel = AppPalette(
    id: 'pastel',
    label: 'Pastel × Liquid',
    deep: Color(0xFF094D37),
    brand: Color(0xFF0F6B4D),
    bright: Color(0xFF8FC7B0),
    mid: Color(0xFF0F6B4D),
    accent: Color(0xFFBDEBD3),
    warm: Color(0xFFFFE29A),
    lime: Color(0xFFBDEBD3),
    background: Color(0xFFF4F6F1),
    surface: Colors.white,
    surfaceMuted: Color(0xFFDBE5EA),
    borderLight: Color(0xFFD5DFD8),
    darkBackground: Color(0xFF09110E),
    darkSurface: Color(0xFF15201B),
    darkSurfaceAlt: Color(0xFF1E2E27),
    borderDark: Color(0xFF2B3D34),
    glass: true,
    isPastel: true,
    onLimeInk: Color(0xFF14211C),
  );

  /// Palette used when nothing valid is stored (new installs, reset).
  /// Pastel × Liquid is the recommended identity; explicitly saved user
  /// preferences (`palette_id`) are never overwritten.
  static const AppPalette defaultPalette = pastel;

  /// Shown in Settings → Appearance, in this order. Pastel × Liquid leads as
  /// the recommended edition while preserving all 19 existing Liquid palettes.
  static const List<AppPalette> all = [
    pastel,
    premiumBlue,
    paper,
    deepNavy,
    softPastelTeal,
    plumBlush,
    midnight,
    royalBlueCream,
    wineSand,
    orangeMilk,
    plumMilk,
    midnightIndigoVanilla,
    cherryAlabaster,
    emerald,
    oceanBlue,
    warmAmber,
    forestGreen,
    royalPurple,
    rose,
    teal,
  ];

  static AppPalette byId(String? id) => all.firstWhere(
        (p) => p.id == id,
        orElse: () => defaultPalette,
      );
}
