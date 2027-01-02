import 'package:spendsense/utils/startup_trace.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'services/auto_sync_settings.dart';
import 'services/email/gmail_email_source.dart';
import 'services/ledger_lock.dart';
import 'services/work_manager_bridge.dart';

import 'firebase_options.dart';
import 'providers/transaction_provider.dart';
import 'providers/auto_sync_controller.dart';
import 'providers/auth_provider.dart';
import 'providers/period_provider.dart';
import 'providers/planner_provider.dart';
import 'providers/sound_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/update_provider.dart';

import 'services/app_check/app_check_bootstrap.dart';
import 'services/sound_service.dart';

import 'screens/auth/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/launch_screen.dart';
import 'screens/bills_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/add_transaction_screen.dart';
import 'screens/insights_screen.dart';
import 'screens/cards_screen.dart';

import 'utils/app_colors.dart';
import 'utils/app_effects.dart';
import 'utils/app_icons.dart';
import 'utils/app_spacing.dart';
import 'utils/app_typography.dart';
import 'widgets/app_background.dart';
import 'widgets/app_svg_icon.dart';
import 'widgets/fade_indexed_stack.dart';
import 'widgets/floating_nav_bar.dart';
import 'widgets/page_entry.dart';
import 'widgets/sound_scope.dart';

/// 🔥 SpendSense 2.0: Local-First, Offline Personal Expense Tracker
///
/// API keys are never bundled with the app: they come from --dart-define
/// (CI/development) or from the in-app AI settings, which persist them in
/// platform-encrypted storage on the user's device.
void main() async {
  StartupTrace.mark('dartMain');
  final binding = WidgetsFlutterBinding.ensureInitialized();
  if (StartupTrace.enabled) {
    binding.waitUntilFirstFrameRasterized.then((_) {
      StartupTrace.mark('firstFrameRasterized');
    });
  }

  final authReady = StartupTrace.measure('firebase', _initializeFirebase);

  runApp(
    // Sound is a garnish that any screen may emit, so it is published above the
    // whole app. `SoundScope` is intentionally outside `MultiProvider`: widgets
    // resolve it without subscribing, and its absence is a valid, silent state
    // (which is what keeps widget tests free of audio hardware).
    SoundScope(
      provider: SoundProvider(),
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => TransactionProvider()),
          ChangeNotifierProxyProvider<TransactionProvider, AutoSyncController>(
            create: (ctx) => AutoSyncController(
              transactions: ctx.read<TransactionProvider>(),
            ),
            update: (ctx, tx, previous) =>
                previous ?? AutoSyncController(transactions: tx),
          ),
          ChangeNotifierProvider(create: (_) => AuthProvider()),
          ChangeNotifierProvider(create: (_) => PeriodProvider()..init()),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          // Budgets, bills and recurring plans. Persisted encrypted with the
          // ledger key; never part of the transaction ledger itself.
          ChangeNotifierProvider(create: (_) => PlannerProvider()),
          // Loads the installed version and performs one silent, non-blocking
          // manifest check when OTA_MANIFEST_URL was supplied at build time.
          ChangeNotifierProvider(create: (_) => UpdateProvider()..init()),
        ],
        child: SpendSenseApp(authReady: authReady),
      ),
    ),
  );
}

/// Starts Firebase for the platform from `lib/firebase_options.dart`.
///
/// Sign-in is the only feature that needs it, so a failure here is logged and
/// swallowed: the app still opens, records and reports from the local ledger
/// instead of dying on launch (for example on a platform with no Firebase app
/// registered, or with no network on first run).
Future<void> _initializeFirebase() async {
  if (Firebase.apps.isEmpty) {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    } catch (error) {
      debugPrint(
        'Firebase did not start (${error.runtimeType}); running offline-only.',
      );
      return;
    }
  }

  try {
    await AppCheckBootstrap.shared.ensureActivated();
  } catch (error) {
    // App Check is fail-closed once enforcement is enabled, so a failure is
    // never replaced by a debug provider. Keep startup working so the local
    // ledger still opens; cloud features may be unavailable.
    debugPrint(
      'App Check did not start (${error.runtimeType}); '
      'cloud features may be unavailable.',
    );
  }
}

