import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendsense/screens/launch_screen.dart';
import 'package:spendsense/widgets/pocket_burst_mark.dart';

/// UI-009 Pocket Burst 5E launch animation and handoff lifecycle tests.
void main() {
  group('PocketBurstMark & PocketBurstPalette', () {
    test('uses pure #000000 canvas and exact approved Pocket Burst palette', () {
      expect(PocketBurstPalette.background, const Color(0xFF000000));
      expect(PocketBurstPalette.coralBody, const Color(0xFFFFA18E));
      expect(PocketBurstPalette.lowerShadow, const Color(0xFFDB626D));
      expect(PocketBurstPalette.rearWallet, const Color(0xFFC75963));
      expect(PocketBurstPalette.walletInterior, const Color(0xFF7F3B55));
      expect(PocketBurstPalette.stitching, const Color(0xFFFFE0B8));
      expect(PocketBurstPalette.clasp, const Color(0xFF9C4159));
      expect(PocketBurstPalette.claspButton, const Color(0xFFFFDF94));
      expect(PocketBurstPalette.mintCard, const Color(0xFF8CDDD3));
      expect(PocketBurstPalette.lavenderCard, const Color(0xFFC5ADFF));
      expect(PocketBurstPalette.coinEdge, const Color(0xFFD98732));
      expect(PocketBurstPalette.coinHighlight, const Color(0xFFFFE8A5));
      expect(PocketBurstPalette.coinInnerRing, const Color(0xFFF4B447));
      expect(PocketBurstPalette.coinFace, const Color(0xFFFFDC7A));
      expect(PocketBurstPalette.rupeeInk, const Color(0xFF974F1C));
      expect(PocketBurstPalette.sparkle, const Color(0xFFFFE69C));
    });

    testWidgets('renders deterministic animation frames with pure black backdrop',
        (tester) async {
      for (final ms in [0.0, 200.0, 440.0, 800.0, 1000.0, 1260.0, 1650.0, 2900.0]) {
        await tester.pumpWidget(
          MaterialApp(
            home: SpendSenseLaunchScreen(fixedTimeMs: ms),
          ),
        );
        await tester.pump();
        final box = tester.widget<ColoredBox>(
          find.descendant(
            of: find.byType(SpendSenseLaunchScreen),
            matching: find.byType(ColoredBox),
          ).first,
        );
        expect(box.color, const Color(0xFF000000));
        expect(find.byType(PocketBurstMark), findsOneWidget);
        expect(find.byType(CustomPaint), findsWidgets);
        expect(tester.takeException(), isNull, reason: 'frame ${ms}ms threw');
      }
    });

    testWidgets('settled frame displays exact wordmark and tagline', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SpendSenseLaunchScreen(fixedTimeMs: 2000),
        ),
      );
      await tester.pump();
      expect(find.text('SpendSense'), findsOneWidget);
      expect(find.text('SMART MONEY PILOT'), findsOneWidget);
    });

    testWidgets('reduced motion renders final settled state cleanly',
        (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: SpendSenseLaunchScreen(),
        ),
      );
      await tester.pump();
      expect(find.text('SpendSense'), findsOneWidget);
      expect(find.text('SMART MONEY PILOT'), findsOneWidget);
    });

    testWidgets('AppLaunchGate plays once and hands off to child cleanly',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AppLaunchGate(
            forceShow: true,
            minimumDuration: Duration(milliseconds: 120),
            child: Scaffold(body: Text('HOME_READY')),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(SpendSenseLaunchScreen), findsOneWidget);
      expect(find.text('HOME_READY'), findsNothing);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('HOME_READY'), findsOneWidget);
    });
  });
}
