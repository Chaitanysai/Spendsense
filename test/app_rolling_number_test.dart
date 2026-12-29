import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_palette.dart';
import 'package:spendsense/widgets/app_rolling_number.dart';

Widget _host(Widget child, {bool disableAnimations = false, double width = 360}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(
        size: Size(width, 800),
        disableAnimations: disableAnimations,
      ),
      child: Scaffold(
        body: Center(child: SizedBox(width: width, child: child)),
      ),
    ),
  );
}

void main() {
  setUp(() => AppColors.applyPalette(AppPalette.pastel));
  tearDown(() => AppColors.applyPalette(AppPalette.defaultPalette));

  testWidgets('renders initial Indian currency value immediately without counting from zero',
      (tester) async {
    await tester.pumpWidget(
      _host(const AppRollingNumber(value: 14216180)),
    );
    expect(find.text('₹1,42,161.80'), findsOneWidget);
  });

  testWidgets('animates smoothly from previous value and handles interrupted updates',
      (tester) async {
    await tester.pumpWidget(
      _host(const AppRollingNumber(
        value: 10000,
        duration: Duration(milliseconds: 500),
      )),
    );
    expect(find.text('₹100'), findsOneWidget);

    await tester.pumpWidget(
      _host(const AppRollingNumber(
        value: 50000,
        duration: Duration(milliseconds: 500),
      )),
    );
    await tester.pump(const Duration(milliseconds: 200));
    final midText = tester.widget<Text>(find.byType(Text).first).data!;
    expect(midText, isNot('₹100'));
    expect(midText, isNot('₹500'));

    // Interrupt mid-flight to a higher value: must not jump back to ₹100.
    await tester.pumpWidget(
      _host(const AppRollingNumber(
        value: 90000,
        duration: Duration(milliseconds: 500),
      )),
    );
    await tester.pump(const Duration(milliseconds: 16));
    final afterInterrupt = tester.widget<Text>(find.byType(Text).first).data!;
    expect(afterInterrupt, isNot('₹100'));

    await tester.pumpAndSettle();
    expect(find.text('₹900'), findsOneWidget);
  });

  testWidgets('handles identical updates, negative, zero, and large values',
      (tester) async {
    await tester.pumpWidget(
      _host(const AppRollingNumber(value: -12345678900)),
    );
    expect(find.textContaining('12,34,56,789'), findsOneWidget);

    await tester.pumpWidget(
      _host(const AppRollingNumber(value: 0)),
    );
    await tester.pumpAndSettle();
    expect(find.text('₹0'), findsOneWidget);

    // Repeating same value keeps display stable.
    await tester.pumpWidget(
      _host(const AppRollingNumber(value: 0)),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('₹0'), findsOneWidget);
  });

  testWidgets('supports custom formatter and delta direction semantics',
      (tester) async {
    await tester.pumpWidget(
      _host(AppRollingNumber(
        value: 42.5,
        format: (v) => '${v.toStringAsFixed(1)} pts',
        showDelta: true,
        delta: -5.0,
        goodDirection: RollingDeltaDirection.down,
      )),
    );
    expect(find.text('42.5 pts'), findsOneWidget);
    expect(find.text('−5.0 pts'), findsOneWidget);

    // Neutral delta renders without error.
    await tester.pumpWidget(
      _host(AppRollingNumber(
        value: 42.5,
        format: (v) => '${v.toStringAsFixed(1)} pts',
        showDelta: true,
        delta: 5.0,
        goodDirection: RollingDeltaDirection.neutral,
      )),
    );
    expect(find.text('+5.0 pts'), findsOneWidget);
  });

  testWidgets('autoDelta only appears after an actual change', (tester) async {
    await tester.pumpWidget(
      _host(const AppRollingNumber(
        value: 10000,
        showDelta: true,
        autoDelta: true,
      )),
    );
    expect(find.textContaining('+₹'), findsNothing);

    await tester.pumpWidget(
      _host(const AppRollingNumber(
        value: 15000,
        showDelta: true,
        autoDelta: true,
      )),
    );
    await tester.pumpAndSettle();
    expect(find.text('₹150'), findsOneWidget);
    expect(find.text('+₹50'), findsOneWidget);
  });

  testWidgets('privacy hidden masks amount, delta chip, and semantics label',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(const AppRollingNumber(
        value: 98765400,
        showDelta: true,
        delta: 12300,
        hidden: true,
        hiddenText: '₹ ••••',
        semanticLabel: 'Cycle balance',
      )),
    );
    expect(find.text('₹ ••••'), findsOneWidget);
    expect(find.textContaining('9,87,654'), findsNothing);
    expect(find.textContaining('+₹123'), findsNothing);
    expect(
      tester.getSemantics(find.byType(AppRollingNumber)).label,
      'Cycle balance: Amount hidden',
    );
    handle.dispose();
  });

  testWidgets('reduced motion snaps instantly and wraps cleanly on 320dp',
      (tester) async {
    await tester.pumpWidget(
      _host(
        const AppRollingNumber(
          value: 10000,
          showDelta: true,
          delta: 250000,
          deltaLabel: 'vs last cycle',
        ),
        disableAnimations: true,
        width: 180,
      ),
    );
    await tester.pumpWidget(
      _host(
        const AppRollingNumber(
          value: 99999900,
          showDelta: true,
          delta: 250000,
          deltaLabel: 'vs last cycle',
        ),
        disableAnimations: true,
        width: 180,
      ),
    );
    await tester.pump();
    expect(find.text('₹9,99,999'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
