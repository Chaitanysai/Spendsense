import 'dart:async';
import 'package:spendsense/widgets/pocket_burst_mark.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendsense/widgets/animated_amount.dart';
import 'package:spendsense/screens/launch_screen.dart';

void main() {
  testWidgets('first frame shows the saved amount', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home:
            AnimatedAmount(value: 45000, format: (v) => v.toStringAsFixed(0))));
    for (final ms in [0, 100, 300, 650]) {
      if (ms > 0) {
        await tester.pump(Duration(
            milliseconds: ms == 100
                ? 100
                : ms == 300
                    ? 200
                    : 350));
      }
      debugPrint(
          'amount at $ms ms: ${tester.widget<Text>(find.byType(Text)).data}');
      if (ms == 0) expect(find.text('45000'), findsOneWidget);
    }
  });
  testWidgets('no release hold once ready', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: AppLaunchGate(forceShow: true, child: Text('ready'))));
    await tester.pump();
    expect(find.text('ready'), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets(
      'entrance stays settled across coin loops, auth interruption and disposal',
      (tester) async {
    final ready = Completer<void>();
    await tester.pumpWidget(MaterialApp(
        home: AppLaunchGate(
            authReady: ready.future, child: const Text('authenticated'))));
    PocketBurstMark mark() =>
        tester.widget<PocketBurstMark>(find.byType(PocketBurstMark));
    for (var i = 0; i < 55; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    final phase = mark().coinPhase;
    expect(phase, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 720));
    expect(mark().coinPhase, closeTo((phase + .5) % 1, .001));
    await tester.pump(const Duration(milliseconds: 720));
    expect(mark().timeMs, 1720);
    expect(mark().coinPhase, closeTo(phase, .001));
    expect(find.text('authenticated'), findsNothing);
    ready.complete();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byType(PocketBurstMark), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
  });
  testWidgets('reduced motion is static even during initialization',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: SpendSenseLaunchScreen())));
    await tester.pump(const Duration(seconds: 4));
    expect(
        tester.widget<PocketBurstMark>(find.byType(PocketBurstMark)).coinPhase,
        0);
    expect(tester.binding.transientCallbackCount, 0);
  });
}
