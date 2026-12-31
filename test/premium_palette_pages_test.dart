import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:spendsense/main.dart';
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
import 'package:spendsense/screens/bills_screen.dart';
import 'package:spendsense/screens/budgets_screen.dart';
import 'package:spendsense/screens/cards_screen.dart';
import 'package:spendsense/screens/home_screen.dart';
import 'package:spendsense/screens/insights_screen.dart';
import 'package:spendsense/screens/recurring_screen.dart';
import 'package:spendsense/screens/settings_screen.dart';
import 'package:spendsense/screens/sound_settings_screen.dart';
import 'package:spendsense/screens/summary_screen.dart';
import 'package:spendsense/screens/transaction_details_screen.dart';
import 'package:spendsense/screens/typography_screen.dart';
import 'package:spendsense/screens/update_screen.dart';
import 'package:spendsense/screens/email_import_screen.dart';
import 'package:spendsense/screens/launch_screen.dart';
import 'package:spendsense/screens/voice_payment_screen.dart';
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_palette.dart';
import 'package:spendsense/widgets/app_expanding_search.dart';

/// Every screen, in both themes, under each of the 2026 premium palettes.
///
/// This is a render/integration sweep, not a pixel test: it boots each route
/// with real providers and a seeded ledger and fails on any layout exception
/// (including a RenderFlex overflow), missing provider, or plugin crash. The
/// point is to make "every page and tile" a mechanical check rather than a
/// manual tour.

TransactionModel _tx(
  String id,
  int rupees,
  String merchant,
  String category,
  int daysAgo, {
  TransactionType type = TransactionType.expense,
}) {
  final date = DateTime.now().subtract(Duration(days: daysAgo));
  return TransactionModel(
    id: id,
    amountMinor: rupees * 100,
    type: type,
    merchant: merchant,
    category: category,
    paymentMethod: 'UPI',
    date: date,
    time: '18:30',
    originalSms: '',
    isExcluded: false,
    source: 'Test',
    bank: 'HDFC Bank',
  );
}

