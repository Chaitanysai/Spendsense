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
import 'package:spendsense/screens/activity_screen.dart';
import 'package:spendsense/screens/add_transaction_screen.dart';
import 'package:spendsense/screens/ai_settings_screen.dart';
import 'package:spendsense/screens/appearance_screen.dart';
import 'package:spendsense/screens/assistant_privacy_screen.dart';
import 'package:spendsense/screens/assistant_screen.dart';
import 'package:spendsense/screens/auth/auth_screen.dart';
import 'package:spendsense/screens/budgets_screen.dart';
import 'package:spendsense/screens/email_import_screen.dart';
import 'package:spendsense/screens/home_screen.dart';
import 'package:spendsense/screens/recurring_screen.dart';
import 'package:spendsense/screens/sound_settings_screen.dart';
import 'package:spendsense/screens/summary_screen.dart';
import 'package:spendsense/screens/transaction_details_screen.dart';
import 'package:spendsense/screens/typography_screen.dart';
import 'package:spendsense/screens/update_screen.dart';
import 'package:spendsense/screens/voice_payment_screen.dart';
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_palette.dart';
import 'package:spendsense/utils/app_typography.dart';
import 'package:spendsense/widgets/app_page_route.dart';

/// UI-003 all-screens capture (before = accepted baseline copy,
/// after = pilot branch). Deterministic synthetic ledger, real shell.
///
///   UI003_CAPTURE=1 UI003_EVIDENCE_DIR=.../ui003/after \
///     flutter test test/ui003_capture_test.dart
///
/// Captures at DPR 1.0 to keep the portable gallery archive small;
/// the same harness code runs against the baseline tree for “before”.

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

  final roots = <String>[
    if (Platform.environment['FLUTTER_ROOT'] != null)
      Platform.environment['FLUTTER_ROOT']!,
    '/root/toolchains/flutter-3.47.8',
    'E:/tools/flutter-3.47.8/flutter',
  ];
  for (final root in roots) {
    File? file;
    for (final name in const [
      'MaterialIcons-Regular.otf',
      'materialicons-regular.otf',
    ]) {
      final candidate =
          File('$root/bin/cache/artifacts/material_fonts/$name');
      if (candidate.existsSync()) {
        file = candidate;
        break;
      }
    }
    if (file != null) {
      final icons = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
      await icons.load();
      break;
    }
  }
}

class _Harness {
  final GlobalKey boundary = GlobalKey();
}

Future<_Harness> _pumpApp(
  WidgetTester tester, {
  required bool dark,
  Size logicalSize = const Size(390, 844),
  double textScale = 1.0,
  bool reduceTransparency = false,
  bool empty = false,
}) async {
  tester.view.physicalSize = logicalSize;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final now = DateTime.now();
  SharedPreferences.setMockInitialValues({
    if (!empty) 'sms_scan_start_date': now.toIso8601String(),
    'theme_mode': dark ? 'dark' : 'light',
    'palette_id': AppPalette.premiumBlue.id,
    'salary_day_setup': true,
    'salary_day': 1,
    'name': 'Asha',
    'email': 'asha@example.com',
    'reduce_transparency': reduceTransparency,
  });

  final transactions = TransactionProvider();
  await transactions.ready;
  final planner = PlannerProvider();
  await planner.ready;
  if (!empty) {
    transactions.debugSeed(_ledger());
    await transactions.setMonthlyBudgetMinor(4000000);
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
  }

  final theme = ThemeProvider();
  final harness = _Harness();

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
  await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)));
  await tester.pump();
}

Directory _outDir() {
  final dir = Directory(
    Platform.environment['UI003_EVIDENCE_DIR'] ??
        'docs/design-review/ui003/screens',
  );
  dir.createSync(recursive: true);
  return dir;
}

Future<void> _savePng(WidgetTester tester, _Harness h, String name) async {
  late ui.Image image;
  await tester.runAsync(() async {
    final object =
        h.boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    image = await object.toImage(pixelRatio: 1);
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    final file = File('${_outDir().path}/$name.png');
    await file.writeAsBytes(bytes.buffer.asUint8List());
  });
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await _settle(tester);
}

Future<void> _pushShot(
  WidgetTester tester,
  _Harness h,
  Widget screen,
  Type screenType,
  String name,
) async {
  Navigator.of(tester.element(find.byType(HomeScreen)))
      .push(AppPageRoute(builder: (_) => screen));
  await _settle(tester);
  expect(tester.takeException(), isNull, reason: '$name threw');
  await _savePng(tester, h, name);
  Navigator.of(tester.element(find.byType(screenType))).pop();
  await _settle(tester);
}