/// Headless background entrypoint invoked by Android WorkManager when the app
/// process is backgrounded, locked, killed, or restarted.
///
/// Safety guarantees:
///  * Acquires the cross-engine / cross-process [PlatformLedgerLock] inside
///    [TransactionProvider] before any ledger read-modify-write.
///  * Re-checks persisted config, owner binding, permissions, consent, and
///    network availability — never launches interactive UI or prompts.
///  * Reports an explicit outcome string back to `AutoSyncWorker` so Android
///    applies backoff retries only for transient conditions.
@pragma('vm:entry-point')
Future<void> autoSyncBackgroundMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  const workerChannel = MethodChannel('spendsense/auto_sync_worker');
  String outcome = 'failed';
  TransactionProvider? tx;
  AutoSyncController? autoSync;
  try {
    final args = await workerChannel.invokeMapMethod<String, dynamic>(
      'getWorkerArgs',
    );
    final source = args?['source'] as String?;
    if (source != 'sms' && source != 'gmail') {
      outcome = 'disabled';
    } else {
      final store = AutoSyncStore();
      final config = await store.loadConfig();
      final enabled = source == 'sms'
          ? config.effectiveSmsInterval.isEnabled
          : config.effectiveGmailInterval.isEnabled;
      if (!enabled) {
        await AndroidWorkManagerBridge.shared.cancelSource(source!);
        outcome = 'disabled';
      } else {
        tx = TransactionProvider(
          ledgerLock: PlatformLedgerLock(),
        );
        await tx.ready;
        autoSync = AutoSyncController(
          transactions: tx,
          store: store,
          backgroundScheduler: const NoopBackgroundWorkScheduler(),
          gmailSourceFactory: GmailEmailSource.new,
        );
        await autoSync.ready;
        outcome = await autoSync.runWorkerSource(source!);
      }
    }
  } catch (_) {
    outcome = 'retry';
  } finally {
    autoSync?.dispose();
    tx?.dispose();
    try {
      await workerChannel.invokeMethod<void>(
        'reportResult',
        {'outcome': outcome},
      );
    } catch (_) {
      // Worker timeout handles unreachable channel cleanly.
    }
  }
}

/// Swaps between the sign-in screen and the app depending on account state.
///
/// Deliberately a plain [StatelessWidget]: the transaction ledger is local, so
/// signing out never hides or destroys financial data — it only closes the
/// account session.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final autoSync = context.read<AutoSyncController?>();
    if (autoSync != null && auth.isResolved) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        autoSync.handleAuthChanged(
          signedIn: auth.isSignedIn,
          uid: auth.uid,
          firebaseAvailable: auth.isFirebaseAvailable,
        );
      });
    }
    // No Firebase in this build: the offline-first app is the whole product.
    if (!auth.isFirebaseAvailable) return const MainNavigationShell();
    if (!auth.isSignedIn) return const AuthScreen();
    return const MainNavigationShell();
  }
}

class SpendSenseApp extends StatelessWidget {
  final Future<void>? authReady;
  const SpendSenseApp({super.key, this.authReady});

