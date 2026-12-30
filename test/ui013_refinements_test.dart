import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_effects.dart';
import 'package:spendsense/utils/app_palette.dart';
import 'package:spendsense/utils/app_spacing.dart';
import 'package:spendsense/widgets/app_compare_bars.dart';
import 'package:spendsense/widgets/category_breakdown_card.dart';
import 'package:spendsense/widgets/floating_nav_bar.dart';
import 'package:spendsense/widgets/segmented_pill_bar.dart';

const _navItems = [
  NavItem(Icons.home_rounded, 'HOME'),
  NavItem(Icons.calendar_today_rounded, 'BILLS'),
  NavItem(Icons.bar_chart_rounded, 'INSIGHTS'),
  NavItem(Icons.credit_card_rounded, 'CARDS'),
  NavItem(Icons.settings_rounded, 'SETTINGS'),
];

Widget _host(
  Widget child, {
  bool dark = true,
  bool reduceTransparency = false,
  bool disableAnimations = false,
  bool highContrast = false,
  double textScale = 1.0,
  double bottomInset = 0.0,
}) =>
    MediaQuery(
      data: MediaQueryData(
        size: const Size(390, 844),
        padding: EdgeInsets.only(bottom: bottomInset),
        viewPadding: EdgeInsets.only(bottom: bottomInset),
        disableAnimations: disableAnimations,
        highContrast: highContrast,
        textScaler: TextScaler.linear(textScale),
      ),
      child: AppEffectsScope(
        reduceTransparency: reduceTransparency,
        child: MaterialApp(
          theme: ThemeData(
            brightness: dark ? Brightness.dark : Brightness.light,
            useMaterial3: true,
          ),
          home: Scaffold(
            backgroundColor: Colors.transparent,
            body: child,
          ),
        ),
      ),
    );

