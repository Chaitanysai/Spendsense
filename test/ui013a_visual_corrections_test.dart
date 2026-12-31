import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:spendsense/config/update_config.dart';
import 'package:spendsense/main.dart';
import 'package:spendsense/models/update_manifest.dart';
import 'package:spendsense/providers/auth_provider.dart';
import 'package:spendsense/providers/period_provider.dart';
import 'package:spendsense/providers/planner_provider.dart';
import 'package:spendsense/providers/theme_provider.dart';
import 'package:spendsense/providers/transaction_provider.dart';
import 'package:spendsense/providers/update_provider.dart';
import 'package:spendsense/services/update_platform.dart';
import 'package:spendsense/services/update_service.dart';
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_palette.dart';
import 'package:spendsense/utils/app_typography.dart';
import 'package:spendsense/widgets/app_compare_bars.dart';
import 'package:spendsense/widgets/category_breakdown_card.dart';
import 'package:spendsense/widgets/floating_nav_bar.dart';
import 'package:spendsense/widgets/home_update_banner.dart';
import 'package:spendsense/widgets/segmented_pill_bar.dart';

const _appId = 'com.example.spendsense';
const _cert =
    '42c8f8765597ae0fd7c430346d1778d6f13557349577321cc8a1e798cb20d367';

class _NoopPlatform implements UpdatePlatform {
  @override
  Future<ApkInfo?> inspectApk(String apkPath) async => null;
  @override
  Future<bool> canRequestPackageInstalls() async => true;
  @override
  Future<void> openInstallPermissionSettings() async {}
  @override
  Future<void> installApk(String apkPath) async {}
}

class _NoopTransport implements ManifestTransport {
  @override
  Future<String> get(Uri uri, {required Duration timeout}) async => '{}';
}

UpdateProvider _makeUpdate({
  required UpdateUiState state,
  String version = '2.3.1',
  int build = 58,
  UpdateCheckStatus status = UpdateCheckStatus.optional,
}) {
  final p = UpdateProvider(
    service: UpdateService(
      config: UpdateConfig(
        manifestUri: Uri.parse('https://updates.example.com/manifest.json'),
        appId: _appId,
        pinnedCertSha256: _cert,
        approvedHosts: const {'updates.example.com'},
        downloadTimeout: const Duration(seconds: 2),
      ),
      transport: _NoopTransport(),
      platform: _NoopPlatform(),
      clientFactory: http.Client.new,
    ),
    installedVersionLoader: () async =>
        AppVersion.tryParse('2.3.0', buildNumber: 57)!,
  );
  p.installed = AppVersion.tryParse('2.3.0', buildNumber: 57)!;
  p.manifest = UpdateManifest(
    schemaVersion: 1,
    appId: _appId,
    latest: AppVersion.tryParse(version, buildNumber: build)!,
    minimum: AppVersion.tryParse('2.0.28', buildNumber: 0)!,
    downloadUrl: Uri.parse(
      'https://updates.example.com/releases/spendsense-$version+$build.apk',
    ),
    releaseNotes: const ['Bug fixes and UI polish.'],
    sha256: 'a' * 64,
    signingCertSha256: _cert,
    publishedAt: DateTime.utc(2026, 12, 30, 10, 0),
  );
  p.state = state;
  p.lastStatus = status;
  return p;
}