Future<void> _tabsAndSecondary(
  WidgetTester tester,
  _Harness h, {
  required String theme,
  bool secondary = true,
  bool darkSubset = false,
}) async {
  // Five shell tabs.
  await _savePng(tester, h, 'home-$theme');
  for (final (label, file) in [
    ('BILLS', 'bills'),
    ('INSIGHTS', 'insights'),
    ('CARDS', 'cards'),
    ('SETTINGS', 'settings'),
  ]) {
    await _openTab(tester, label);
    expect(tester.takeException(), isNull, reason: '$file-$theme threw');
    await _savePng(tester, h, '$file-$theme');
  }
  await _openTab(tester, 'HOME');
  if (!secondary) return;

  final pushes = <(Widget, Type, String)>[
    (const ActivityScreen(), ActivityScreen, 'activity'),
    (const BudgetsScreen(), BudgetsScreen, 'budgets'),
    (const RecurringScreen(), RecurringScreen, 'recurring'),
    (const SummaryScreen(), SummaryScreen, 'summary'),
    (
      TransactionDetailsScreen(transaction: _ledger().first),
      TransactionDetailsScreen,
      'details'
    ),
    (const AppearanceScreen(), AppearanceScreen, 'appearance'),
    (const TypographyScreen(), TypographyScreen, 'typography'),
    (const SoundSettingsScreen(), SoundSettingsScreen, 'sound'),
    (const AISettingsScreen(), AISettingsScreen, 'ai-settings'),
    (const AssistantScreen(), AssistantScreen, 'assistant'),
    (
      const AssistantPrivacyScreen(),
      AssistantPrivacyScreen,
      'assistant-privacy'
    ),
    (const EmailImportScreen(), EmailImportScreen, 'email-import'),
    (const VoicePaymentScreen(), VoicePaymentScreen, 'voice-payment'),
    (const UpdateScreen(), UpdateScreen, 'update'),
  ];
  for (final (screen, type, file) in pushes) {
    if (darkSubset &&
        !const {'activity', 'budgets', 'appearance', 'details'}
            .contains(file)) {
      continue;
    }
    await _pushShot(tester, h, screen, type, '$file-$theme');
  }
}

Future<void> _shotAuth(WidgetTester tester, {required bool dark}) async {
  SharedPreferences.setMockInitialValues({
    'theme_mode': dark ? 'dark' : 'light',
    'palette_id': AppPalette.premiumBlue.id,
  });
  AppColors.applyPalette(AppPalette.premiumBlue);
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthProvider()),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: const SpendSenseApp().themeFor(
            dark ? Brightness.dark : Brightness.light,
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
  expect(tester.takeException(), isNull, reason: 'auth threw');
  await tester.runAsync(() async {
    final object =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await object.toImage(pixelRatio: 1);
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    final file =
        File('${_outDir().path}/auth-${dark ? 'dark' : 'light'}.png');
    await file.writeAsBytes(bytes.buffer.asUint8List());
  });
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

  testWidgets(
    'capture UI-003 all-screen evidence',
    (tester) async {
      // ── Light: tabs + every secondary screen + Add sheet ──
      var h = await _pumpApp(tester, dark: false);
      expect(tester.takeException(), isNull, reason: 'light shell threw');
      await _tabsAndSecondary(tester, h, theme: 'light');

      // Add transaction sheet (modal) + keyboard state.
      await tester.tap(find.byType(FloatingActionButton));
      await _settle(tester);
      expect(find.byType(AddTransactionScreen), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'add sheet threw');
      await _savePng(tester, h, 'add-transaction-light');
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await _settle(tester);
      await _savePng(tester, h, 'add-transaction-keyboard');
      tester.view.viewInsets = FakeViewPadding.zero;
      Navigator.of(tester.element(find.byType(AddTransactionScreen))).pop();
      await _settle(tester);

      // Scrolled Home.
      await tester.fling(
          find.byType(Scrollable).first, const Offset(0, -560), 1400);
      await _settle(tester);
      await _savePng(tester, h, 'home-light-scrolled');

      // ── Dark: tabs + subset ──
      await tester.pumpWidget(const SizedBox());
      h = await _pumpApp(tester, dark: true);
      expect(tester.takeException(), isNull, reason: 'dark shell threw');
      await _tabsAndSecondary(
        tester,
        h,
        theme: 'dark',
        darkSubset: true,
      );
      await tester.tap(find.byType(FloatingActionButton));
      await _settle(tester);
      expect(tester.takeException(), isNull, reason: 'dark add sheet threw');
      await _savePng(tester, h, 'add-transaction-dark');
      Navigator.of(tester.element(find.byType(AddTransactionScreen))).pop();
      await _settle(tester);

      // ── Reduced transparency (dark) ──
      await tester.pumpWidget(const SizedBox());
      h = await _pumpApp(tester, dark: true, reduceTransparency: true);
      expect(tester.takeException(), isNull, reason: 'reduced threw');
      await _savePng(tester, h, 'home-dark-reduced');
      await _openTab(tester, 'SETTINGS');
      await _savePng(tester, h, 'settings-dark-reduced');

      // ── Large text ──
      await tester.pumpWidget(const SizedBox());
      h = await _pumpApp(tester, dark: false, textScale: 1.3);
      expect(tester.takeException(), isNull, reason: 'text13 threw');
      await _savePng(tester, h, 'home-light-text13');
      await _openTab(tester, 'SETTINGS');
      await _savePng(tester, h, 'settings-light-text13');

      // ── Small screen ──
      await tester.pumpWidget(const SizedBox());
      h = await _pumpApp(
        tester,
        dark: false,
        logicalSize: const Size(320, 568),
      );
      expect(tester.takeException(), isNull, reason: 'small threw');
      await _savePng(tester, h, 'home-light-small');
      await _openTab(tester, 'INSIGHTS');
      await _savePng(tester, h, 'insights-light-small');

      // ── Empty ledger ──
      await tester.pumpWidget(const SizedBox());
      h = await _pumpApp(tester, dark: false, empty: true);
      expect(tester.takeException(), isNull, reason: 'empty threw');
      await _savePng(tester, h, 'home-light-empty');

      // ── Auth standalone ──
      await tester.pumpWidget(const SizedBox());
      await _shotAuth(tester, dark: false);
      await tester.pumpWidget(const SizedBox());
      await _shotAuth(tester, dark: true);
    },
    skip: Platform.environment['UI003_CAPTURE'] != '1',
  );
}
