import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:spendsense/main.dart';
import 'package:spendsense/models/recurring_plan.dart';
import 'package:spendsense/models/transaction_model.dart';
import 'package:spendsense/providers/auth_provider.dart';
import 'package:spendsense/providers/period_provider.dart';
import 'package:spendsense/providers/planner_provider.dart';
import 'package:spendsense/providers/theme_provider.dart';
import 'package:spendsense/providers/transaction_provider.dart';
import 'package:spendsense/providers/update_provider.dart';
import 'package:spendsense/screens/add_transaction_screen.dart';
import 'package:spendsense/screens/auth/auth_screen.dart';
import 'package:spendsense/screens/budgets_screen.dart';
import 'package:spendsense/screens/home_screen.dart';
import 'package:spendsense/screens/recurring_screen.dart';
import 'package:spendsense/screens/summary_screen.dart';
import 'package:spendsense/screens/transaction_details_screen.dart';
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_palette.dart';
import 'package:spendsense/utils/app_typography.dart';
import 'package:spendsense/widgets/app_page_route.dart';

TransactionModel _tx(
  String id,
  int rupees,
  String merchant,
  String category,
  int daysAgo, {
  TransactionType type = TransactionType.expense,
}) =>
    TransactionModel(
      id: id,
      amountMinor: rupees * 100,
      type: type,
      merchant: merchant,
      category: category,
      paymentMethod: 'UPI',
      date: DateTime.now().subtract(Duration(days: daysAgo)),
      time: '18:30',
      originalSms: '',
      isExcluded: false,
      source: 'Test',
      bank: 'HDFC Bank',
    );

List<TransactionModel> _ledger() => [
      _tx('1', 420, 'Blue Tokai', 'Food', 0),
      _tx('2', 78, 'Metro Card', 'Travel', 0),
      _tx('3', 649, 'Netflix', 'Entertainment', 1),
      _tx('4', 1240, 'Nature Basket', 'Food', 2),
      _tx('5', 2199, 'FabIndia', 'Shopping', 3),
      _tx('6', 500, 'HP Petrol', 'Fuel', 4),
      _tx('7', 2850, 'Airtel Broadband', 'Bills', 6),
      _tx('8', 12000, 'Rent', 'Bills', 9),
      _tx('9', 4500, 'Zara', 'Shopping', 12),
      _tx('10', 65000, 'Salary', 'Income', 2, type: TransactionType.income),
    ];

Future<void> _loadFonts() async {
  final inter = FontLoader('Inter')
    ..addFont(rootBundle.load('assets/fonts/Inter-Variable.ttf'));
  await inter.load();
  final poppins = FontLoader('Poppins');
  for (final f in const [
    'Poppins-Regular.ttf',
    'Poppins-Medium.ttf',
    'Poppins-SemiBold.ttf',
    'Poppins-Bold.ttf',
  ]) {
    poppins.addFont(rootBundle.load('assets/fonts/$f'));
  }
  await poppins.load();

  final root =
      Platform.environment['FLUTTER_ROOT'] ?? 'E:/tools/flutter-3.47.8/flutter';
  final file = File(
    '$root/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
  );
  if (file.existsSync()) {
    final icons = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    await icons.load();
  }
}

class _Harness {
  final TransactionProvider transactions;
  final ThemeProvider theme;
  final PlannerProvider planner;
  final GlobalKey boundary = GlobalKey();
  _Harness(this.transactions, this.theme, this.planner);
}

