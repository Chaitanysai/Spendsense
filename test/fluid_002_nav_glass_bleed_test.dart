import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_effects.dart';
import 'package:spendsense/utils/app_palette.dart';
import 'package:spendsense/utils/app_spacing.dart';
import 'package:spendsense/widgets/floating_nav_bar.dart';

const _items = [
  NavItem(Icons.home_rounded, 'HOME'),
  NavItem(Icons.calendar_today_rounded, 'BILLS'),
  NavItem(Icons.bar_chart_rounded, 'INSIGHTS'),
  NavItem(Icons.credit_card_rounded, 'CARDS'),
  NavItem(Icons.settings_rounded, 'SETTINGS'),
];

const double _dpr = 2.0;
const Size _logicalSize = Size(390, 844);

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
  final root = Platform.environment['FLUTTER_ROOT'];
  final iconFile = root == null
      ? null
      : File(
          '$root/bin/cache/artifacts/material_fonts/'
          'MaterialIcons-Regular.otf',
        );
  if (iconFile != null && iconFile.existsSync()) {
    final icons = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(iconFile.readAsBytesSync())));
    await icons.load();
  }
}

Future<ui.Image> _capture(WidgetTester tester, GlobalKey key) async {
  late ui.Image img;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    img = await boundary.toImage(pixelRatio: _dpr);
  });
  return img;
}

Future<Uint8List> _rgba(WidgetTester tester, ui.Image image) async {
  late Uint8List out;
  await tester.runAsync(() async {
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    out = data.buffer.asUint8List();
  });
  return out;
}

Future<void> _saveImage(
  WidgetTester tester,
  ui.Image image,
  String name, {
  Rect? logicalCrop,
}) async {
  final dir = Platform.environment['FLUID_002_CAPTURE_DIR'];
  if (dir == null || dir.isEmpty) return;
  await tester.runAsync(() async {
    ui.Image target = image;
    if (logicalCrop != null) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final src = Rect.fromLTRB(
        logicalCrop.left * _dpr,
        logicalCrop.top * _dpr,
        logicalCrop.right * _dpr,
        logicalCrop.bottom * _dpr,
      );
      final dst = Rect.fromLTWH(0, 0, src.width, src.height);
      canvas.drawImageRect(image, src, dst, Paint());
      final pic = recorder.endRecording();
      target = await pic.toImage(src.width.round(), src.height.round());
    }
    final bytes = (await target.toByteData(format: ui.ImageByteFormat.png))!;
    final file = File('$dir/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes.buffer.asUint8List());
  });
}

/// Signed distance in logical pixels from point `(x, y)` to a stadium/pill
/// defined by [rect]. Negative = inside, positive = outside.
double _pillSignedDistance(double x, double y, Rect rect) {
  final r = rect.height / 2;
  final cx = rect.center.dx;
  final cy = rect.center.dy;
  final halfStraight = math.max(0.0, rect.width / 2 - r);
  final dx = (x - cx).abs() - halfStraight;
  final dy = (y - cy).abs();
  final outside = math
      .sqrt(math.pow(math.max(dx, 0.0), 2) + math.pow(math.max(dy, 0.0), 2));
  final inside = math.min(math.max(dx, dy), 0.0);
  return outside + inside - r;
}

class _DiffStats {
  final int total;
  final int changed;
  final int maxChannelDelta;
  const _DiffStats(this.total, this.changed, this.maxChannelDelta);
}