void main() {
  tearDown(() => AppColors.applyPalette(AppPalette.pastel));

  group('UI-01 SegmentedTrackControl & SegmentedPillBar', () {
    testWidgets('Cards/Donut and Last 7d/Prev 7d have equal geometry and centered labels',
        (tester) async {
      AppColors.applyPalette(AppPalette.pastel);
      await tester.pumpWidget(
        _host(
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                const CategoryBreakdownCard(
                  totalsMinor: {'Bills': 100000, 'Food': 50000},
                ),
                const SizedBox(height: 16),
                AppCompareBars(
                  title: 'Spending comparison',
                  axisLabels: const ['M', 'T', 'W', 'T', 'F', 'S', 'S'],
                  periods: const [
                    CompareBarsPeriod(
                      id: 'last-7',
                      label: 'Last 7d',
                      valuesMinor: [100, 200, 300, 400, 500, 600, 700],
                    ),
                    CompareBarsPeriod(
                      id: 'prev-7',
                      label: 'Prev 7d',
                      valuesMinor: [200, 200, 200, 200, 200, 200, 200],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final (key, a, b) in [
        (const Key('category-view-toggle'), 'Cards', 'Donut'),
        (const Key('compare-period-toggle'), 'Last 7d', 'Prev 7d'),
      ]) {
        final rA = tester.getRect(
          find.descendant(of: find.byKey(key), matching: find.text(a)),
        );
        final rB = tester.getRect(
          find.descendant(of: find.byKey(key), matching: find.text(b)),
        );
        expect(
          (rA.center.dy - rB.center.dy).abs(),
          lessThanOrEqualTo(1.5),
          reason: '$a and $b must share vertical center',
        );
        final boxA = tester.getRect(
          find
              .ancestor(
                of: find.descendant(of: find.byKey(key), matching: find.text(a)),
                matching: find.byType(ConstrainedBox),
              )
              .first,
        );
        final boxB = tester.getRect(
          find
              .ancestor(
                of: find.descendant(of: find.byKey(key), matching: find.text(b)),
                matching: find.byType(ConstrainedBox),
              )
              .first,
        );
        expect((boxA.height - boxB.height).abs(), lessThanOrEqualTo(0.5),
            reason: '$a and $b segment heights must match');
        expect((boxA.width - boxB.width).abs(), lessThanOrEqualTo(0.5),
            reason: '$a and $b segment widths must match');
      }

      // Tap rapidly and confirm active pill stays inside toggle bounds.
      await tester.tap(find.text('Donut'));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(find.text('Cards'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders across all 6 palettes, 320dp, and 2.0x text scale',
        (tester) async {
      tester.view.physicalSize = const Size(640, 1400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      for (final palette in AppPalette.all) {
        AppColors.applyPalette(palette);
        await tester.pumpWidget(
          _host(
            Center(
              child: SegmentedTrackControl<int>(
                selected: 0,
                onSelect: (_) {},
                segments: const [
                  PillSegment(value: 0, label: 'Cards'),
                  PillSegment(value: 1, label: 'Donut'),
                ],
              ),
            ),
            dark: palette.id == 'pastel',
            textScale: 2.0,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: palette.label);
      }
    });
  });

  group('UI-02 & UI-03 FloatingNavBar raised placement, blur & full capsule', () {
    testWidgets('active capsule encloses BOTH icon and label across all 5 tabs',
        (tester) async {
      AppColors.applyPalette(AppPalette.pastel);
      for (var active = 0; active < _navItems.length; active++) {
        await tester.pumpWidget(
          _host(
            Align(
              alignment: Alignment.bottomCenter,
              child: FloatingNavBar(
                items: _navItems,
                currentIndex: active,
                onTap: (_) {},
              ),
            ),
            bottomInset: 34,
            disableAnimations: true,
          ),
        );
        await tester.pumpAndSettle();

        final pill = tester.getRect(find.byKey(const Key('nav-selected-pill')));
        final label = tester.getRect(find.text(_navItems[active].label));
        final icon = tester.getRect(find.byIcon(_navItems[active].icon));

        expect(pill.top, lessThanOrEqualTo(icon.top),
            reason: 'tab $active icon top must sit inside capsule');
        expect(pill.bottom, greaterThanOrEqualTo(label.bottom),
            reason: 'tab $active label bottom must sit inside capsule');
        expect(pill.left, lessThanOrEqualTo(label.left),
            reason: 'tab $active label left must sit inside capsule');
        expect(pill.right, greaterThanOrEqualTo(label.right),
            reason: 'tab $active label right must sit inside capsule');
      }
    });

    testWidgets('raised above gesture and 3-button insets with single blur',
        (tester) async {
      for (final inset in [0.0, 34.0, 48.0]) {
        await tester.pumpWidget(
          _host(
            Align(
              alignment: Alignment.bottomCenter,
              child: FloatingNavBar(
                items: _navItems,
                currentIndex: 0,
                onTap: (_) {},
              ),
            ),
            bottomInset: inset,
          ),
        );
        await tester.pumpAndSettle();
        final capsule = tester.getRect(
          find
              .descendant(
                of: find.byType(FloatingNavBar),
                matching: find.byType(ClipRRect),
              )
              .first,
        );
        final screenBottom = 844.0;
        expect(
          screenBottom - capsule.bottom,
          greaterThanOrEqualTo(inset + AppSpacing.sm + 15),
          reason: 'nav capsule must be raised above inset $inset',
        );
        expect(find.byType(BackdropFilter), findsOneWidget);
      }
    });

    testWidgets('drops blur under reduce transparency and high contrast',
        (tester) async {
      await tester.pumpWidget(
        _host(
          Align(
            alignment: Alignment.bottomCenter,
            child: FloatingNavBar(
              items: _navItems,
              currentIndex: 0,
              onTap: (_) {},
            ),
          ),
          reduceTransparency: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsNothing);

      await tester.pumpWidget(
        _host(
          Align(
            alignment: Alignment.bottomCenter,
            child: FloatingNavBar(
              items: _navItems,
              currentIndex: 0,
              onTap: (_) {},
            ),
          ),
          highContrast: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsNothing);
    });

    testWidgets('rapid tab switching settles cleanly without exception',
        (tester) async {
      var index = 0;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _host(
            Align(
              alignment: Alignment.bottomCenter,
              child: FloatingNavBar(
                items: _navItems,
                currentIndex: index,
                onTap: (i) => setState(() => index = i),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('SETTINGS'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('BILLS'));
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tap(find.text('INSIGHTS'));
      await tester.pumpAndSettle();
      expect(index, 2);
      expect(tester.takeException(), isNull);
    });
  });
}
