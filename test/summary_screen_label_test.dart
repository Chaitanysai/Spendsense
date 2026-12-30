import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:spendsense/main.dart';
import 'package:spendsense/models/transaction_model.dart';
import 'package:spendsense/providers/period_provider.dart';
import 'package:spendsense/providers/planner_provider.dart';
import 'package:spendsense/providers/theme_provider.dart';
import 'package:spendsense/providers/transaction_provider.dart';
import 'package:spendsense/screens/summary_screen.dart';
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_palette.dart';
import 'package:spendsense/utils/formatters.dart';

TransactionModel _expense(String id, int rupees, String category) {
  return TransactionModel(
    id: id,
    amountMinor: rupees * 100,
    type: TransactionType.expense,
    merchant: '$category merchant',
    category: category,
    paymentMethod: 'UPI',
    date: DateTime.now(),
    time: '12:00',
    originalSms: '',
    isExcluded: false,
    source: 'Test',
    bank: 'HDFC Bank',
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  tearDown(() {
    AppColors.applyPalette(AppPalette.pastel);
  });

  testWidgets(
      'SummaryScreen distinguishes top-3 donut total from total spending',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({
      'sms_scan_start_date': DateTime.now().toIso8601String(),
      'theme_mode': 'dark',
      'palette_id': AppPalette.pastel.id,
      'salary_day_setup': true,
      'salary_day': 1,
    });
    AppColors.applyPalette(AppPalette.pastel);

    final transactions = TransactionProvider();
    await transactions.ready;
    // 5 categories: top 3 = 10000 + 5000 + 3000 = 18000; other 2 = 2000; total = 20000.
    transactions.debugSeed([
      _expense('1', 10000, 'Bills'),
      _expense('2', 5000, 'Food'),
      _expense('3', 3000, 'Shopping'),
      _expense('4', 1200, 'Travel'),
      _expense('5', 800, 'Fuel'),
    ]);

    final planner = PlannerProvider();
    await planner.ready;
    final theme = ThemeProvider();
    const app = SpendSenseApp();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: transactions),
          ChangeNotifierProvider(create: (_) => PeriodProvider()..init()),
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: planner),
        ],
        child: MaterialApp(
          theme: app.themeFor(Brightness.dark, theme.fontPreset),
          home: const SummaryScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Top 3 categories'), findsOneWidget);
    expect(find.text('Top 3 total'), findsOneWidget);
    expect(
      find.text(
        '${Formatters.currency.format(1800000)} of '
        '${Formatters.currency.format(2000000)} total spent '
        '(${Formatters.currency.format(200000)} other). '
        'Percentages show share of top 3.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('SummaryScreen omits other-categories caption when <= 3 exist',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({
      'sms_scan_start_date': DateTime.now().toIso8601String(),
      'theme_mode': 'light',
      'palette_id': AppPalette.pastel.id,
      'salary_day_setup': true,
      'salary_day': 1,
    });
    AppColors.applyPalette(AppPalette.pastel);

    final transactions = TransactionProvider();
    await transactions.ready;
    transactions.debugSeed([
      _expense('1', 5000, 'Bills'),
      _expense('2', 2000, 'Food'),
    ]);

    final planner = PlannerProvider();
    await planner.ready;
    final theme = ThemeProvider();
    const app = SpendSenseApp();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: transactions),
          ChangeNotifierProvider(create: (_) => PeriodProvider()..init()),
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: planner),
        ],
        child: MaterialApp(
          theme: app.themeFor(Brightness.light, theme.fontPreset),
          home: const SummaryScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Top 2 categories'), findsOneWidget);
    expect(find.text('Top 2 total'), findsOneWidget);
    expect(find.textContaining('Percentages show share of top'), findsNothing);
  });
}
