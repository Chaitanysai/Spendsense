import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:spendsense/providers/period_provider.dart';
import 'package:spendsense/screens/auth/widgets/auth_mode_toggle.dart';
import 'package:spendsense/utils/app_spacing.dart';
import 'package:spendsense/widgets/salary_day_prompt.dart';
import 'package:spendsense/widgets/segmented_pill_bar.dart';

void main() {
  testWidgets('Account mode wraps, dispatches once and locks during submit',
      (tester) async {
    final calls = <AuthMode>[];
    Widget host(bool enabled) => MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: SizedBox(
                width: 248,
                child: AuthModeToggle(
                  mode: AuthMode.signIn,
                  enabled: enabled,
                  onSelect: calls.add,
                ),
              ),
            ),
          ),
        );
    await tester.pumpWidget(host(true));
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Create account'));
    await tester.pumpWidget(host(false));
    await tester.tap(find.text('Create account'));
    expect(calls, [AuthMode.createAccount]);
  });

  testWidgets('State filtering retains the All action and the paid count',
      (tester) async {
    final calls = <String?>[];
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SegmentedPillBar<String?>(
                selected: 'paid',
                onSelect: calls.add,
                segments: const [
          PillSegment(value: null, label: 'All'),
          PillSegment(value: 'paid', label: 'Paid 3'),
        ]))));
    final rect = tester.getRect(find.byType(AppFilterPill).first);
    expect(rect.height, greaterThanOrEqualTo(AppSpacing.touchTarget));
    await tester.tapAt(rect.topCenter + const Offset(0, 1));
    await tester.tap(find.text('Paid 3'));
    expect(calls, [null, 'paid']);
  });

  testWidgets(
      'Salary day 31 and confirmation remain reachable on short screens',
      (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider(
        create: (_) => PeriodProvider(),
        child: MaterialApp(
            home: Scaffold(
                body: Builder(
                    builder: (context) => TextButton(
                        onPressed: () => SalaryDayPrompt.show(context),
                        child: const Text('Open')))))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('31'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('31'));
    await tester.pumpAndSettle();
    final confirm = find.text('Set salary day');
    await tester.ensureVisible(confirm);
    await tester.pumpAndSettle();
    expect(confirm.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
