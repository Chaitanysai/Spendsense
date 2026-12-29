import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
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
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_palette.dart';
import 'package:spendsense/widgets/app_page_route.dart';

/// UI-001 Home-pilot evidence capture.
///
/// Deterministic synthetic ledger (fixed amounts/merchants, relative days)
/// pumped through the real [SpendSenseApp] shell. Writes PNGs only when
/// `UI001_CAPTURE=1`; the output directory comes from `UI001_EVIDENCE_DIR`
/// (default `docs/design-review/ui001-pilot`), so the same test produces the
/// before set on the baseline and the after set on the pilot branch:
///
///   UI001_CAPTURE=1 UI001_EVIDENCE_DIR=.../before flutter test test/ui001_home_capture_test.dart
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

  // The enterprise harness only knew the Windows Flutter root, which made
  // every Material glyph a tofu box on this Linux host. Try the env root
  // first, then the known installs on both platforms.
  final roots = <String>[
    if (Platform.environment['FLUTTER_ROOT'] != null)
      Platform.environment['FLUTTER_ROOT']!,
    '/root/toolchains/flutter-3.47.8',
    'E:/tools/flutter-3.47.8/flutter',
  ];
  for (final root in roots) {
    // Flutter 3.47 ships MaterialIcons-Regular.otf (capitalized); older
    // Windows installs used the lowercase name. Accept either.
    File? file;
    for (final name in const [
      'MaterialIcons-Regular.otf',
      'materialicons-regular.otf',
    ]) {
      final candidate = File(
        '$root/bin/cache/artifacts/material_fonts/$name',
      );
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
  final ThemeProvider theme;
  final GlobalKey boundary = GlobalKey();
  _Harness(this.theme);
}

Future<_Harness> _pumpApp(
  WidgetTester tester, {
  required bool dark,
  Size logicalSize = const Size(390, 844),
  double textScale = 1.0,
  bool reduceTransparency = false,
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
    'reduce_transparency': reduceTransparency,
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
  final harness = _Harness(theme);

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

Directory _outDir() {
  final dir = Directory(
    Platform.environment['UI001_EVIDENCE_DIR'] ??
        'docs/design-review/ui001-pilot',
  );
  dir.createSync(recursive: true);
  return dir;
}

Future<void> _savePng(WidgetTester tester, _Harness h, String name) async {
  late ui.Image image;
  await tester.runAsync(() async {
    final object =
        h.boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    image = await object.toImage(pixelRatio: 2);
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    final file = File('${_outDir().path}/$name.png');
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
    'capture UI-001 home evidence (before/after)',
    (tester) async {
      final timings = <FrameTiming>[];
      void onTimings(List<FrameTiming> frames) => timings.addAll(frames);
      SchedulerBinding.instance.addTimingsCallback(onTimings);
      addTearDown(
          () => SchedulerBinding.instance.removeTimingsCallback(onTimings));

      // Light, top of Home.
      var h = await _pumpApp(tester, dark: false);
      expect(tester.takeException(), isNull, reason: 'light home threw');
      await _savePng(tester, h, 'home-light');

      // Light, scrolled: nav/dock glass over content.
      await tester.fling(
          find.byType(Scrollable).first, const Offset(0, -560), 1400);
      await _settle(tester);
      expect(tester.takeException(), isNull, reason: 'light scrolled threw');
      await _savePng(tester, h, 'home-light-scrolled');

      // Recent transactions feed (category glyphs, amounts, dividers).
      await tester.scrollUntilVisible(
        find.text('Blue Tokai'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await _settle(tester);
      expect(tester.takeException(), isNull, reason: 'light recent threw');
      await _savePng(tester, h, 'home-light-recent');

      // Dark, top + scrolled.
      await tester.pumpWidget(const SizedBox());
      h = await _pumpApp(tester, dark: true);
      expect(tester.takeException(), isNull, reason: 'dark home threw');
      await _savePng(tester, h, 'home-dark');
      await tester.fling(
          find.byType(Scrollable).first, const Offset(0, -560), 1400);
      await _settle(tester);
      await _savePng(tester, h, 'home-dark-scrolled');

      // Reduced transparency fallback (no-op on baseline, real on pilot).
      await tester.pumpWidget(const SizedBox());
      h = await _pumpApp(tester, dark: true, reduceTransparency: true);
      expect(tester.takeException(), isNull, reason: 'reduced home threw');
      await _savePng(tester, h, 'home-dark-reduced');

      // Large text.
      await tester.pumpWidget(const SizedBox());
      h = await _pumpApp(tester, dark: false, textScale: 1.3);
      expect(
        tester.takeException(),
        isNull,
        reason: 'light home @1.3x overflow',
      );
      await _savePng(tester, h, 'home-light-text13');

      // Small screen.
      await tester.pumpWidget(const SizedBox());
      h = await _pumpApp(
        tester,
        dark: false,
        logicalSize: const Size(320, 568),
      );
      expect(
        tester.takeException(),
        isNull,
        reason: 'light home 320dp overflow',
      );
      await _savePng(tester, h, 'home-light-small');

      // Frame timings collected during the flings above (test-binding
      // synthetic timings on the host; reported as-is, never fabricated).
      double avg(Duration Function(FrameTiming) pick) => timings.isEmpty
          ? -1
          : timings.map((t) => pick(t).inMicroseconds / 1000).reduce((a, b) => a + b) /
              timings.length;
      final report = {
        'frames': timings.length,
        'avgBuildMs': avg((t) => t.buildDuration),
        'avgRasterMs': avg((t) => t.rasterDuration),
        'avgTotalMs': avg((t) => t.totalSpan),
        'note':
            'flutter_test binding timings (software rendering); device frame '
            'times require a physical-device run',
      };
      File('${_outDir().path}/frame-timings.json')
          .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(report));
    },
    skip: Platform.environment['UI001_CAPTURE'] != '1',
  );
}
