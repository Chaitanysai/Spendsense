import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/theme_provider.dart';
import '../services/sound_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_palette.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import '../utils/dashboard_sections.dart';
import '../widgets/app_background.dart';
import '../widgets/app_page_route.dart';
import '../widgets/app_squish_switch.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/glass_card.dart';
import '../widgets/pressable.dart';
import '../widgets/section_header.dart';
import '../widgets/sound_scope.dart';
import 'typography_screen.dart';

/// Settings → Appearance (**SpendSense — Pocket Edition**, UI-009).
///
/// Compact, scannable layout:
/// 1. Appearance mode (`System` / `Light` / `Dark`)
/// 2. Colour palette — **2-column × 3-row** (1-col at narrow widths / large
///    accessibility text) grid of **miniature dashboard preview cards** built
///    directly from each palette's real light or true-AMOLED dark tokens
/// 3. Typography (5 OFL fonts + scale)
/// 4. Accessibility & Effects (`Reduce transparency` toggle)
/// 5. Dashboard sections (all existing configurable toggles preserved)
/// 6. Reset to default (`Pastel · Light`)
class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  static String modeLabel(ThemeMode mode) => switch (mode) {
        ThemeMode.system => 'System',
        ThemeMode.light => 'Light',
        ThemeMode.dark => 'Dark',
      };

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final dark = AppColors.isDark(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Appearance')),
      body: AppBackground(
        child: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              0,
              AppSpacing.page,
              AppSpacing.fabClearance,
            ),
            children: [
              SectionHeader(
                title: 'Appearance · ${modeLabel(theme.themeMode)}',
              ),
              const SizedBox(height: AppSpacing.md),
              GlassCard(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final mode in ThemeMode.values) ...[
                        Expanded(
                          child: _ModeChoice(
                            mode: mode,
                            selected: theme.themeMode == mode,
                            onTap: () => theme.setThemeMode(mode),
                          ),
                        ),
                        if (mode != ThemeMode.values.last)
                          const SizedBox(width: AppSpacing.sm),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              SectionHeader(
                title: 'Colour palette',
                actionLabel: '${AppPalette.all.length} themes',
              ),
              const SizedBox(height: AppSpacing.md),
              LayoutBuilder(
                builder: (context, constraints) {
                  final textScale =
                      MediaQuery.textScalerOf(context).scale(14) / 14;
                  final twoCols =
                      constraints.maxWidth >= 290 && textScale <= 1.55;
                  final palettes = AppPalette.all;

                  if (!twoCols) {
                    return Column(
                      children: [
                        for (var i = 0; i < palettes.length; i++) ...[
                          if (i > 0) const SizedBox(height: AppSpacing.md),
                          _PalettePreviewCard(
                            palette: palettes[i],
                            selected: theme.palette.id == palettes[i].id,
                            previewDark: dark,
                            onTap: () => theme.setPalette(palettes[i]),
                          ),
                        ],
                      ],
                    );
                  }

                  return Column(
                    children: [
                      for (var i = 0; i < palettes.length; i += 2) ...[
                        if (i > 0) const SizedBox(height: AppSpacing.md),
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: _PalettePreviewCard(
                                  palette: palettes[i],
                                  selected: theme.palette.id == palettes[i].id,
                                  previewDark: dark,
                                  onTap: () => theme.setPalette(palettes[i]),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: i + 1 < palettes.length
                                    ? _PalettePreviewCard(
                                        palette: palettes[i + 1],
                                        selected: theme.palette.id ==
                                            palettes[i + 1].id,
                                        previewDark: dark,
                                        onTap: () =>
                                            theme.setPalette(palettes[i + 1]),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.xl),
              const SectionHeader(title: 'Typography'),
              const SizedBox(height: AppSpacing.md),
              GlassCard(
                onTap: () => Navigator.push(
                  context,
                  AppPageRoute(builder: (_) => const TypographyScreen()),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(theme.fontPreset.label,
                              style: AppText.title(context)),
                          const SizedBox(height: 2),
                          Text(
                            'Text size ${(theme.fontScale * 100).round()}% · '
                            'tap to preview',
                            style: AppText.body(context),
                          ),
                        ],
                      ),
                    ),
                    AppGlyphIcon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textTertiary(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              const SectionHeader(title: 'Accessibility & effects'),
              const SizedBox(height: AppSpacing.md),
              GlassCard(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: AppSquishSwitchTile(
                  domain: 'accessibility',
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                  title: 'Reduce transparency',
                  subtitle: 'Solid surfaces instead of translucent glass',
                  value: theme.reduceTransparency,
                  onChanged: theme.setReduceTransparency,
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              const SectionHeader(title: 'Dashboard sections'),
              const SizedBox(height: AppSpacing.md),
              GlassCard(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Column(
                  children: [
                    for (final id in DashboardSection.ids)
                      AppSquishSwitchTile(
                        domain: 'appearance',
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                        ),
                        title: DashboardSection.label(id),
                        value: theme.isSectionVisible(id),
                        onChanged: (on) => theme.setSectionVisible(id, on),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              GlassCard(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Reset to default',
                              style: AppText.title(context)),
                          const SizedBox(height: 2),
                          Text(
                            '${AppPalette.defaultPalette.label} · Light',
                            style: AppText.body(context),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => _confirmReset(context, theme),
                      child: const Text('Reset'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmReset(BuildContext context, ThemeProvider theme) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset appearance?'),
        content: Text(
          'Theme colours return to ${AppPalette.defaultPalette.label} and '
          'appearance returns to Light.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await theme.resetToDefaults();
    }
  }
}

class _ModeChoice extends StatelessWidget {
  final ThemeMode mode;
  final bool selected;
  final VoidCallback onTap;

  const _ModeChoice({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  static const Map<ThemeMode, IconData> _icons = {
    ThemeMode.light: Icons.light_mode_rounded,
    ThemeMode.dark: Icons.dark_mode_rounded,
    ThemeMode.system: Icons.brightness_auto_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final selectedBg = AppColors.pillSelectedFillFor(dark);
    final selectedEdge = dark ? AppColors.brandBright : AppColors.filledBrand;
    final selectedInk = dark
        ? AppColors.textPrimary(context)
        : AppColors.resolveInk(AppColors.palette.inkLight, selectedBg);

    return Semantics(
      button: true,
      selected: selected,
      label: AppearanceScreen.modeLabel(mode),
      excludeSemantics: true,
      child: Pressable(
        onTap: () {
          if (!selected) {
            SoundScope.play(context, SoundEventType.selectionChanged);
          }
          onTap();
        },
        sound: null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSpacing.wellTouchTarget + AppSpacing.xl,
            minWidth: double.infinity,
          ),
          child: AnimatedContainer(
            duration: AppMotion.respect(context, AppMotion.fast),
            curve: AppMotion.easeOut,
            padding: const EdgeInsets.symmetric(
              vertical: AppSpacing.sm,
              horizontal: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: selected ? selectedBg : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: selected ? selectedEdge : AppColors.border(context),
                width: 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AppGlyphIcon(
                  _icons[mode]!,
                  size: 20,
                  color: selected
                      ? selectedInk
                      : AppColors.textSecondary(context),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  AppearanceScreen.modeLabel(mode),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppText.body(context).copyWith(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? selectedInk
                        : AppColors.textSecondary(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Interactive palette card displaying a miniature SpendSense dashboard built
/// directly from [palette]'s own light or true-AMOLED dark tokens.
class _PalettePreviewCard extends StatelessWidget {
  final AppPalette palette;
  final bool selected;
  final bool previewDark;
  final VoidCallback onTap;

  const _PalettePreviewCard({
    required this.palette,
    required this.selected,
    required this.previewDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final activeDark = AppColors.isDark(context);
    final isDefault = palette.id == AppPalette.defaultPalette.id;
    final cardSurface = AppColors.surfaceColor(context);
    final edgeColor = selected
        ? (activeDark ? palette.bright : palette.filledBrand)
        : AppColors.border(context);

    return Semantics(
      button: true,
      selected: selected,
      label: '${palette.label}${isDefault ? ', default' : ''}',
      excludeSemantics: true,
      child: Pressable(
        onTap: () {
          if (!selected) {
            SoundScope.play(context, SoundEventType.selectionChanged);
          }
          onTap();
        },
        sound: null,
        child: AnimatedContainer(
          duration: AppMotion.respect(context, AppMotion.fast),
          curve: AppMotion.easeOut,
          padding: const EdgeInsets.all(AppSpacing.sm + 2),
          decoration: BoxDecoration(
            color: cardSurface,
            borderRadius: BorderRadius.circular(AppRadius.card - 2),
            border: Border.all(
              color: edgeColor,
              width: selected ? 2.0 : 1.0,
            ),
            boxShadow: selected ? AppShadows.card(context) : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _MiniDashboardPreview(
                palette: palette,
                dark: previewDark,
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          palette.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.label(context).copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary(context),
                          ),
                        ),
                        if (isDefault) ...[
                          const SizedBox(height: 1),
                          Text(
                            'DEFAULT',
                            maxLines: 1,
                            style: AppText.weight(
                              AppText.label(context),
                              FontWeight.w800,
                            ).copyWith(
                              fontSize: 9.5,
                              letterSpacing: 0.6,
                              color: AppColors.textSecondary(context),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  AppGlyphIcon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.circle_outlined,
                    size: 20,
                    color: selected
                        ? edgeColor
                        : AppColors.textTertiary(context),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Miniature mock of the SpendSense Home dashboard using [palette]'s exact
/// tokens — never the currently applied theme.
class _MiniDashboardPreview extends StatelessWidget {
  final AppPalette palette;
  final bool dark;

  const _MiniDashboardPreview({
    required this.palette,
    required this.dark,
  });

  @override
  Widget build(BuildContext context) {
    final canvas = dark ? AppPalette.amoledBackground : palette.background;
    final tileSurface =
        dark ? AppPalette.amoledSurfaceAlt : palette.surface;
    final heroBg = dark
        ? AppPalette.amoledSurface
        : palette.resolvedLightHeroFill;
    final heroInk = dark ? Colors.white : palette.resolvedLightHeroInk;
    final border = dark ? AppPalette.amoledBorder : palette.borderLight;
    final accentA = dark ? palette.bright : palette.softTints[0];
    final accentB = dark ? AppPalette.darkIncome : palette.softTints[1];
    final accentC = dark ? AppPalette.darkInfo : palette.softTints[2 % palette.softTints.length];

    return AspectRatio(
      aspectRatio: 1.24,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: canvas,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: border, width: 0.8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Mini hero card
            Expanded(
              flex: 5,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                decoration: BoxDecoration(
                  color: heroBg,
                  borderRadius: BorderRadius.circular(8),
                  border: dark ? Border.all(color: border, width: 0.7) : null,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 22,
                          height: 4,
                          decoration: BoxDecoration(
                            color: dark ? palette.bright : heroInk.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const Spacer(),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: dark
                                ? AppPalette.amoledSurfaceElevated
                                : heroInk.withValues(alpha: 0.22),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 40,
                          height: 6,
                          decoration: BoxDecoration(
                            color: heroInk,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(height: 3),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 6,
                                child: Container(
                                  height: 3,
                                  color: dark ? palette.bright : heroInk,
                                ),
                              ),
                              Expanded(
                                flex: 4,
                                child: Container(
                                  height: 3,
                                  color: heroInk.withValues(alpha: 0.22),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            // Mini summary row (neutral cards in dark, soft tints in light)
            Expanded(
              flex: 3,
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: dark ? tileSurface : accentB,
                        borderRadius: BorderRadius.circular(7),
                        border: dark
                            ? Border.all(color: border, width: 0.6)
                            : null,
                      ),
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        child: Container(
                          width: 22,
                          height: 4,
                          decoration: BoxDecoration(
                            color: dark
                                ? AppPalette.darkIncome
                                : palette.inkLight.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: dark ? tileSurface : accentA,
                        borderRadius: BorderRadius.circular(7),
                        border: dark
                            ? Border.all(color: border, width: 0.6)
                            : null,
                      ),
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        child: Container(
                          width: 18,
                          height: 4,
                          decoration: BoxDecoration(
                            color: dark
                                ? palette.bright
                                : palette.inkLight.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 5),
            // Mini bottom bar / nav indicator
            Row(
              children: [
                _dot(accentA, dark ? 0.9 : 1.0),
                const SizedBox(width: 4),
                _dot(accentB, dark ? 0.9 : 1.0),
                const SizedBox(width: 4),
                _dot(accentC, dark ? 0.9 : 1.0),
                const Spacer(),
                Container(
                  width: 34,
                  height: 6,
                  decoration: BoxDecoration(
                    color: dark ? palette.bright : palette.brand,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _dot(Color c, double alpha) => Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: c.withValues(alpha: alpha),
          shape: BoxShape.circle,
        ),
      );
}
