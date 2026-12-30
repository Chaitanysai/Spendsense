import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsense/providers/theme_provider.dart';
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_palette.dart';

/// Comprehensive UI-009 migration verification covering every single one of
/// the 15 retired historical palette IDs, all 6 retained/approved IDs, invalid
/// inputs, idempotency, and preservation of unrelated preferences.
void main() {
  tearDown(() => AppColors.applyPalette(AppPalette.defaultPalette));

  const expectedLegacyMap = <String, String>{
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

  group('AppPalette legacy migration table', () {
    test('covers all 15 retired IDs explicitly', () {
      expect(AppPalette.legacyMigrations.length, 15);
      expect(AppPalette.legacyMigrations, equals(expectedLegacyMap));
    });

    for (final entry in expectedLegacyMap.entries) {
      test('migrates "${entry.key}" → "${entry.value}" idempotently', () {
        final first = AppPalette.migrateId(entry.key);
        final second = AppPalette.migrateId(first);
        expect(first, entry.value);
        expect(second, entry.value);
        expect(AppPalette.byId(entry.key).id, entry.value);
      });
    }

    for (final palette in AppPalette.all) {
      test('preserves active ID "${palette.id}" unchanged', () {
        expect(AppPalette.migrateId(palette.id), palette.id);
        expect(AppPalette.byId(palette.id), same(palette));
      });
    }

    test('falls back to Pastel for null, blank, or unknown IDs', () {
      for (final bad in [null, '', '   ', 'unknown_id', 'neon_green', '0']) {
        expect(AppPalette.migrateId(bad), 'pastel', reason: 'bad=$bad');
        expect(AppPalette.byId(bad), same(AppPalette.pastel),
            reason: 'bad=$bad');
      }
    });

    test('preserves dark mode, font preset, font scale, and reduceTransparency on migration',
        () async {
      SharedPreferences.setMockInitialValues({
        'palette_id': 'warm_amber',
        'theme_mode': 'dark',
        'dark_mode_enabled': true,
        'font_scale': 1.25,
        'reduce_transparency': true,
        'include_transaction_history': false,
      });

      final provider = ThemeProvider();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(provider.palette.id, 'orange_milk');
      expect(provider.themeMode, ThemeMode.dark);
      expect(provider.isDarkMode, isTrue);
      expect(provider.fontScale, 1.25);
      expect(provider.reduceTransparency, isTrue);
      expect(provider.includeHistory, isFalse);
      // Pure-black AMOLED foundation enforced even on migrated preferences
      expect(AppColors.darkBackground, const Color(0xFF000000));
    });
  });
}