  @override
  Widget build(BuildContext context) {
    return Consumer<ThemeProvider>(
      builder: (context, theme, _) {
        // MaterialApp reads AppColors at build time, so consuming
        // ThemeProvider here is what re-resolves every token after a palette
        // or appearance change.
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'SpendSense',
          themeMode: theme.themeMode,
          themeAnimationDuration:
              MediaQuery.maybeDisableAnimationsOf(context) == true
                  ? Duration.zero
                  : AppMotion.theme,
          themeAnimationCurve: AppMotion.emphasized,
          theme: _buildTheme(Brightness.light, theme.fontPreset),
          darkTheme: _buildTheme(Brightness.dark, theme.fontPreset),
          // Pushed routes use a transparent Scaffold over an AppBackground in
          // their body, so the app bar strip had nothing behind it and showed
          // the window's black (invisible title in light mode). One canvas
          // under the whole navigator fixes every screen.
          builder: (context, child) => ColoredBox(
            color: AppColors.scaffold(context),
            // UI-001: publish the reduce-transparency preference once, above
            // the navigator, so glass surfaces can fall back centrally.
            child: AppEffectsScope(
              reduceTransparency: theme.reduceTransparency,
              child: _withUserTextScale(context, child, theme.fontScale),
            ),
          ),
          // Lets a page replay its entrance when a route pushed above it is
          // popped back to. Without this observer the page state survives but
          // has no way to know it is visible again.
          navigatorObservers: [PageEntryRouteObserver.instance],
          // Release-only branded hold until the local ledger is readable, so
          // the first paint of Home is the saved balance — never ₹0.
          home: AppLaunchGate(authReady: authReady, child: const AuthGate()),
        );
      },
    );
  }

  /// Composes the user's font-scale preference with the system text scale.
  /// The result is capped so the largest combination still fits the layouts
  /// (which are built to reflow up to 2x).
  static Widget _withUserTextScale(
    BuildContext context,
    Widget? child,
    double userScale,
  ) {
    if (child == null) return const SizedBox.shrink();
    if (userScale == FontScale.standard) return child;
    final media = MediaQuery.of(context);
    final system = media.textScaler.scale(14) / 14;
    return MediaQuery(
      data: media.copyWith(
        textScaler: TextScaler.linear(
          (system * userScale).clamp(0.8, 2.0).toDouble(),
        ),
      ),
      child: child,
    );
  }

  /// The app theme for [brightness], exposed so tests can inspect the real
  /// component themes (button ink, overlay surfaces) without booting the app.
  @visibleForTesting
  ThemeData themeFor(Brightness brightness, FontPreset preset) =>
      _buildTheme(brightness, preset);

  ThemeData _buildTheme(Brightness brightness, FontPreset preset) {
    final isDark = brightness == Brightness.dark;
    final baseTextTheme = AppTypography.textTheme(
      isDark ? ThemeData.dark().textTheme : ThemeData.light().textTheme,
      preset: preset,
    );

    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.brand,
      brightness: brightness,
    ).copyWith(
      primary: AppColors.brand,
      // FilledButton draws its label with onPrimary on `filledBrand`, not on
      // `brand`, so the ink is resolved against the fill the button really has.
      // (Resolving against `brand` flipped the label to dark ink on a dark
      // fill for palettes whose brand is bright.)
      onPrimary: AppColors.resolveInk(Colors.white, AppColors.filledBrand),
      secondary: AppColors.brandBright,
      onSecondary: AppColors.resolveInk(Colors.white, AppColors.brandBright),
      tertiary: AppColors.lime,
      onTertiary: AppColors.onLimeInk,
      error: AppColors.danger,
      onError: AppColors.onDanger,
      surface: isDark ? AppColors.darkSurface : AppColors.surface,
      onSurface: AppColors.textPrimaryFor(isDark),
      outlineVariant: AppColors.borderDarkOrLight(isDark),
    );

    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.field),
      borderSide: BorderSide(color: AppColors.borderDarkOrLight(isDark)),
    );

    // Glass palettes lift overlays one step above the canvas; AMOLED and light
    // keep their existing surfaces. Both values come from the shared tokens.
    final overlaySurface = AppColors.overlaySurfaceFor(isDark);
    final overlayEdge = AppColors.overlayEdgeFor(isDark);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      textTheme: baseTextTheme.apply(
        bodyColor: scheme.onSurface,
        displayColor: scheme.onSurface,
      ),
      scaffoldBackgroundColor:
          isDark ? AppColors.darkBackground : AppColors.background,
      primaryColor: AppColors.brand,
      splashColor: AppColors.brand.withValues(alpha: 0.08),
      highlightColor: AppColors.brand.withValues(alpha: 0.04),
      focusColor: AppColors.isPastelPalette
          ? (isDark ? AppPastel.focusRingDark : AppPastel.focusRingLight)
              .withValues(alpha: 0.24)
          : AppColors.brand.withValues(alpha: 0.16),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        titleSpacing: AppSpacing.page,
        titleTextStyle: baseTextTheme.titleLarge?.copyWith(
          fontSize: 17,
          letterSpacing: -0.3,
          color: scheme.onSurface,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardColor: isDark ? AppColors.darkSurface : AppColors.surface,
      dividerColor: isDark ? AppColors.borderDark : AppColors.borderLight,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? AppColors.darkSurfaceAlt : AppColors.surface,
        hintStyle: TextStyle(
          color: AppColors.textTertiaryFor(isDark),
        ),
        labelStyle: TextStyle(
          color: AppColors.textSecondaryFor(isDark),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.lg,
        ),
        border: fieldBorder,
        enabledBorder: fieldBorder,
        focusedBorder: fieldBorder.copyWith(
          borderSide: BorderSide(
            color: AppColors.isPastelPalette
                ? (isDark ? AppPastel.focusRingDark : AppPastel.focusRingLight)
                : AppColors.brand,
            width: AppSpacing.focusStroke,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size.square(AppSpacing.touchTarget),
          iconSize: AppSpacing.actionGlyph,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize:
              const Size(AppSpacing.touchTarget, AppSpacing.buttonHeight),
          foregroundColor:
              AppColors.resolveInk(Colors.white, AppColors.filledBrand),
          backgroundColor: AppColors.filledBrand,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
        ),
      ),
      // Text and outlined buttons use the readable brand ink, not the fill
      // colour: on a navy dialog the raw blue brand measured under 3:1.
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
            minimumSize:
                const Size(AppSpacing.touchTarget, AppSpacing.touchTarget),
            foregroundColor: AppColors.brandInkFor(isDark)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize:
              const Size(AppSpacing.touchTarget, AppSpacing.touchTarget),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.button)),
          foregroundColor: AppColors.brandInkFor(isDark),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize:
              const Size(AppSpacing.touchTarget, AppSpacing.buttonHeight),
          foregroundColor:
              AppColors.resolveInk(Colors.white, AppColors.filledBrand),
          backgroundColor: AppColors.filledBrand,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
        ),
      ),
      // Share the dock's selected surface and foreground across chips.
      chipTheme: ChipThemeData(
        backgroundColor: isDark ? AppColors.darkSurfaceAlt : AppColors.surface,
        selectedColor: AppColors.navSelectedFillFor(isDark),
        side: BorderSide(color: AppColors.borderDarkOrLight(isDark)),
        labelStyle: TextStyle(
          fontFamily: preset.bodyFamily,
          color: AppColors.textPrimaryFor(isDark),
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
        secondaryLabelStyle: TextStyle(
          fontFamily: preset.bodyFamily,
          color: AppColors.navSelectedInkFor(isDark),
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
        shape: const StadiumBorder(),
      ),
      // The "on" state is the accent ink on a translucent accent track. The raw
      // `brand` is a dark slate on Deep Navy, which made an enabled switch
      // vanish into its card; the ink and track here are the same roles the
      // navigation uses and are checked against each other for every palette.
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.switchThumbOnFor(isDark)
              : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.switchTrackOnFor(isDark)
              : AppColors.borderDarkOrLight(isDark),
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.navAccentFor(isDark).withValues(alpha: 0.55)
              : null,
        ),
      ),
      // Overlays share one surface, one hairline and one radius scale so a
      // dialog, sheet, menu and picker read as the same family of glass.
      dialogTheme: DialogThemeData(
        backgroundColor: overlaySurface,
        surfaceTintColor: Colors.transparent,
        barrierColor: AppColors.scrim,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            AppColors.isPastelPalette ? AppRadius.hero : AppRadius.lg,
          ),
          side: overlayEdge,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: overlaySurface,
        modalBackgroundColor: overlaySurface,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: AppColors.borderDarkOrLight(isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(
              AppColors.isPastelPalette ? AppRadius.sheet : AppRadius.xl,
            ),
          ),
          side: overlayEdge,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: overlaySurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: overlayEdge,
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(overlaySurface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: overlayEdge,
          )),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: overlaySurface,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: overlaySurface,
        headerForegroundColor: scheme.onSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: overlayEdge,
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: overlaySurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: overlayEdge,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? AppColors.darkSurfaceAlt : AppColors.navyDeep,
        // Ink is measured against the snackbar it sits on, not assumed white:
        // a palette's deep stop is not always dark.
        contentTextStyle: TextStyle(
          color: AppColors.resolveInk(
            Colors.white,
            isDark ? AppColors.darkSurfaceAlt : AppColors.navyDeep,
          ),
        ),
        actionTextColor: AppColors.resolveInk(AppColors.brandBright,
            isDark ? AppColors.darkSurfaceAlt : AppColors.navyDeep),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: overlayEdge,
        ),
      ),
    );
  }
}

