import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_palette.dart';
import 'package:spendsense/widgets/app_compare_bars.dart';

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

  testWidgets('compares partial period against equivalent elapsed days only',
      (tester) async {
    await tester.pumpWidget(
      _host(const AppCompareBars(
        title: 'Weekly spend',
        axisLabels: ['M', 'T', 'W', 'T', 'F', 'S', 'S'],
        periods: [
          CompareBarsPeriod(
            id: 'this',
            label: 'This week',
            // 3 elapsed days: 100 + 0 + 200 = 300; avg over 3 days = 100 (NOT 300/7).
            // Remaining 4 days are null (future).
            valuesMinor: [10000, 0, 20000, null, null, null, null],
            bucketLabels: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
          ),
          CompareBarsPeriod(
            id: 'last',
            label: 'Last week',
            // First 3 days = 50 + 50 + 100 = 200 -> delta +₹100 vs same 3d.
            // Full week = 200 + 4000 = 4200 (must NOT corrupt same-days delta!).
            valuesMinor: [5000, 5000, 10000, 100000, 100000, 100000, 100000],
          ),
        ],
      )),
    );
    await tester.pumpAndSettle();

    expect(find.text('+₹100 vs same 3d'), findsOneWidget);
    expect(find.text('over 3 elapsed days'), findsOneWidget);
    expect(find.text('₹200'), findsWidgets); // biggest day
    expect(find.text('₹100'), findsWidgets); // daily average (300/3)
  });

  testWidgets('supports period switching, bar selection, and privacy masking',
      (tester) async {
    String? switchedTo;
    int? pickedBar;

    await tester.pumpWidget(
      _host(AppCompareBars(
        title: 'Spend',
        axisLabels: const ['M', 'T', 'W'],
        periods: const [
          CompareBarsPeriod(
            id: 'p1',
            label: 'Now',
            valuesMinor: [10000, 30000, 20000],
            bucketLabels: ['Mon', 'Tue', 'Wed'],
          ),
          CompareBarsPeriod(
            id: 'p2',
            label: 'Prev',
            valuesMinor: [5000, 15000, 10000],
            bucketLabels: ['Prev Mon', 'Prev Tue', 'Prev Wed'],
          ),
        ],
        onPeriodChanged: (id) => switchedTo = id,
        onBarSelected: (i) => pickedBar = i,
      )),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('M'));
    await tester.pumpAndSettle();
    expect(pickedBar, 0);

    await tester.tap(find.text('Prev'));
    await tester.pumpAndSettle();
    expect(switchedTo, 'p2');
    expect(find.textContaining('Prev Wed'), findsOneWidget);

    // Privacy mode hides all monetary text.
    await tester.pumpWidget(
      _host(const AppCompareBars(
        title: 'Spend',
        axisLabels: ['M', 'T'],
        hidden: true,
        periods: [
          CompareBarsPeriod(id: 'p1', label: 'Now', valuesMinor: [50000, 25000]),
        ],
      )),
    );
    await tester.pumpAndSettle();
    expect(find.text('₹500'), findsNothing);
    expect(find.text('₹250'), findsNothing);
  });
}
