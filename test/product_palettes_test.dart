import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:spendsense/providers/theme_provider.dart';
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_palette.dart';

/// UI-009 Pocket Edition six approved palettes:
/// exact order, default Pastel, preserved Orange + Milk, true pure-black AMOLED
/// dark canvas, persistence, and palette-invariant financial semantics.
const _approved = <({String id, String label, Color brand, Color neutral})>[
  (
    id: 'pastel',
    label: 'Pastel',
    brand: Color(0xFFFF9F8F),
    neutral: Color(0xFFF8F7F5),
  ),
  (
    id: 'orange_milk',
    label: 'Orange + Milk',
    brand: Color(0xFFFF884D),
    neutral: Color(0xFFFFF9ED),
  ),
  (
    id: 'ocean_blue',
    label: 'Ocean Blue',
    brand: Color(0xFF3978E8),
    neutral: Color(0xFFF5F8FC),
  ),
  (
    id: 'midnight_indigo_vanilla',
    label: 'Midnight Indigo',
    brand: Color(0xFF5558B8),
    neutral: Color(0xFFF7F7FC),
  ),
  (
    id: 'emerald',
    label: 'Emerald',
    brand: Color(0xFF13856B),
    neutral: Color(0xFFF4F8F6),
  ),
  (
    id: 'graphite',
    label: 'Graphite',
    brand: Color(0xFF515761),
    neutral: Color(0xFFF6F7F8),
  ),
];

void main() {
  setUp(() => AppColors.applyPalette(AppPalette.defaultPalette));
  tearDown(() => AppColors.applyPalette(AppPalette.defaultPalette));

  group('UI-009 approved six palettes', () {
    test('ships exactly six palettes in the approved order', () {
      expect(AppPalette.all.map((p) => p.id).toList(),
          _approved.map((s) => s.id).toList());
      expect(AppPalette.all.map((p) => p.label).toList(),
          _approved.map((s) => s.label).toList());
    });

    for (final spec in _approved) {
      test('${spec.label}: exact id, label, primary and light background', () {
        final palette = AppPalette.all.firstWhere((p) => p.id == spec.id);
        expect(palette.label, spec.label);
        expect(palette.brand.toARGB32(), spec.brand.toARGB32());
        expect(palette.background.toARGB32(), spec.neutral.toARGB32());
      });

      test('${spec.label}: true pure-black AMOLED dark foundation + Liquid Glass',
          () {
        final palette = AppPalette.all.firstWhere((p) => p.id == spec.id);
        expect(palette.glass, isTrue);
        expect(palette.isAmoled, isTrue);
        expect(palette.darkBackground, const Color(0xFF000000));
        expect(palette.darkSurface, const Color(0xFF121212));
        expect(palette.darkSurfaceAlt, const Color(0xFF1C1C1E));
        expect(palette.darkSurfaceElevated, const Color(0xFF242426));
        expect(palette.dividerDark, const Color(0xFF292929));
        expect(palette.borderDark, const Color(0xFF303033));
      });
    }

    test('every approved palette is selectable and persisted by id', () async {
      for (final spec in _approved) {
        SharedPreferences.setMockInitialValues({'palette_id': spec.id});
        final provider = ThemeProvider();
        await Future<void>.delayed(const Duration(milliseconds: 10));

        expect(provider.palette.id, spec.id);
        expect(AppColors.palette.id, spec.id);
        expect(AppColors.brand, provider.palette.brand);
        expect(AppColors.background, provider.palette.background);
      }
    });

    test('appearance mode does not disturb the selected palette', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = ThemeProvider();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await provider.setPalette(AppPalette.orangeMilk);

      for (final mode in ThemeMode.values) {
        await provider.setThemeMode(mode);
        expect(provider.palette.id, 'orange_milk',
            reason: 'switching to $mode changed the palette');
      }
    });

    test('financial semantics remain identical across all six palettes', () {
      for (final spec in _approved) {
        final palette = AppPalette.all.firstWhere((p) => p.id == spec.id);
        expect(palette.chartPalette, contains(AppPalette.lightExpense));
        expect(palette.chartPalette, contains(AppPalette.lightIncome));
      }
      expect(AppColors.incomeColorFor(true), const Color(0xFF61D6A0));
      expect(AppColors.expenseColorFor(true), const Color(0xFFFF8993));
      expect(AppColors.warningColorFor(true), const Color(0xFFFFD166));
      expect(AppColors.infoColorFor(true), const Color(0xFF82BDFF));
    });

    test('default identity is Pastel', () {
      expect(AppPalette.defaultPalette.id, 'pastel');
      expect(AppPalette.byId(null).id, 'pastel');
      expect(AppPalette.byId('no_such_palette').id, 'pastel');
    });

    test('every palette id is unique', () {
      final ids = AppPalette.all.map((p) => p.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
    });
  });
}
