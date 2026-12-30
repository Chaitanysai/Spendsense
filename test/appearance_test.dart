import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsense/providers/theme_provider.dart';
import 'package:spendsense/screens/appearance_screen.dart';
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_palette.dart';

/// UI-009 Pocket Edition tests for the six-palette system, pure-black AMOLED
/// dark foundation, contrast invariants, and [ThemeProvider] persistence.
void main() {
  setUp(() => AppColors.applyPalette(AppPalette.defaultPalette));
  tearDown(() => AppColors.applyPalette(AppPalette.defaultPalette));

  Future<ThemeProvider> loaded(Map<String, Object> prefs) async {
    SharedPreferences.setMockInitialValues(prefs);
    final provider = ThemeProvider();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    return provider;
  }

  group('AppPalette (UI-009 six palettes)', () {
    test('ships exactly six approved palettes in order', () {
      expect(AppPalette.all, hasLength(6));
      expect(AppPalette.all.map((p) => p.label).toList(), [
        'Pastel',
        'Orange + Milk',
        'Ocean Blue',
        'Midnight Indigo',
        'Emerald',
        'Graphite',
      ]);
      expect(AppPalette.defaultPalette, same(AppPalette.pastel));
    });

    test('every palette id is unique', () {
      final ids = AppPalette.all.map((p) => p.id).toSet();
      expect(ids, hasLength(AppPalette.all.length));
    });

    test('byId resolves current and legacy ids and falls back to Pastel', () {
      expect(AppPalette.byId('pastel'), same(AppPalette.pastel));
      expect(AppPalette.byId('orange_milk'), same(AppPalette.orangeMilk));
      expect(AppPalette.byId('ocean_blue'), same(AppPalette.oceanBlue));
      expect(
        AppPalette.byId('midnight_indigo_vanilla'),
        same(AppPalette.midnightIndigoVanilla),
      );
      expect(AppPalette.byId('emerald'), same(AppPalette.emerald));
      expect(AppPalette.byId('graphite'), same(AppPalette.graphite));
      // Retired IDs deterministically map forward
      expect(AppPalette.byId('forest_green'), same(AppPalette.emerald));
      expect(AppPalette.byId('premium_blue'), same(AppPalette.oceanBlue));
      expect(AppPalette.byId('paper'), same(AppPalette.graphite));
      expect(AppPalette.byId('does_not_exist'), same(AppPalette.pastel));
      expect(AppPalette.byId(null), same(AppPalette.pastel));
    });

    test('financial semantics are identical across all palettes', () {
      for (final p in AppPalette.all) {
        expect(p.chartPalette, contains(AppPalette.lightExpense));
        expect(p.chartPalette, contains(AppPalette.lightIncome));
      }
      expect(AppColors.incomeColorFor(true), const Color(0xFF61D6A0));
      expect(AppColors.expenseColorFor(true), const Color(0xFFFF8993));
      expect(AppColors.warningColorFor(true), const Color(0xFFFFD166));
      expect(AppColors.infoColorFor(true), const Color(0xFF82BDFF));
    });

    test('all six palettes use true pure-black AMOLED dark surfaces and Liquid Glass', () {
      for (final p in AppPalette.all) {
        expect(p.isAmoled, isTrue, reason: p.label);
        expect(p.glass, isTrue, reason: p.label);
        expect(p.darkBackground, const Color(0xFF000000), reason: p.label);
        expect(p.darkSurface, const Color(0xFF121212), reason: p.label);
        expect(p.darkSurfaceAlt, const Color(0xFF1C1C1E), reason: p.label);
        expect(p.darkSurfaceElevated, const Color(0xFF242426), reason: p.label);
        expect(p.dividerDark, const Color(0xFF292929), reason: p.label);
        expect(p.borderDark, const Color(0xFF303033), reason: p.label);
      }
    });

    test('every light hero fill keeps resolvedLightHeroInk at >= 4.5:1', () {
      for (final p in AppPalette.all) {
        final ink = p.resolvedLightHeroInk;
        final ratio = _contrast(ink, p.resolvedLightHeroFill);
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason: '${p.label} hero ink ratio=$ratio',
        );
      }
      // Pastel uses coral hero (not forest green) with dark ink
      expect(AppPalette.pastel.resolvedLightHeroFill, const Color(0xFFFF9F8F));
      expect(AppPalette.pastel.resolvedLightHeroInk, const Color(0xFF202126));
    });

    test('the income gradient keeps white text at AA', () {
      for (final stop in AppPalette.incomeGradient.colors) {
        expect(_contrast(stop, Colors.white), greaterThanOrEqualTo(4.5));
      }
    });
  });

  group('AppColors.applyPalette', () {
    test('rewrites the brand ramp while keeping dark foundation strictly neutral', () {
      for (final p in AppPalette.all) {
        AppColors.applyPalette(p);
        expect(AppColors.brand, p.brand);
        expect(AppColors.brandBright, p.bright);
        expect(AppColors.navyDeep, p.deep);
        expect(AppColors.background, p.background);
        expect(AppColors.darkBackground, const Color(0xFF000000));
        expect(AppColors.darkSurface, const Color(0xFF121212));
        expect(AppColors.darkSurfaceAlt, const Color(0xFF1C1C1E));
        expect(AppColors.darkSurfaceElevated, const Color(0xFF242426));
        expect(AppColors.borderDark, const Color(0xFF303033));
        expect(AppColors.isAmoledCanvas, isTrue);
        expect(AppColors.palette, same(p));
      }
    });

    test('gradients track the active palette', () {
      AppColors.applyPalette(AppPalette.oceanBlue);
      expect(AppColors.heroGradient.colors.first,
          AppPalette.oceanBlue.resolvedLightHeroFill);
      expect(AppColors.electricGradient.colors.last, AppPalette.oceanBlue.mid);
    });

    test('dark text tiers are neutral and readable on pure black', () {
      AppColors.applyPalette(AppPalette.pastel);
      const black = Color(0xFF000000);
      final primary = AppColors.textPrimaryFor(true);
      final secondary = AppColors.textSecondaryFor(true);
      final tertiary = AppColors.textTertiaryFor(true);
      expect(_contrast(primary, black), greaterThanOrEqualTo(15));
      expect(_contrast(secondary, black), greaterThanOrEqualTo(7));
      expect(_contrast(tertiary, black), greaterThanOrEqualTo(4.5));
      for (final c in [primary, secondary, tertiary]) {
        expect((c.r - c.g).abs() < 0.05 && (c.g - c.b).abs() < 0.05, isTrue,
            reason: '$c must be neutral');
      }
    });
  });

  group('AppColors contrast helpers', () {
    test('brand ink clears AA on both light background and dark surface', () {
      for (final p in AppPalette.all) {
        AppColors.applyPalette(p);
        expect(
          _contrast(AppColors.brandInkFor(false), p.background),
          greaterThanOrEqualTo(4.5),
          reason: '${p.label} light brand ink',
        );
        expect(
          _contrast(AppColors.brandInkFor(true), AppColors.darkSurfaceElevated),
          greaterThanOrEqualTo(4.5),
          reason: '${p.label} dark brand ink',
        );
      }
    });

    test('lime ink stays legible on every palette highlight', () {
      for (final p in AppPalette.all) {
        AppColors.applyPalette(p);
        expect(
          _contrast(AppColors.onLimeInk, p.limeAccent),
          greaterThanOrEqualTo(4.5),
          reason: p.label,
        );
      }
    });

    test('neutral text tiers keep AA on every light and dark surface', () {
      for (final p in AppPalette.all) {
        AppColors.applyPalette(p);
        for (final surface in [p.background, p.surfaceMuted]) {
          expect(
            _contrast(AppColors.textPrimaryFor(false), surface),
            greaterThanOrEqualTo(7),
            reason: '${p.label} primary light',
          );
          expect(
            _contrast(AppColors.textSecondaryFor(false), surface),
            greaterThanOrEqualTo(4.5),
            reason: '${p.label} secondary light',
          );
          expect(
            _contrast(AppColors.textTertiaryFor(false), surface),
            greaterThanOrEqualTo(4.5),
            reason: '${p.label} tertiary light',
          );
        }
        expect(
          _contrast(AppColors.textPrimaryFor(true), p.darkSurfaceAlt),
          greaterThanOrEqualTo(7),
          reason: '${p.label} primary dark',
        );
        expect(
          _contrast(AppColors.textSecondaryFor(true), p.darkSurfaceAlt),
          greaterThanOrEqualTo(6.5),
          reason: '${p.label} secondary dark',
        );
        expect(
          _contrast(AppColors.textTertiaryFor(true), p.darkSurfaceAlt),
          greaterThanOrEqualTo(4.5),
          reason: '${p.label} tertiary dark',
        );
      }
    });
  });

  group('ThemeProvider', () {
    test('defaults to Pastel in light mode', () async {
      final provider = await loaded({});
      expect(provider.palette, same(AppPalette.pastel));
      expect(provider.themeMode, ThemeMode.light);
    });

    test('setPalette applies tokens and persists the id', () async {
      final provider = await loaded({});
      await provider.setPalette(AppPalette.graphite);
      expect(provider.palette, same(AppPalette.graphite));
      expect(AppColors.brand, AppPalette.graphite.brand);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('palette_id'), AppPalette.graphite.id);
    });

    test('a new provider restores the persisted palette', () async {
      SharedPreferences.setMockInitialValues({});
      final first = ThemeProvider();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await first.setPalette(AppPalette.emerald);

      final second = ThemeProvider();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(second.palette, same(AppPalette.emerald));
    });

    test('an unknown persisted id falls back to Pastel', () async {
      final provider = await loaded({'palette_id': 'chartreuse'});
      expect(provider.palette, same(AppPalette.pastel));
    });

    test('setThemeMode persists light, dark and system', () async {
      final provider = await loaded({});
      for (final mode in ThemeMode.values) {
        await provider.setThemeMode(mode);
        expect(provider.themeMode, mode);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('theme_mode'), mode.name);
      }
    });

    test('resetToDefaults restores Pastel and light mode', () async {
      final provider = await loaded({});
      await provider.setPalette(AppPalette.oceanBlue);
      await provider.setThemeMode(ThemeMode.dark);
      await provider.resetToDefaults();

      expect(provider.palette, same(AppPalette.pastel));
      expect(provider.themeMode, ThemeMode.light);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('palette_id'), isNull);
    });

    test('legacy setDarkMode still flips between light and dark', () async {
      final provider = await loaded({});
      await provider.setDarkMode(true);
      expect(provider.themeMode, ThemeMode.dark);
      expect(provider.isDarkMode, isTrue);
      await provider.setDarkMode(false);
      expect(provider.themeMode, ThemeMode.light);
    });

    test('notifies listeners only when the palette changes', () async {
      final provider = await loaded({});
      var notified = 0;
      provider.addListener(() => notified++);

      await provider.setPalette(AppPalette.oceanBlue);
      expect(notified, 1);

      await provider.setPalette(AppPalette.oceanBlue);
      expect(notified, 1);
    });
  });

  group('AppearanceScreen.modeLabel', () {
    test('names every mode', () {
      expect(AppearanceScreen.modeLabel(ThemeMode.system), 'System');
      expect(AppearanceScreen.modeLabel(ThemeMode.light), 'Light');
      expect(AppearanceScreen.modeLabel(ThemeMode.dark), 'Dark');
    });
  });
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}
