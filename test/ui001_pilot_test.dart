import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsense/providers/theme_provider.dart';
import 'package:spendsense/utils/app_effects.dart';
import 'package:spendsense/utils/app_icons.dart';
import 'package:spendsense/utils/category_style.dart';
import 'package:spendsense/widgets/app_svg_icon.dart';
import 'package:spendsense/widgets/floating_nav_bar.dart';
import 'package:spendsense/widgets/glass_card.dart';
import 'package:spendsense/widgets/icon_well.dart';
import 'package:spendsense/widgets/home_action_dock.dart';
import 'package:spendsense/widgets/quick_action_tile.dart';

/// UI-001 pilot invariants: the SVG family is really bundled, glass is
/// restrained to chrome, and reduced transparency removes it centrally.
/// Screenshot evidence lives in `ui001_home_capture_test.dart`.
Widget _app(Widget child, {bool reduced = false}) => MaterialApp(
      home: AppEffectsScope(
        reduceTransparency: reduced,
        child: Scaffold(body: child),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('bundled SVG family', () {
    test('every registered asset exists on disk', () {
      expect(AppIcons.all.length, 77);
      for (final asset in AppIcons.all) {
        expect(File(asset).existsSync(), isTrue, reason: asset);
      }
    });

    testWidgets('AppSvgIcon paints a bundled glyph', (tester) async {
      await tester.pumpWidget(_app(
        const AppSvgIcon(AppIcons.home, size: 20, color: Colors.red),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(AppSvgIcon), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AppSvgIcon honours its size under a tight 40dp well',
        (tester) async {
      // Regression (UI-001 screenshots): flutter_svg renders at the parent
      // size when the parent is tight, so a 20dp glyph in a 40dp well
      // painted at 40dp and overflowed the plate.
      await tester.pumpWidget(_app(
        const Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 40,
            height: 40,
            child: AppSvgIcon(AppIcons.document, size: 20),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byType(SvgPicture)),
        const Size(20, 20),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('IconWell paints the SVG equivalent of a Material icon',
        (tester) async {
      // UI-003: wells fed IconData migrate through svgForMaterialIcon;
      // unmapped glyphs (wifi) keep Material rendering.
      await tester.pumpWidget(_app(
        const IconWell(icon: Icons.person_outlined, color: Colors.blue),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(AppSvgIcon), findsOneWidget);
      expect(find.byIcon(Icons.person_outlined), findsNothing);

      await tester.pumpWidget(_app(
        const IconWell(icon: Icons.wifi_outlined, color: Colors.blue),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(AppSvgIcon), findsNothing);
      expect(find.byIcon(Icons.wifi_outlined), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('category mapping covers every picker category', () {
      for (final category in CategoryStyle.pickerCategories) {
        expect(CategoryStyle.svgFor(category), isNotNull, reason: category);
      }
      // Unknown categories keep the Material fallback by design.
      expect(CategoryStyle.svgFor('Zebra'), isNull);
    });
  });

  group('floating nav glass', () {
    const svgItems = [
      NavItem(Icons.home_rounded, 'Home', svgAsset: AppIcons.home),
      NavItem(Icons.settings_rounded, 'Cog', svgAsset: AppIcons.cog),
    ];

    testWidgets('backdrop blur present when transparency is allowed',
        (tester) async {
      await tester.pumpWidget(_app(
        const Align(
          alignment: Alignment.bottomCenter,
          child: FloatingNavBar(
            items: svgItems,
            currentIndex: 0,
            onTap: _noop,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(find.byType(AppSvgIcon), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('no blur and opaque fill when transparency is reduced',
        (tester) async {
      await tester.pumpWidget(_app(
        const Align(
          alignment: Alignment.bottomCenter,
          child: FloatingNavBar(
            items: svgItems,
            currentIndex: 0,
            onTap: _noop,
          ),
        ),
        reduced: true,
      ));
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Material fallback when an item has no svgAsset',
        (tester) async {
      await tester.pumpWidget(_app(
        const Align(
          alignment: Alignment.bottomCenter,
          child: FloatingNavBar(
            items: [NavItem(Icons.home_rounded, 'Home')],
            currentIndex: 0,
            onTap: _noop,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(AppSvgIcon), findsNothing);
      expect(find.byIcon(Icons.home_rounded), findsOneWidget);
    });
  });

  group('glass card sheen', () {
    testWidgets('sheen layer present by default, gone when reduced',
        (tester) async {
      Future<void> pumpSheen(bool reduced) async {
        await tester.pumpWidget(_app(
          const GlassCard(sheen: true, child: Text('card')),
          reduced: reduced,
        ));
        await tester.pump();
      }

      await pumpSheen(false);
      expect(
        find.descendant(
          of: find.byType(GlassCard),
          matching: find.byType(Stack),
        ),
        findsOneWidget,
      );

      await pumpSheen(true);
      expect(
        find.descendant(
          of: find.byType(GlassCard),
          matching: find.byType(Stack),
        ),
        findsNothing,
      );
    });
  });

  group('dock svg actions', () {
    testWidgets('svgAsset paints SVG, plain action keeps its Icon',
        (tester) async {
      await tester.pumpWidget(_app(
        HomeActionDock(
          actions: [
            QuickAction(
              label: 'Sync',
              icon: Icons.sync_rounded,
              svgAsset: AppIcons.refresh,
              onTap: () {},
            ),
            QuickAction(
              label: 'Home',
              icon: Icons.home_rounded,
              onTap: () {},
            ),
          ],
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(AppSvgIcon), findsOneWidget);
      expect(find.byIcon(Icons.home_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('reduce transparency preference', () {
    test('loads and persists through ThemeProvider', () async {
      SharedPreferences.setMockInitialValues({
        'reduce_transparency': true,
      });
      final provider = ThemeProvider();
      // `_load` is fire-and-forget from the constructor.
      for (var i = 0; i < 50 && !provider.reduceTransparency; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(provider.reduceTransparency, isTrue);

      await provider.setReduceTransparency(false);
      expect(provider.reduceTransparency, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('reduce_transparency'), isFalse);
    });
  });
}

void _noop(int _) {}
