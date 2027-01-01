import 'dart:ui' show SemanticsAction;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendsense/models/transaction_model.dart';
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_palette.dart';
import 'package:spendsense/utils/app_spacing.dart';
import 'package:spendsense/widgets/animated_progress_bar.dart';
import 'package:spendsense/widgets/app_button.dart';
import 'package:spendsense/widgets/cycle_hero.dart';
import 'package:spendsense/widgets/segmented_pill_bar.dart';
import 'package:spendsense/widgets/transaction_type_toggle.dart';

Widget host(Widget child,
        {bool dark = false, double scale = 1, bool rtl = false}) =>
    MaterialApp(
      theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
      home: Scaffold(
          body: MediaQuery(
        data: MediaQueryData(
            disableAnimations: true, textScaler: TextScaler.linear(scale)),
        child: Directionality(
          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          child: Center(child: SizedBox(width: 280, child: child)),
        ),
      )),
    );

void main() {
  tearDown(() => AppColors.applyPalette(AppPalette.defaultPalette));

  for (final palette in AppPalette.all) {
    for (final dark in [false, true]) {
      final label = "${palette.label} ${dark ? 'AMOLED' : 'light'}";
      test('$label preserves meaning and contrast', () {
        AppColors.applyPalette(AppPalette.defaultPalette);
        final base = AppTokens.forBrightness(dark);
        AppColors.applyPalette(palette);
        final t = AppTokens.forBrightness(dark);
        for (final role in [
          'income',
          'expense',
          'refund',
          'transfer',
          'incomeSurface',
          'expenseSurface',
          'incomeOnSurface',
          'expenseOnSurface'
        ]) {
          expect(t.toMap()[role], base.toMap()[role], reason: role);
        }
        if (dark) expect(t.background, const Color(0xff000000));
        for (final pair in [
          (t.incomeOnSurface, t.incomeSurface),
          (t.expenseOnSurface, t.expenseSurface),
          (t.refund, t.surface),
          (t.transfer, t.surface),
          (AppColors.navSelectedInkFor(dark), t.selected),
          (AppColors.navIdleInkFor(dark), AppColors.navBackdropFor(dark)),
          (AppColors.fabInkFor(dark), AppColors.fabFillFor(dark)),
          (palette.resolvedLightHeroInk, palette.resolvedLightHeroFill),
        ]) {
          expect(AppColors.contrastRatio(pair.$1, pair.$2),
              greaterThanOrEqualTo(4.5),
              reason: pair.toString());
        }
        expect(
            AppColors.contrastRatio(
                AppColors.overrunBarFor(dark),
                dark
                    ? AppPalette.amoledSurfaceAlt
                    : palette.resolvedLightHeroFill),
            greaterThanOrEqualTo(3));
        for (final selected in [true, false]) {
          expect(
              AppColors.contrastRatio(
                  AppColors.comparisonBarFor(dark, selected: selected),
                  t.surface),
              greaterThanOrEqualTo(3));
        }
      });

      testWidgets('$label compact controls grow at 200% text', (tester) async {
        AppColors.applyPalette(palette);
        TransactionType? selected;
        await tester.pumpWidget(host(
            SingleChildScrollView(
                child: Column(children: [
              TransactionTypeToggle(
                  isIncome: false, onSelect: (v) => selected = v),
              AppPrimaryButton(
                  label: 'Save transaction changes', onPressed: () {}),
              AppGhostButton(
                  label: 'Cancel and return to Activity', onPressed: () {}),
            ])),
            dark: dark,
            scale: 2));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byType(AppPrimaryButton)).height,
            greaterThanOrEqualTo(AppSpacing.buttonHeight));
        expect(tester.getSize(find.byType(AppGhostButton)).height,
            greaterThanOrEqualTo(AppSpacing.touchTarget));
        await tester.tap(find.text('Income'));
        expect(selected, TransactionType.income);
      });
    }
  }

  for (final rtl in [false, true]) {
    testWidgets('Segment hit bounds and label positions, RTL=$rtl',
        (tester) async {
      int selected = 0;
      await tester.pumpWidget(host(
          StatefulBuilder(
              builder: (context, setState) => SegmentedTrackControl<int>(
                    expand: true,
                    segments: const [
                      PillSegment(value: 0, label: 'Cards'),
                      PillSegment(value: 1, label: 'Donut')
                    ],
                    selected: selected,
                    onSelect: (v) => setState(() => selected = v),
                  )),
          rtl: rtl));
      final face = find.byKey(const Key('segmented-active-pill'));
      final target = find.byType(SegmentedTrackControl<int>);
      final bounds = tester.getRect(target);
      expect(bounds.height, 48);
      expect(tester.getSize(face).height, 36);
      final donut = tester.getCenter(find.text('Donut'));
      expect(tester.getCenter(face).dx,
          closeTo(tester.getCenter(find.text('Cards')).dx, 0.5));
      await tester.tapAt(Offset(donut.dx, bounds.top + 1));
      await tester.pumpAndSettle();
      expect(selected, 1);
      expect(tester.getCenter(find.text('Donut')), donut);
      expect(tester.getCenter(face).dx, closeTo(donut.dx, 0.5));
      expect(
          tester
              .getSemantics(find.bySemanticsLabel('Donut'))
              .getSemanticsData()
              .hasAction(SemanticsAction.tap),
          isTrue);
    });
  }

  testWidgets(
      'Masked cycle removes the progress value and overspend disclosure',
      (tester) async {
    Widget hero(bool visible) => host(CycleHero(
          periodLabel: '1 – 31 Dec',
          periodEnd: DateTime(2026, 12, 31),
          spentMinor: 2730600,
          incomeMinor: 6500000,
          budgetMinor: 2000000,
          transactionCount: 4,
          topCategory: 'Travel',
          visible: visible,
          onToggleVisibility: () {},
          onSetBudget: () {},
        ));
    await tester.pumpWidget(hero(true));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<AnimatedProgressBar>(find.byType(AnimatedProgressBar))
            .semanticValue,
        '137%');
    await tester.pumpWidget(hero(false));
    expect(find.byType(AnimatedProgressBar), findsNothing);
    expect(find.text('Over budget'), findsNothing);
    expect(find.text('Budget status'), findsOneWidget);
  });
}
