import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:spendsense/providers/theme_provider.dart';
import 'package:spendsense/screens/appearance_screen.dart';
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_palette.dart';

/// UI-009 Appearance screen: 6-palette 2x3 miniature dashboard preview grid,
/// exact once-per-palette listing, persistence, no clipping at 1.0x/1.3x/1.6x.
void main() {
  setUp(() => AppColors.applyPalette(AppPalette.defaultPalette));
  tearDown(() => AppColors.applyPalette(AppPalette.defaultPalette));

  Future<ThemeProvider> pumpScreen(
    WidgetTester tester, {
    double textScale = 1.0,
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final provider = ThemeProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeProvider>.value(
        value: provider,
        child: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: const MaterialApp(home: AppearanceScreen()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    return provider;
  }

  testWidgets('all six approved palettes are listed exactly once', (tester) async {
    await pumpScreen(tester);

    final listed = <String, int>{};
    for (final palette in AppPalette.all) {
      listed[palette.id] = find.text(palette.label).evaluate().length;
    }

    expect(listed.length, 6);
    expect(listed.values.every((v) => v == 1), isTrue, reason: '$listed');
    expect(find.text('Colour palette'), findsOneWidget);
  });

  testWidgets('tapping Orange + Milk applies and persists it', (tester) async {
    final provider = await pumpScreen(tester);

    final finder = find.text('Orange + Milk');
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pump();

    expect(provider.palette.id, 'orange_milk');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('palette_id'), 'orange_milk');
  });

  testWidgets('palette names are fully visible at 1.0x and 1.3x', (tester) async {
    for (final scale in [1.0, 1.3]) {
      await pumpScreen(tester, textScale: scale);
      for (final palette in AppPalette.all) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: find.byType(AppearanceScreen),
            matching: find.text(palette.label),
          ),
        );
        expect(paragraph.didExceedMaxLines, isFalse,
            reason: '${palette.label} clipped at text scale $scale');
      }
    }
  });

  testWidgets('palette grid survives 1.6x and 2.0x text scales without overflow',
      (tester) async {
    for (final scale in [1.6, 2.0]) {
      await pumpScreen(tester, textScale: scale);
      final scrollable = find.byType(Scrollable).first;
      for (var i = 0; i < 8; i++) {
        await tester.drag(scrollable, const Offset(0, -260));
        await tester.pump();
        expect(tester.takeException(), isNull,
            reason: 'overflowed at scale $scale step $i');
      }
    }
  });
}
