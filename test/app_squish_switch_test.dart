import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_palette.dart';
import 'package:spendsense/widgets/app_squish_switch.dart';

Widget _host(Widget child, {bool disableAnimations = false}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  setUp(() => AppColors.applyPalette(AppPalette.pastel));
  tearDown(() => AppColors.applyPalette(AppPalette.defaultPalette));

  testWidgets('tap toggles once and meets 48dp minimum touch target',
      (tester) async {
    var calls = 0;
    var value = false;

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => _host(
          AppSquishSwitch(
            value: value,
            semanticLabel: 'Test toggle',
            onChanged: (next) {
              calls++;
              setState(() => value = next);
            },
          ),
        ),
      ),
    );

    final size = tester.getSize(find.byType(AppSquishSwitch));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));

    await tester.tap(find.byType(AppSquishSwitch));
    await tester.pumpAndSettle();
    expect(value, isTrue);
    expect(calls, 1);
  });

  testWidgets('horizontal drag commits exactly once on release, never mid-drag',
      (tester) async {
    final events = <bool>[];
    var value = false;

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => _host(
          AppSquishSwitch(
            value: value,
            onChanged: (next) {
              events.add(next);
              setState(() => value = next);
            },
          ),
        ),
      ),
    );

    final gesture =
        await tester.startGesture(tester.getCenter(find.byType(AppSquishSwitch)));
    await gesture.moveBy(const Offset(18, 0));
    await tester.pump();
    // Must NOT fire while dragging.
    expect(events, isEmpty);

    await gesture.moveBy(const Offset(24, 0));
    await tester.pump();
    expect(events, isEmpty);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(events, [true]);
    expect(value, isTrue);
  });

  testWidgets('canceled drag fires zero callbacks and stays at original state',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      _host(
        AppSquishSwitch(
          value: false,
          onChanged: (_) => calls++,
        ),
      ),
    );

    final gesture =
        await tester.startGesture(tester.getCenter(find.byType(AppSquishSwitch)));
    await gesture.moveBy(const Offset(36, 0));
    await tester.pump();
    await gesture.cancel();
    await tester.pumpAndSettle();

    expect(calls, 0);
  });

  testWidgets('failed provider update keeps switch reflecting authoritative state',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      _host(
        AppSquishSwitch(
          value: false,
          onChanged: (_) => calls++, // parent refuses to flip value
        ),
      ),
    );

    final handle = tester.ensureSemantics();
    await tester.tap(find.byType(AppSquishSwitch));
    await tester.pumpAndSettle();
    expect(calls, 1);
    final node = tester.getSemantics(find.byType(AppSquishSwitch));
    expect(node.flagsCollection.isToggled, isNot(Tristate.isTrue));
    handle.dispose();
  });

  testWidgets('disabled switch ignores taps and keyboard activation',
      (tester) async {
    await tester.pumpWidget(
      _host(
        const AppSquishSwitch(
          value: true,
          semanticLabel: 'Locked',
          onChanged: null,
        ),
      ),
    );
    await tester.tap(find.byType(AppSquishSwitch));
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('AppSquishSwitchTile toggles when tapping label row and handles reduced motion',
      (tester) async {
    var value = false;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => _host(
          AppSquishSwitchTile(
            title: 'Reduce transparency',
            subtitle: 'Solid surfaces',
            domain: 'accessibility',
            value: value,
            onChanged: (next) => setState(() => value = next),
          ),
          disableAnimations: true,
        ),
      ),
    );
    await tester.tap(find.text('Reduce transparency'));
    await tester.pump();
    expect(value, isTrue);
  });
}