Future<_Harness> _pumpApp(
  WidgetTester tester, {
  required bool dark,
  Size logicalSize = const Size(390, 844),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = logicalSize * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);

  final now = DateTime.now();
  SharedPreferences.setMockInitialValues({
    'sms_scan_start_date': now.toIso8601String(),
    'theme_mode': dark ? 'dark' : 'light',
    'palette_id': AppPalette.premiumBlue.id,
    'salary_day_setup': true,
    'salary_day': 1,
    'name': 'Asha',
    'email': 'asha@example.com',
  });

  final transactions = TransactionProvider();
  await transactions.ready;
  transactions.debugSeed(_ledger());
  await transactions.setMonthlyBudgetMinor(4000000);

  final planner = PlannerProvider();
  await planner.ready;
  await planner.addPlan(
    RecurringPlan.create(
      id: 'bill_internet',
      title: 'Airtel Fiber',
      amountMinor: 119900,
      category: 'Bills',
      frequency: PlanFrequency.monthly,
      nextDue: now.add(const Duration(days: 3)),
    ),
  );
  await planner.addPlan(
    RecurringPlan.create(
      id: 'bill_power',
      title: 'BESCOM Electricity',
      amountMinor: 245000,
      category: 'Bills',
      frequency: PlanFrequency.monthly,
      nextDue: now.add(const Duration(days: 6)),
    ),
  );

  final theme = ThemeProvider();
  final harness = _Harness(transactions, theme, planner);

  await tester.pumpWidget(
    MediaQuery.fromView(
      view: tester.view,
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: RepaintBoundary(
            key: harness.boundary,
            child: MultiProvider(
              providers: [
                ChangeNotifierProvider.value(value: transactions),
                ChangeNotifierProvider(create: (_) => AuthProvider()),
                ChangeNotifierProvider(create: (_) => PeriodProvider()..init()),
                ChangeNotifierProvider.value(value: theme),
                ChangeNotifierProvider.value(value: planner),
                ChangeNotifierProvider(create: (_) => UpdateProvider()),
              ],
              child: const SpendSenseApp(),
            ),
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
  return harness;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
  await tester.pump(const Duration(milliseconds: 900));
}

Future<void> _savePng(WidgetTester tester, _Harness h, String name) async {
  late ui.Image image;
  await tester.runAsync(() async {
    final object =
        h.boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    image = await object.toImage(pixelRatio: 2);
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    final file = File('docs/design-review/enterprise-fintech/screens/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes.buffer.asUint8List());
  });
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await _settle(tester);
}

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await _loadFonts();
  });

  const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
  const connectivity = MethodChannel('dev.fluttercommunity.plus/connectivity');
  const secureStorage =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

  final secureData = <String, String>{};
  setUp(() {
    AppPageRoute.debugResetInFlight();
    secureData.clear();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        permissions, (call) async => <int, int>{});
    messenger.setMockMethodCallHandler(connectivity, (call) async => 'wifi');
    messenger.setMockMethodCallHandler(secureStorage, (call) async {
      final args = (call.arguments as Map?)?.cast<String, dynamic>() ?? {};
      final key = args['key'] as String?;
      return switch (call.method) {
        'write' => (() {
            if (key != null && args['value'] != null) {
              secureData[key] = args['value'] as String;
            }
            return null;
          })(),
        'read' => key == null ? null : secureData[key],
        'delete' => key == null ? null : secureData.remove(key),
        'deleteAll' => (() {
            secureData.clear();
            return null;
          })(),
        'readAll' => Map<String, String>.from(secureData),
        'containsKey' => key != null && secureData.containsKey(key),
        _ => null,
      };
    });
  });

  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(permissions, null);
    messenger.setMockMethodCallHandler(connectivity, null);
    messenger.setMockMethodCallHandler(secureStorage, null);
    AppColors.applyPalette(AppPalette.defaultPalette);
  });

  testWidgets('capture enterprise fintech screenshots (light & dark)',
      (tester) async {
    // 1. Light mode: all primary tabs + modal add + pushed routes
    final light = await _pumpApp(tester, dark: false);
    await _savePng(tester, light, 'light-home');

    // Add Transaction modal sheet from Home FAB while FAB is visible and idle
    await tester.tap(find.byType(FloatingActionButton));
    await _settle(tester);
    expect(find.byType(AddTransactionScreen), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'add-transaction threw');
    await _savePng(tester, light, 'light-add-transaction');

    // Verify D1: tapping the top Category pill opens the category picker sheet
    await tester.tap(find.text('Food').first);
    await _settle(tester);
    expect(find.text('Choose category'), findsOneWidget);
    await tester.tap(find.text('Shopping').last);
    await _settle(tester);
    expect(find.text('Choose category'), findsNothing);
    expect(find.text('Shopping'), findsWidgets);

    Navigator.of(tester.element(find.byType(AddTransactionScreen))).pop();
    await _settle(tester);

    await tester.fling(
        find.byType(Scrollable).first, const Offset(0, -560), 1400);
    await _settle(tester);
    await _savePng(tester, light, 'light-home-scrolled');

    for (final tab in const [
      ('BILLS', 'light-bills'),
      ('INSIGHTS', 'light-insights'),
      ('CARDS', 'light-cards'),
      ('SETTINGS', 'light-settings'),
    ]) {
      await _openTab(tester, tab.$1);
      expect(tester.takeException(), isNull, reason: '${tab.$2} threw');
      await _savePng(tester, light, tab.$2);
      if (tab.$1 == 'INSIGHTS') {
        await tester.fling(
            find.byType(Scrollable).first, const Offset(0, -560), 1400);
        await _settle(tester);
        await _savePng(tester, light, 'light-insights-scrolled');
      }
    }

    await _openTab(tester, 'HOME');

    // Pushed Activity screen via See all
    await tester.scrollUntilVisible(
      find.text('See all'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(
      tester.element(find.text('See all')),
      alignment: 0.5,
    );
    await _settle(tester);
    await tester.tap(find.text('See all'));
    await _settle(tester);
    expect(tester.takeException(), isNull, reason: 'activity threw');
    await _savePng(tester, light, 'light-activity');
    Navigator.of(tester.element(find.text('Activity'))).pop();
    await _settle(tester);

    // Pushed Prepare a payment screen via Home dock
    await tester.scrollUntilVisible(
      find.text('Prepare a payment'),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(
      tester.element(find.text('Prepare a payment')),
      alignment: 0.5,
    );
    await _settle(tester);
    await tester.tap(find.text('Prepare a payment'));
    await _settle(tester);
    expect(tester.takeException(), isNull, reason: 'voice-payment threw');
    await _savePng(tester, light, 'light-voice-payment');
    Navigator.of(tester.element(find.text('Prepare a payment').last)).pop();
    await _settle(tester);

    // Secondary light screens: Budgets, Recurring, Summary, TransactionDetails
    for (final entry in <String, Widget>{
      'light-budgets': const BudgetsScreen(),
      'light-recurring': const RecurringScreen(),
      'light-summary': const SummaryScreen(),
      'light-transaction-details':
          TransactionDetailsScreen(transaction: _ledger().first),
    }.entries) {
      Navigator.of(tester.element(find.byType(HomeScreen)))
          .push(AppPageRoute(builder: (_) => entry.value));
      await _settle(tester);
      expect(tester.takeException(), isNull, reason: '${entry.key} threw');
      await _savePng(tester, light, entry.key);
      Navigator.of(tester.element(find.byWidget(entry.value))).pop();
      await _settle(tester);
    }

    // 2. Dark mode: all primary tabs + Add modal + Activity + Voice Payment
    await tester.pumpWidget(const SizedBox());
    final dark = await _pumpApp(tester, dark: true);
    await _savePng(tester, dark, 'dark-home');

    await tester.tap(find.byType(FloatingActionButton));
    await _settle(tester);
    expect(find.byType(AddTransactionScreen), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'dark-add-transaction threw');
    await _savePng(tester, dark, 'dark-add-transaction');
    Navigator.of(tester.element(find.byType(AddTransactionScreen))).pop();
    await _settle(tester);

    for (final tab in const [
      ('BILLS', 'dark-bills'),
      ('INSIGHTS', 'dark-insights'),
      ('CARDS', 'dark-cards'),
      ('SETTINGS', 'dark-settings'),
    ]) {
      await _openTab(tester, tab.$1);
      expect(tester.takeException(), isNull, reason: '${tab.$2} threw');
      await _savePng(tester, dark, tab.$2);
    }

    await _openTab(tester, 'HOME');
    await tester.scrollUntilVisible(
      find.text('See all'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(
      tester.element(find.text('See all')),
      alignment: 0.5,
    );
    await _settle(tester);
    await tester.tap(find.text('See all'));
    await _settle(tester);
    expect(tester.takeException(), isNull, reason: 'dark-activity threw');
    await _savePng(tester, dark, 'dark-activity');
    Navigator.of(tester.element(find.text('Activity'))).pop();
    await _settle(tester);

    await tester.scrollUntilVisible(
      find.text('Prepare a payment'),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(
      tester.element(find.text('Prepare a payment')),
      alignment: 0.5,
    );
    await _settle(tester);
    await tester.tap(find.text('Prepare a payment'));
    await _settle(tester);
    expect(tester.takeException(), isNull, reason: 'dark-voice-payment threw');
    await _savePng(tester, dark, 'dark-voice-payment');

    // AuthScreen (standalone light)
    await tester.pumpWidget(const SizedBox());
    final authBoundary = GlobalKey();
    AppColors.applyPalette(AppPalette.premiumBlue);
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2;
    await tester.pumpWidget(
      RepaintBoundary(
        key: authBoundary,
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AuthProvider()),
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: const SpendSenseApp().themeFor(
              Brightness.light,
              FontPreset.standard,
            ),
            home: const AuthScreen(),
          ),
        ),
      ),
    );
    await tester.runAsync(() => precacheImage(
          const AssetImage('assets/icons/app_icon.png'),
          tester.element(find.byType(AuthScreen)),
        ));
    await _settle(tester);
    expect(tester.takeException(), isNull, reason: 'light-auth threw');
    await tester.runAsync(() async {
      final obj = authBoundary.currentContext!.findRenderObject()!
          as RenderRepaintBoundary;
      final img = await obj.toImage(pixelRatio: 2);
      final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
      final file =
          File('docs/design-review/enterprise-fintech/screens/light-auth.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes.buffer.asUint8List());
    });
  });

  testWidgets('small screen (320x568) and large text scale (1.6x) check',
      (tester) async {
    await _pumpApp(
      tester,
      dark: false,
      logicalSize: const Size(320, 568),
      textScale: 1.6,
    );
    expect(tester.takeException(), isNull, reason: 'home 320dp @ 1.6x overflow');

    for (final tab in const ['BILLS', 'INSIGHTS', 'CARDS', 'SETTINGS']) {
      await _openTab(tester, tab);
      expect(tester.takeException(), isNull,
          reason: '$tab 320dp @ 1.6x overflow');
    }
  });
}