_DiffStats _compareRegion({
  required Uint8List a,
  required Uint8List b,
  required int widthPx,
  required Rect logicalRect,
  bool Function(double lx, double ly)? predicate,
  int tolerance = 1,
}) {
  final x0 = (logicalRect.left * _dpr).floor().clamp(0, widthPx - 1);
  final x1 = (logicalRect.right * _dpr).ceil().clamp(0, widthPx);
  final y0 = (logicalRect.top * _dpr)
      .floor()
      .clamp(0, (a.length ~/ (widthPx * 4)) - 1);
  final y1 =
      (logicalRect.bottom * _dpr).ceil().clamp(0, a.length ~/ (widthPx * 4));
  var total = 0;
  var changed = 0;
  var maxDelta = 0;
  for (var py = y0; py < y1; py++) {
    final ly = (py + 0.5) / _dpr;
    for (var px = x0; px < x1; px++) {
      final lx = (px + 0.5) / _dpr;
      if (predicate != null && !predicate(lx, ly)) continue;
      total++;
      final i = (py * widthPx + px) * 4;
      final dr = (a[i] - b[i]).abs();
      final dg = (a[i + 1] - b[i + 1]).abs();
      final db = (a[i + 2] - b[i + 2]).abs();
      final d = math.max(dr, math.max(dg, db));
      if (d > maxDelta) maxDelta = d;
      if (d > tolerance) changed++;
    }
  }
  return _DiffStats(total, changed, maxDelta);
}

/// Synthetic Settings-like scene with "Contact support" positioned immediately
/// above the capsule top edge and crisp vertical stripes spanning across the
/// pill's rounded top corners, side edges, interior, and lower apron.
Widget _navTestScene({
  required GlobalKey boundaryKey,
  required bool dark,
  required double textBottomGapAboveCapsule,
  bool reduceTransparency = false,
  bool highContrast = false,
  bool disableAnimations = false,
  double systemBottomInset = 24.0,
}) {
  AppColors.applyPalette(AppPalette.pastel);
  final bg = dark ? AppColors.darkBackground : AppColors.background;
  final cardBg = dark ? AppColors.darkSurface : AppColors.surface;
  final ink = AppColors.textPrimaryFor(dark);
  final subInk = AppColors.textSecondaryFor(dark);
  final stripeColor = dark ? const Color(0xFFFFFFFF) : const Color(0xFF111827);
  final accentStripe = const Color(0xFF2563EB);

  // Capsule top in logical coordinates from screen bottom:
  // bottomClearance (24) + systemBottomInset + capsuleHeight (~64) = 88 + inset
  const estimatedCapsuleHeight = 64.0;
  final bottomOffset = AppSpacing.navLift + systemBottomInset;
  final capsuleTopFromBottom = bottomOffset + estimatedCapsuleHeight;
  final textBottomFromBottom = capsuleTopFromBottom + textBottomGapAboveCapsule;

  return RepaintBoundary(
    key: boundaryKey,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: dark ? Brightness.dark : Brightness.light,
        fontFamily: 'Inter',
      ),
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            padding: EdgeInsets.only(bottom: systemBottomInset),
            viewPadding: EdgeInsets.only(bottom: systemBottomInset),
            highContrast: highContrast,
            disableAnimations: disableAnimations,
          ),
          child: AppEffectsScope(
            reduceTransparency: reduceTransparency,
            child: child!,
          ),
        );
      },
      home: Scaffold(
        backgroundColor: bg,
        extendBody: true,
        body: Stack(
          children: [
            // Crisp vertical calibration stripes crossing top corners, sides,
            // pill interior, and lower apron so any stray blur is immediately
            // visible and numerically measurable.
            for (final x in [
              10.0,
              20.0,
              30.0,
              42.0,
              195.0,
              348.0,
              360.0,
              370.0,
              380.0
            ])
              Positioned(
                left: x,
                top: _logicalSize.height - capsuleTopFromBottom - 26,
                width: 2,
                height: capsuleTopFromBottom + 26,
                child: ColoredBox(
                  color: x == 195.0 ? accentStripe : stripeColor,
                ),
              ),
            // Card containing "Contact support" positioned so its bottom sits
            // immediately above the pill upper boundary.
            Positioned(
              left: AppSpacing.page,
              right: AppSpacing.page,
              bottom: textBottomFromBottom,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: dark ? AppColors.borderDark : AppColors.borderLight,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'App version',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: ink,
                      ),
                    ),
                    Text(
                      '2.4.1 (60)',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        color: subInk,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Icon(Icons.support_agent_outlined,
                            size: 22, color: ink),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Contact support',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: ink,
                                ),
                              ),
                              Text(
                                'support@spendsense.app',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 12.5,
                                  color: subInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            // Additional row crossing directly under the capsule and below it.
            Positioned(
              left: AppSpacing.page,
              right: AppSpacing.page,
              bottom: 6,
              child: Text(
                'Privacy & terms · What we store stays on device',
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: ink,
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: const FloatingNavBar(
          items: _items,
          currentIndex: 4,
          onTap: _noop,
        ),
      ),
    ),
  );
}