Future<void> _pumpHomeWithUpdate(
  WidgetTester tester, {
  required UpdateProvider update,
  required Key appKey,
  bool dark = true,
  bool accessibleNavigation = false,
  bool disableAnimations = false,
  double topInset = 44,
}) async {
  SharedPreferences.setMockInitialValues({
    'sms_scan_start_date': DateTime.now().toIso8601String(),
    'theme_mode': dark ? 'dark' : 'light',
    'palette_id': AppPalette.pastel.id,
    'salary_day_setup': true,
    'salary_day': 1,
    'name': 'Asha',
    'email': 'asha@example.com',
  });
  AppColors.applyPalette(AppPalette.pastel);
  AppTypography.active = FontPreset.standard;
  final tx = TransactionProvider();
  await tx.ready;
  final planner = PlannerProvider();
  await planner.ready;
  final theme = ThemeProvider();
  await theme.setPalette(AppPalette.pastel);
  await theme.setThemeMode(dark ? ThemeMode.dark : ThemeMode.light);

  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        size: const Size(390, 844),
        devicePixelRatio: 2.0,
        padding: EdgeInsets.only(top: topInset, bottom: 24),
        viewPadding: EdgeInsets.only(top: topInset, bottom: 24),
        accessibleNavigation: accessibleNavigation,
        disableAnimations: disableAnimations,
      ),
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: tx),
          ChangeNotifierProvider(create: (_) => AuthProvider()),
          ChangeNotifierProvider(create: (_) => PeriodProvider()..init()),
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: planner),
          ChangeNotifierProvider.value(value: update),
        ],
        child: MaterialApp(
          key: appKey,
          theme: const SpendSenseApp()
              .themeFor(Brightness.light, FontPreset.standard),
          darkTheme: const SpendSenseApp()
              .themeFor(Brightness.dark, FontPreset.standard),
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          home: const MainNavigationShell(),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 320));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (call) async => 'wifi',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (call) async => 1,
    );
  });

  tearDown(() => AppColors.applyPalette(AppPalette.pastel));

  group('UI-013A Correction 1 — uniform pill geometry', () {
    testWidgets('Cards/Donut and Last 7d/Prev 7d share identical track height',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: const SpendSenseApp()
              .themeFor(Brightness.dark, FontPreset.standard),
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [
                  CategoryBreakdownCard(
                    totalsMinor: {'Bills': 100000, 'Food': 50000},
                  ),
                  SizedBox(height: 16),
                  AppCompareBars(
                    title: 'Spending comparison',
                    axisLabels: ['M', 'T', 'W', 'T', 'F', 'S', 'S'],
                    periods: [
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
        ),
      );
      await tester.pumpAndSettle();

      final catToggle =
          tester.getRect(find.byKey(const Key('category-view-toggle')));
      final cmpToggle =
          tester.getRect(find.byKey(const Key('compare-period-toggle')));
      expect(
        (catToggle.height - cmpToggle.height).abs(),
        lessThanOrEqualTo(0.5),
        reason: 'Cards/Donut and Last 7d/Prev 7d tracks must match in height',
      );
    });

    testWidgets(
        'SegmentedPillBar enforces consistent heights across short/long labels',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SegmentedPillBar<int>(
                selected: 0,
                onSelect: (_) {},
                segments: const [
                  PillSegment(value: 0, label: 'All'),
                  PillSegment(value: 1, label: 'Expenses'),
                  PillSegment(value: 2, label: 'Income'),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final hAll = tester
          .getSize(
            find.ancestor(
              of: find.text('All'),
              matching: find.byType(AnimatedContainer),
            ),
          )
          .height;
      final hExp = tester
          .getSize(
            find.ancestor(
              of: find.text('Expenses'),
              matching: find.byType(AnimatedContainer),
            ),
          )
          .height;
      expect((hAll - hExp).abs(), lessThanOrEqualTo(0.5));
      expect(tester.takeException(), isNull);
    });
  });

  group('UI-013A Correction 2 — floating top overlay toast & 5s countdown', () {
    testWidgets('overlay does not displace Home dashboard sections',
        (tester) async {
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      final hidden = _makeUpdate(state: UpdateUiState.upToDate);
      await _pumpHomeWithUpdate(
        tester,
        update: hidden,
        appKey: const ValueKey('home-no-banner'),
      );
      final headerYWithout = tester.getTopLeft(find.text('Hi, Asha!')).dy;
      final quickYWithout = tester.getTopLeft(find.text('Add expense')).dy;

      final shown = _makeUpdate(state: UpdateUiState.available);
      await _pumpHomeWithUpdate(
        tester,
        update: shown,
        appKey: const ValueKey('home-with-banner'),
      );
      final headerYWith = tester.getTopLeft(find.text('Hi, Asha!')).dy;
      final quickYWith = tester.getTopLeft(find.text('Add expense')).dy;
      final toastRect =
          tester.getRect(find.byKey(const Key('home-update-banner')));

      expect(headerYWith, equals(headerYWithout),
          reason: 'floating overlay must not shift Home header');
      expect(quickYWith, equals(quickYWithout),
          reason: 'floating overlay must not shift Quick Actions');
      expect(toastRect.top, greaterThanOrEqualTo(44.0),
          reason: 'floating overlay must respect status-bar safe area');
      expect(find.byType(BackdropFilter), findsOneWidget,
          reason: 'toast must not add a second BackdropFilter layer');
    });

    testWidgets(
        '5s countdown shrinks progress bar and auto-dismisses without permanently hiding update',
        (tester) async {
      final update = _makeUpdate(state: UpdateUiState.available);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: update,
          child: const MaterialApp(
            home: Scaffold(
              body: Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: HomeUpdateBanner(),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final barFinder = find.byKey(const Key('home-update-countdown-bar'));
      final fillFinder = find.descendant(
        of: barFinder,
        matching: find.byType(ColoredBox),
      );
      expect(barFinder, findsOneWidget);
      final w0 = tester.getSize(fillFinder).width;

      await tester.pump(const Duration(seconds: 1));
      final w1 = tester.getSize(fillFinder).width;
      expect(w1, lessThan(w0));

      await tester.pump(const Duration(seconds: 2));
      final w3 = tester.getSize(fillFinder).width;
      expect(w3, lessThan(w1));

      // Complete 5s countdown + exit transition.
      await tester.pump(const Duration(seconds: 2, milliseconds: 500));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home-update-banner')), findsNothing);
      // Critical contract: timer expiration MUST NOT permanently dismiss!
      expect(update.isBannerDismissed, isFalse);
      expect(update.showHomeBanner, isTrue);

      // Rebuilding ordinary Home widgets must not replay the expired toast.
      update.installed = AppVersion.tryParse('2.3.0', buildNumber: 57)!;
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: update,
          child: const MaterialApp(
            home: Scaffold(
              body: Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: HomeUpdateBanner(),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-update-banner')), findsNothing);
    });

    testWidgets('pauses 5s timer under accessibleNavigation and app pause',
        (tester) async {
      final update = _makeUpdate(state: UpdateUiState.available);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(accessibleNavigation: true),
          child: ChangeNotifierProvider.value(
            value: update,
            child: const MaterialApp(
              home: Scaffold(body: HomeUpdateBanner()),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(seconds: 6));
      expect(find.byKey(const Key('home-update-banner')), findsOneWidget,
          reason: 'accessibleNavigation must pause auto-dismiss timer');

      // Lifecycle pause test
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: update,
          child: const MaterialApp(
            key: ValueKey('lifecycle-toast'),
            home: Scaffold(body: HomeUpdateBanner()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 6));
      expect(find.byKey(const Key('home-update-banner')), findsOneWidget,
          reason: 'app backgrounding must pause auto-dismiss timer');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });

    testWidgets('swipe up dismisses cleanly without Dismissible exception',
        (tester) async {
      final update = _makeUpdate(state: UpdateUiState.available);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: update,
          child: const MaterialApp(
            home: Scaffold(
              body: Column(
                children: [HomeUpdateBanner()],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await tester.fling(
        find.byKey(const Key('home-update-banner')),
        const Offset(0, -300),
        1000,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('home-update-banner')), findsNothing);
      expect(update.isBannerDismissed, isTrue);
    });

    testWidgets('required update has no countdown, no dismiss, stays visible',
        (tester) async {
      final update = _makeUpdate(
        state: UpdateUiState.available,
        status: UpdateCheckStatus.required,
      );
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: update,
          child: const MaterialApp(
            home: Scaffold(body: HomeUpdateBanner()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const Key('home-update-countdown-bar')), findsNothing);
      expect(find.byKey(const Key('home-update-dismiss')), findsNothing);
      await tester.pump(const Duration(seconds: 7));
      expect(find.byKey(const Key('home-update-banner')), findsOneWidget);
    });
  });

  group('UI-013A Correction 3 — minimal bottom blur & single BackdropFilter',
      () {
    testWidgets('uses sigma <= 3.0 and whisper scrim tint', (tester) async {
      final navFile =
          File('lib/widgets/floating_nav_bar.dart').readAsStringSync();
      expect(AppColors.navBlurSigma, 2.5);
      expect(navFile, isNot(contains('alpha: dark ? 0.72')));
      expect(navFile, isNot(contains('alpha: dark ? 0.36')));

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            backgroundColor: Colors.transparent,
            body: Align(
              alignment: Alignment.bottomCenter,
              child: FloatingNavBar(
                items: [
                  NavItem(Icons.home_rounded, 'HOME'),
                  NavItem(Icons.calendar_today_rounded, 'BILLS'),
                  NavItem(Icons.bar_chart_rounded, 'INSIGHTS'),
                  NavItem(Icons.credit_card_rounded, 'CARDS'),
                  NavItem(Icons.settings_rounded, 'SETTINGS'),
                ],
                currentIndex: 0,
                onTap: _noop,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsOneWidget);
      final filter = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
      expect(filter.filter, ui.ImageFilter.blur(sigmaX: 2.5, sigmaY: 2.5));
    });
  });
}

void _noop(int _) {}