class MainNavigationShell extends StatefulWidget {
  const MainNavigationShell({super.key});

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell>
    with WidgetsBindingObserver {
  int _currentIndex = 0;

  /// The Add button hides while the user scrolls down (so it never sits on top
  /// of the content being read) and returns on scroll up or a tab change.
  bool _fabVisible = true;

  /// Only Home displays the floating Add expense button; Bills, Insights, Cards,
  /// and Settings keep their own headers/actions unobstructed.
  bool get _showAddFab => _fabVisible && _currentIndex == 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The automatic sync on launch. Deferred to after the first frame so the
    // dashboard paints from the local cache before any inbox query runs: the
    // user sees their data immediately and the scan fills in behind it.
    //
    // This is the shell, not a tab, so it fires regardless of which tab is
    // showing. The provider's own gate makes it idempotent — a rebuild, a
    // second shell, or a resume moments later cannot start a second scan.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      StartupTrace.mark('smsScheduled');
      final autoSync = context.read<AutoSyncController?>();
      if (autoSync != null) {
        autoSync.onAppForeground();
      } else {
        context.read<TransactionProvider>().ensureAutoSync();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    StartupTrace.mark('resume');
    if (!mounted) return;
    final autoSync = context.read<AutoSyncController?>();
    if (autoSync != null) {
      autoSync.onAppForeground();
    } else {
      context.read<TransactionProvider>().ensureAutoSync();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool _onUserScroll(UserScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    final visible = switch (notification.direction) {
      ScrollDirection.reverse => false,
      ScrollDirection.forward => true,
      ScrollDirection.idle => _fabVisible,
    };
    if (visible != _fabVisible) setState(() => _fabVisible = visible);
    return false;
  }

  static const List<NavItem> _navItems = [
    NavItem(Icons.home_rounded, 'HOME', svgAsset: AppIcons.home),
    NavItem(Icons.event_note_rounded, 'BILLS', svgAsset: AppIcons.calendar),
    NavItem(Icons.insights_rounded, 'INSIGHTS', svgAsset: AppIcons.chartBar),
    NavItem(Icons.credit_card_rounded, 'CARDS', svgAsset: AppIcons.creditCard),
    NavItem(Icons.settings_rounded, 'SETTINGS', svgAsset: AppIcons.cog),
  ];

  final List<Widget> _screens = const [
    HomeScreen(),
    BillsScreen(),
    InsightsScreen(),
    CardsScreen(),
    SettingsScreen(),
  ];

  void _onTap(int index) {
    if (index != _currentIndex) {
      // Only a real tab change gets a cue; re-tapping the active tab is silent.
      SoundScope.play(context, SoundEventType.selectionChanged);
      setState(() {
        _currentIndex = index;
        _fabVisible = true;
      });
    }
  }

  void _openAddTransaction() {
    SoundScope.play(context, SoundEventType.buttonTap);
    // The dashboard's floating action opens the shared form as a modal sheet so
    // logging an entry never loses the dashboard behind it.
    showAddTransactionSheet(context);
  }

  @override
  Widget build(BuildContext context) {
    // Subscribe to appearance changes. The FAB below reads its gradient
    // straight from the AppColors tokens rather than from Theme.of, so without
    // this dependency the shell would not rebuild when a stored palette is
    // restored on startup and would keep the default ramp it painted first.
    context.watch<ThemeProvider>();

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBody: true,
      body: AppBackground(
        child: NotificationListener<UserScrollNotification>(
          onNotification: _onUserScroll,
          child: FadeIndexedStack(
            index: _currentIndex,
            children: _screens,
          ),
        ),
      ),
      // End-floated rather than centre-floated: with five destinations the
      // centre slot is Insights and a centred button would cover its label.
      floatingActionButton: MediaQuery.maybeDisableAnimationsOf(context) == true
          // Reduced motion: no slide or fade, the button just appears or
          // disappears.
          ? (_showAddFab
              ? _AddFab(onPressed: _openAddTransaction)
              : const SizedBox.shrink())
          : IgnorePointer(
              ignoring: !_showAddFab,
              child: AnimatedSlide(
                offset: _showAddFab ? Offset.zero : const Offset(0, 1.5),
                duration: AppMotion.respect(context, AppMotion.base),
                curve: AppMotion.easeOut,
                child: AnimatedOpacity(
                  opacity: _showAddFab ? 1 : 0,
                  duration: AppMotion.respect(context, AppMotion.base),
                  child: _AddFab(onPressed: _openAddTransaction),
                ),
              ),
            ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: FloatingNavBar(
        items: _navItems,
        currentIndex: _currentIndex,
        onTap: _onTap,
      ),
    );
  }
}

/// The floating Add action. Solid cobalt primary action matching the enterprise
/// banking palette, with measured contrast-safe ink and soft elevation.
class _AddFab extends StatelessWidget {
  final VoidCallback onPressed;

  const _AddFab({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final highContrast = MediaQuery.highContrastOf(context);
    final isPastel = AppColors.isPastelPalette;
    final fill = highContrast
        ? AppColors.overlaySurfaceFor(dark)
        : AppColors.fabFillFor(dark);
    final ink = highContrast
        ? AppColors.textPrimaryFor(dark)
        : AppColors.fabInkFor(dark);
    final fabShape = isPastel
        ? RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.fab),
            side: BorderSide(
              color: highContrast
                  ? (dark ? Colors.white : AppColors.textPrimaryFor(false))
                  : (dark
                      ? Colors.white.withValues(alpha: 0.16)
                      : Colors.black.withValues(alpha: 0.08)),
              width: highContrast ? 2 : 1,
            ),
          )
        : CircleBorder(
            side: BorderSide(
              color: highContrast
                  ? ink
                  : Colors.white.withValues(alpha: dark ? 0.14 : 0.22),
              width: highContrast ? 2 : 1,
            ),
          );
    return SizedBox(
      width: 56,
      height: 56,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: isPastel ? BoxShape.rectangle : BoxShape.circle,
          borderRadius: isPastel ? BorderRadius.circular(AppRadius.fab) : null,
          boxShadow: highContrast ? null : AppShadows.floating(context),
        ),
        child: FloatingActionButton(
          onPressed: onPressed,
          backgroundColor: fill,
          foregroundColor: ink,
          elevation: 0,
          focusElevation: 0,
          hoverElevation: 0,
          highlightElevation: 0,
          shape: fabShape,
          tooltip: 'Add transaction',
          child: AppSvgIcon(
            AppIcons.addSolid,
            size: 28,
            color: ink,
          ),
        ),
      ),
    );
  }
}