void _noop(int _) {}

TransactionModel _tx(String id, int rupees, String merchant, String category) =>
    TransactionModel(
      id: id,
      amountMinor: rupees * 100,
      type: TransactionType.expense,
      merchant: merchant,
      category: category,
      paymentMethod: 'UPI',
      date: DateTime.now(),
      time: '18:30',
      originalSms: '',
      isExcluded: false,
      source: 'Test',
      bank: 'HDFC Bank',
    );

Future<void> _captureRealSettings(
  WidgetTester tester, {
  required bool dark,
  required String name,
}) async {
  tester.view.physicalSize = _logicalSize * _dpr;
  tester.view.devicePixelRatio = _dpr;
  tester.view.padding = const FakeViewPadding(bottom: 24 * _dpr);
  tester.view.viewPadding = const FakeViewPadding(bottom: 24 * _dpr);
  addTearDown(tester.view.reset);

  const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
  const connectivity = MethodChannel('dev.fluttercommunity.plus/connectivity');
  const secureStorage =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(permissions, (call) async => <int, int>{});
  messenger.setMockMethodCallHandler(connectivity, (call) async => 'wifi');
  messenger.setMockMethodCallHandler(secureStorage, (call) async {
    return switch (call.method) {
      'read' => null,
      'readAll' => <String, String>{},
      'containsKey' => false,
      _ => null,
    };
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(permissions, null);
    messenger.setMockMethodCallHandler(connectivity, null);
    messenger.setMockMethodCallHandler(secureStorage, null);
  });

  SharedPreferences.setMockInitialValues({
    'sms_scan_start_date': DateTime.now().toIso8601String(),
    'theme_mode': dark ? 'dark' : 'light',
    'palette_id': AppPalette.pastel.id,
    'salary_day_setup': true,
    'salary_day': 1,
    'name': 'Asha',
    'email': 'asha@example.com',
  });

  final transactions = TransactionProvider();
  await transactions.ready;
  transactions.debugSeed([
    _tx('1', 420, 'Blue Tokai', 'Food'),
  ]);
  final planner = PlannerProvider();
  await planner.ready;
  final theme = ThemeProvider();
  final key = GlobalKey();

  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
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
  );
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 900));
  await tester.pump(const Duration(milliseconds: 900));

  await tester.tap(find.text('SETTINGS'));
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }

  // Scroll the Settings ListView so "Contact support" sits just 2dp above the
  // floating navigation capsule upper boundary, and pump so entrance fades
  // settle completely (disableAnimations is NOT set so glass stays active).
  final scrollable = tester.state<ScrollableState>(
    find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  final position = scrollable.position;
  position.jumpTo(position.maxScrollExtent);
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }

  final capsuleRect = tester.getRect(
    find
        .descendant(
          of: find.byType(FloatingNavBar),
          matching: find.byType(ClipRRect),
        )
        .first,
  );
  final supportFinder = find.text('Contact support');
  expect(supportFinder, findsOneWidget);
  final supportRect = tester.getRect(supportFinder);
  final desiredBottom = capsuleRect.top - 1.0;
  final delta = supportRect.bottom - desiredBottom;
  final target = (position.pixels + delta).clamp(0.0, position.maxScrollExtent);
  position.jumpTo(target);
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }

  final img = await _capture(tester, key);
  await _saveImage(tester, img, name);
  await _saveImage(
    tester,
    img,
    '${name}_zoom',
    logicalCrop: Rect.fromLTRB(
      0,
      math.max(0, capsuleRect.top - 72),
      _logicalSize.width,
      _logicalSize.height,
    ),
  );
}

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await _loadFonts();
  });

  tearDown(() => AppColors.applyPalette(AppPalette.defaultPalette));

  for (final mode in const [('light', false), ('amoled', true)]) {
    final modeName = mode.$1;
    final dark = mode.$2;

    testWidgets(
      'no blur or tint leaks above pill or rounded corners ($modeName)',
      (tester) async {
        tester.view.physicalSize = _logicalSize * _dpr;
        tester.view.devicePixelRatio = _dpr;
        addTearDown(tester.view.reset);

        final glassKey = GlobalKey();
        await tester.pumpWidget(_navTestScene(
          boundaryKey: glassKey,
          dark: dark,
          textBottomGapAboveCapsule: 1.0,
        ));
        await tester.pumpAndSettle();

        final capsuleRect = tester.getRect(
          find
              .descendant(
                of: find.byType(FloatingNavBar),
                matching: find.byType(ClipRRect),
              )
              .first,
        );
        final glassImg = await _capture(tester, glassKey);
        final glassRgba = await _rgba(tester, glassImg);

        // Save full + zoomed calibration image for visual inspection.
        await _saveImage(tester, glassImg, 'calib_$modeName');
        await _saveImage(
          tester,
          glassImg,
          'calib_${modeName}_zoom',
          logicalCrop: Rect.fromLTRB(
            0,
            capsuleRect.top - 56,
            _logicalSize.width,
            _logicalSize.height,
          ),
        );

        // Reference with identical shadow, pill bounds, and text, but NO blur.
        final refKey = GlobalKey();
        await tester.pumpWidget(_navTestScene(
          boundaryKey: refKey,
          dark: dark,
          textBottomGapAboveCapsule: 1.0,
          reduceTransparency: true,
        ));
        await tester.pumpAndSettle();
        final refImg = await _capture(tester, refKey);
        final refRgba = await _rgba(tester, refImg);

        final widthPx = (_logicalSize.width * _dpr).round();

        // 1. Horizontal band strictly above the capsule top edge (1..12dp up).
        final aboveBand = Rect.fromLTRB(
          0,
          capsuleRect.top - 12,
          _logicalSize.width,
          capsuleRect.top - 1.0,
        );
        final aboveDiff = _compareRegion(
          a: glassRgba,
          b: refRgba,
          widthPx: widthPx,
          logicalRect: aboveBand,
        );

        // 2. Rounded top-left & top-right corner spandrels outside the stadium
        // curve by >= 1.5 logical px (where a rectangular ClipRect leaks blur).
        final r = capsuleRect.height / 2;
        final leftCornerRect = Rect.fromLTRB(
          0,
          capsuleRect.top - 4,
          capsuleRect.left + r,
          capsuleRect.center.dy,
        );
        final leftCornerDiff = _compareRegion(
          a: glassRgba,
          b: refRgba,
          widthPx: widthPx,
          logicalRect: leftCornerRect,
          predicate: (lx, ly) =>
              _pillSignedDistance(lx, ly, capsuleRect) >= 1.5,
        );

        final rightCornerRect = Rect.fromLTRB(
          capsuleRect.right - r,
          capsuleRect.top - 4,
          _logicalSize.width,
          capsuleRect.center.dy,
        );
        final rightCornerDiff = _compareRegion(
          a: glassRgba,
          b: refRgba,
          widthPx: widthPx,
          logicalRect: rightCornerRect,
          predicate: (lx, ly) =>
              _pillSignedDistance(lx, ly, capsuleRect) >= 1.5,
        );

        // 3. Verify subtle blur below the pill still works when glass is on.
        final belowRect = Rect.fromLTRB(
          0,
          capsuleRect.bottom + 2,
          _logicalSize.width,
          _logicalSize.height - 2,
        );
        final belowDiff = _compareRegion(
          a: glassRgba,
          b: refRgba,
          widthPx: widthPx,
          logicalRect: belowRect,
        );

        // ignore: avoid_print
        print(
          '[$modeName] above=${aboveDiff.changed}/${aboveDiff.total} (max=${aboveDiff.maxChannelDelta}) '
          'leftCorner=${leftCornerDiff.changed}/${leftCornerDiff.total} (max=${leftCornerDiff.maxChannelDelta}) '
          'rightCorner=${rightCornerDiff.changed}/${rightCornerDiff.total} (max=${rightCornerDiff.maxChannelDelta}) '
          'below=${belowDiff.changed}/${belowDiff.total} (max=${belowDiff.maxChannelDelta})',
        );

        expect(
          aboveDiff.changed,
          0,
          reason: '$modeName: blur/tint leaked ${aboveDiff.changed} px above '
              'capsule top edge (max delta ${aboveDiff.maxChannelDelta})',
        );
        expect(
          leftCornerDiff.changed,
          0,
          reason:
              '$modeName: blur/tint leaked ${leftCornerDiff.changed} px outside '
              'top-left rounded corner (max delta ${leftCornerDiff.maxChannelDelta})',
        );
        expect(
          rightCornerDiff.changed,
          0,
          reason:
              '$modeName: blur/tint leaked ${rightCornerDiff.changed} px outside '
              'top-right rounded corner (max delta ${rightCornerDiff.maxChannelDelta})',
        );
        expect(
          belowDiff.changed,
          greaterThan(0),
          reason: '$modeName: subtle blur below pill must remain active',
        );
      },
    );

    testWidgets(
      'captures real Settings screen with Contact support above pill ($modeName)',
      (tester) async {
        final dir = Platform.environment['FLUID_002_CAPTURE_DIR'];
        if (dir == null || dir.isEmpty) return;
        await _captureRealSettings(
          tester,
          dark: dark,
          name: 'settings_$modeName',
        );
      },
    );
  }

  testWidgets(
    'respects reduced-motion, reduced-transparency and high-contrast independently',
    (tester) async {
      tester.view.physicalSize = _logicalSize * _dpr;
      tester.view.devicePixelRatio = _dpr;
      addTearDown(tester.view.reset);

      // 1. Reduced motion ONLY: blur stays enabled inside capsule; motion snaps.
      final keyMotion = GlobalKey();
      await tester.pumpWidget(_navTestScene(
        boundaryKey: keyMotion,
        dark: true,
        textBottomGapAboveCapsule: 2.0,
        disableAnimations: true,
      ));
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsOneWidget,
          reason: 'reduced-motion alone must not disable glass blur');

      // 2. Reduced transparency ONLY: blur dropped; shadow still present.
      final keyTrans = GlobalKey();
      await tester.pumpWidget(_navTestScene(
        boundaryKey: keyTrans,
        dark: true,
        textBottomGapAboveCapsule: 2.0,
        reduceTransparency: true,
      ));
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsNothing,
          reason: 'reduced-transparency must drop BackdropFilter');

      // 3. High contrast ONLY: blur dropped and soft shadow removed.
      final keyContrast = GlobalKey();
      await tester.pumpWidget(_navTestScene(
        boundaryKey: keyContrast,
        dark: true,
        textBottomGapAboveCapsule: 2.0,
        highContrast: true,
      ));
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsNothing,
          reason: 'high-contrast must drop BackdropFilter');

      final navDecorated = tester.widgetList<DecoratedBox>(
        find.descendant(
          of: find.byType(FloatingNavBar),
          matching: find.byType(DecoratedBox),
        ),
      );
      final hasShadow = navDecorated.any((d) {
        final dec = d.decoration;
        return dec is BoxDecoration &&
            dec.boxShadow != null &&
            dec.boxShadow!.isNotEmpty;
      });
      expect(hasShadow, isFalse,
          reason: 'high-contrast must remove soft floating shadow haze');
    },
  );
}
