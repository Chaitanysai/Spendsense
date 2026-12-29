import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_palette.dart';
import 'package:spendsense/widgets/app_donut_chart.dart';

Widget _host(Widget child, {double width = 380}) {
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(width: width, child: child),
        ),
      ),
    ),
  );
}

void main() {
  setUp(() => AppColors.applyPalette(AppPalette.pastel));
  tearDown(() => AppColors.applyPalette(AppPalette.defaultPalette));

  testWidgets('renders fl_chart PieChart with exact total and legend sync',
      (tester) async {
    String? selected;
    await tester.pumpWidget(
      _host(
        AppDonutChart(
          slices: const [
            DonutCategorySlice(label: 'Food', amountMinor: 30000),
            DonutCategorySlice(label: 'Shopping', amountMinor: 70000),
          ],
          totalLabel: 'Spent',
          onSelect: (v) => selected = v,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PieChart), findsOneWidget);
    expect(find.text('₹1,000'), findsOneWidget);
    expect(find.text('Spent'), findsOneWidget);

    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    expect(selected, 'Food');
    expect(find.text('30%'), findsWidgets);

    // Tapping again clears selection back to total.
    await tester.tap(find.text('Food').last);
    await tester.pumpAndSettle();
    expect(selected, isNull);
    expect(find.text('Spent'), findsOneWidget);
  });

  testWidgets('handles empty, single category, and very small segments',
      (tester) async {
    await tester.pumpWidget(_host(const AppDonutChart(slices: [])));
    expect(find.text('No spending to chart yet'), findsOneWidget);

    await tester.pumpWidget(
      _host(const AppDonutChart(
        slices: [
          DonutCategorySlice(label: 'Rent', amountMinor: 1000000),
          DonutCategorySlice(label: 'Tea', amountMinor: 100),
        ],
      )),
    );
    await tester.pumpAndSettle();
    expect(find.text('<1%'), findsOneWidget);
    expect(find.byType(PieChart), findsOneWidget);
  });

  testWidgets('groups past maxVisibleSlices without losing total and expands Other',
      (tester) async {
    await tester.pumpWidget(
      _host(AppDonutChart(
        maxVisibleSlices: 3,
        slices: [
          for (var i = 0; i < 5; i++)
            DonutCategorySlice(label: 'Cat $i', amountMinor: (5 - i) * 10000),
        ],
      )),
    );
    await tester.pumpAndSettle();
    // Total = 500 + 400 + 300 + 200 + 100 = 1500
    expect(find.text('₹1,500'), findsOneWidget);
    expect(find.text('Other (3)'), findsOneWidget);

    await tester.tap(find.text('Other (3)'));
    await tester.pumpAndSettle();
    expect(find.text('Cat 4'), findsOneWidget);
    expect(find.text('Group small categories'), findsOneWidget);
  });

  testWidgets('negative values render honest signed fallback instead of PieChart',
      (tester) async {
    await tester.pumpWidget(
      _host(const AppDonutChart(
        slices: [
          DonutCategorySlice(label: 'Shopping', amountMinor: 50000),
          DonutCategorySlice(label: 'Refund', amountMinor: -20000),
        ],
      )),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PieChart), findsNothing);
    expect(find.textContaining('refunds or negative adjustments'), findsOneWidget);
    expect(find.text('₹300'), findsOneWidget);
  });

  testWidgets('hidden privacy masks center, legend, and semantics',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(const AppDonutChart(
        hidden: true,
        slices: [DonutCategorySlice(label: 'Food', amountMinor: 55500)],
      )),
    );
    await tester.pumpAndSettle();
    expect(find.text('₹555'), findsNothing);
    expect(find.text('••••'), findsWidgets);
    handle.dispose();
  });
}
