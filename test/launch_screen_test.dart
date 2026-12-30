import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:spendsense/providers/transaction_provider.dart';
import 'package:spendsense/screens/launch_screen.dart';
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_palette.dart';
import 'package:spendsense/widgets/pocket_burst_mark.dart';

/// UI-009 Pocket Burst 5E launch screen & gate tests.
void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  tearDown(() => AppColors.applyPalette(AppPalette.defaultPalette));

  testWidgets('launch screen paints PocketBurstMark and exact wordmark',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: SpendSenseLaunchScreen(fixedTimeMs: 2000)),
    );
    await tester.pump();

    expect(find.text('SpendSense'), findsOneWidget);
    expect(find.text('SMART MONEY PILOT'), findsOneWidget);
    expect(find.byType(PocketBurstMark), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the gate is bypassed in debug/test builds', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AppLaunchGate(child: Scaffold(body: Text('app-ready'))),
      ),
    );
    await tester.pump();

    expect(find.text('app-ready'), findsOneWidget);
    expect(find.byType(SpendSenseLaunchScreen), findsNothing);
  });

  testWidgets('forced gate holds the launch screen then reveals the app',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final transactions = TransactionProvider();
    await transactions.ready;

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: transactions),
        ],
        child: const MaterialApp(
          home: AppLaunchGate(
            forceShow: true,
            minimumDuration: Duration(milliseconds: 50),
            child: Scaffold(body: Text('app-ready')),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(SpendSenseLaunchScreen), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('app-ready'), findsOneWidget);
    expect(find.byType(SpendSenseLaunchScreen), findsNothing);
  });

  testWidgets('launch canvas stays pure #000000 regardless of selected palette',
      (tester) async {
    for (final palette in AppPalette.all) {
      AppColors.applyPalette(palette);
      await tester.pumpWidget(
        MaterialApp(
          home: SpendSenseLaunchScreen(
            key: ValueKey(palette.id),
            fixedTimeMs: 2000,
          ),
        ),
      );
      await tester.pump();

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(scaffold.backgroundColor, const Color(0xFF000000),
          reason: '${palette.id} launch canvas must stay pure black');
      expect(tester.takeException(), isNull, reason: palette.id);
    }
  });
}