List<TransactionModel> _demoLedger() => [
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

typedef ScreenEntry = (String, Widget);

List<ScreenEntry> _screens() {
  final transaction = _demoLedger().first;
  return [
    ('home', const HomeScreen()),
    ('shell', const MainNavigationShell()),
    ('activity', const ActivityScreen()),
    ('add-transaction', const AddTransactionScreen()),
    ('ai-settings', const AISettingsScreen()),
    ('appearance', const AppearanceScreen()),
    ('assistant-privacy', const AssistantPrivacyScreen()),
    ('assistant', const AssistantScreen()),
    ('auth', const AuthScreen()),
    ('bills', const BillsScreen()),
    ('budgets', const BudgetsScreen()),
    ('cards', const CardsScreen()),
    ('insights', const InsightsScreen()),
    ('recurring', const RecurringScreen()),
    ('settings', const SettingsScreen()),
    ('sound-settings', const SoundSettingsScreen()),
    ('summary', const SummaryScreen()),
    ('transaction-details', TransactionDetailsScreen(transaction: transaction)),
    ('typography', const TypographyScreen()),
    ('email-import', const EmailImportScreen()),
    ('launch', const SpendSenseLaunchScreen()),
    ('voice-payment', const VoicePaymentScreen()),
    ('update', const UpdateScreen()),
  ];
}

Future<void> _loadFonts() async {
  const families = <String, List<String>>{
    'Poppins': [
      'Poppins-Regular.ttf',
      'Poppins-Medium.ttf',
      'Poppins-SemiBold.ttf',
      'Poppins-Bold.ttf',
    ],
    // The shipped default face. Loading it keeps text metrics in this render
    // sweep close to the real app instead of the Ahem test fallback.
    'Inter': ['Inter-Variable.ttf'],
    'DotGothic16': ['DotGothic16-Regular.ttf'],
    'Space Grotesk': ['SpaceGrotesk-Variable.ttf'],
    'Outfit': ['Outfit-Variable.ttf'],
    'Geist': ['Geist-Regular.ttf', 'Geist-Light.ttf'],
    'Geist Mono': ['GeistMono-Regular.ttf', 'GeistMono-Medium.ttf'],
  };
  for (final entry in families.entries) {
    final loader = FontLoader(entry.key);
    for (final file in entry.value) {
      loader.addFont(rootBundle.load('assets/fonts/$file'));
    }
    await loader.load();
  }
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

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(permissions, (call) async => <int, int>{});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(connectivity, (call) async => 'wifi');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorage, (call) async {
      return switch (call.method) {
        'read' => null,
        'readAll' => <String, String>{},
        'containsKey' => false,
        _ => null,
      };
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(permissions, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(connectivity, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorage, null);
    AppColors.applyPalette(AppPalette.pastel);
  });

  final palettes = AppPalette.all;

  for (final palette in palettes) {
    for (final (dark, compact) in [
      (false, false),
      (true, false),
      if (palette == AppPalette.pastel) (false, true),
    ]) {
      testWidgets(
        '${palette.label} · ${dark ? 'dark' : 'light'} · ${compact ? '320dp at 200% · ' : ''}every screen renders',
        (tester) async {
          tester.view.physicalSize =
              compact ? const Size(960, 1920) : const Size(1080, 2280);
          if (compact) {
            tester.platformDispatcher.textScaleFactorTestValue = 2;
            addTearDown(
                tester.platformDispatcher.clearTextScaleFactorTestValue);
          }
          tester.view.devicePixelRatio = 3;
          addTearDown(tester.view.reset);

          SharedPreferences.setMockInitialValues({
            'sms_scan_start_date': DateTime.now().toIso8601String(),
            'theme_mode': dark ? 'dark' : 'light',
            'palette_id': palette.id,
            'salary_day_setup': true,
            'salary_day': 1,
            'name': 'Asha',
            'email': 'asha@example.com',
          });

          AppColors.applyPalette(palette);

          final transactions = TransactionProvider();
          await transactions.ready;
          transactions.debugSeed(_demoLedger());
          await transactions.setMonthlyBudgetMinor(4000000);

          final planner = PlannerProvider();
          await planner.ready;

          final theme = ThemeProvider();
          final app = const SpendSenseApp();

          final failures = <String>[];

          for (final (name, screen) in _screens()) {
            final errors = <FlutterErrorDetails>[];
            final previousOnError = FlutterError.onError;
            FlutterError.onError = errors.add;

            try {
              await tester.pumpWidget(
                MultiProvider(
                  providers: [
                    ChangeNotifierProvider.value(value: transactions),
                    ChangeNotifierProvider(create: (_) => AuthProvider()),
                    ChangeNotifierProvider(
                      create: (_) => PeriodProvider()..init(),
                    ),
                    ChangeNotifierProvider.value(value: theme),
                    ChangeNotifierProvider.value(value: planner),
                    ChangeNotifierProvider(create: (_) => UpdateProvider()),
                  ],
                  child: MaterialApp(
                    key: ValueKey('$name-${palette.id}-$dark'),
                    debugShowCheckedModeBanner: false,
                    theme: app.themeFor(
                      dark ? Brightness.dark : Brightness.light,
                      theme.fontPreset,
                    ),
                    home: screen,
                  ),
                ),
              );

              await tester.pump(const Duration(milliseconds: 300));
              await tester.pump(const Duration(seconds: 1));

              expect(AppColors.palette.id, palette.id);
              expect(Theme.of(tester.element(find.byWidget(screen))).brightness,
                  dark ? Brightness.dark : Brightness.light);

              // A visible search icon can still fail to expand if its
              // neighbours consume the field's minimum width.
              if (compact &&
                  const {'activity', 'bills', 'cards', 'recurring', 'settings'}
                      .contains(name)) {
                final search = find.byType(AppExpandingSearch);
                final trigger =
                    find.descendant(of: search, matching: find.byType(InkWell));
                expect(tester.getSize(trigger), const Size.square(48));
                await tester.tap(trigger);
                await tester.pump();
                await tester.pump(const Duration(milliseconds: 600));
                expect(find.byType(TextField), findsOneWidget);
                await tester.enterText(find.byType(TextField), 'test');
                await tester.pump(const Duration(milliseconds: 500));
                await tester.tap(find.bySemanticsLabel('Close search'));
                await tester.pump();
                await tester.pump(const Duration(milliseconds: 600));
                expect(find.byType(TextField), findsNothing);
              }

              // Walk the page: a first-viewport render never builds the rows
              // below the fold. Three flings exercise the rest of every long
              // list at the current palette and theme.
              for (var step = 0; step < 3; step++) {
                final scrollables = find.byType(Scrollable);
                if (scrollables.evaluate().isEmpty) break;
                await tester.fling(
                  scrollables.first,
                  const Offset(0, -700),
                  1500,
                );
                await tester.pump(const Duration(milliseconds: 600));
                await tester.pump(const Duration(milliseconds: 300));
              }
            } catch (error) {
              errors.add(FlutterErrorDetails(exception: error));
            } finally {
              FlutterError.onError = previousOnError;
              // Clear the binding's pending error so the next screen starts
              // from a clean slate.
              tester.takeException();
            }

            if (errors.isNotEmpty) {
              final first = errors.first;
              debugPrint('SCREEN FAILURE $name\n$first');
              failures.add('$name: ${first.exceptionAsString()}');
            }
          }

          expect(
            failures,
            isEmpty,
            reason: '${palette.label} · ${dark ? 'dark' : 'light'}',
          );
        },
      );
    }
  }
}
