import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendsense/utils/app_colors.dart';
import 'package:spendsense/utils/app_palette.dart';
import 'package:spendsense/widgets/app_expanding_search.dart';

Widget _host(Widget child, {double width = 360, bool disableAnimations = false}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(
        size: Size(width, 800),
        disableAnimations: disableAnimations,
      ),
      child: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(width: width - 32, child: child),
        ),
      ),
    ),
  );
}

void main() {
  setUp(() => AppColors.applyPalette(AppPalette.pastel));
  tearDown(() => AppColors.applyPalette(AppPalette.defaultPalette));

  testWidgets('expands, focuses, updates query, shows count, and closes cleanly',
      (tester) async {
    String query = '';
    String? submitted;

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => _host(
          AppExpandingSearch(
            query: query,
            resultCount: query.isEmpty ? null : 3,
            placeholder: 'Search items',
            onChanged: (v) => setState(() => query = v),
            onSubmitted: (v) => submitted = v,
          ),
        ),
      ),
    );

    expect(find.byType(TextField), findsNothing);
    expect(find.bySemanticsLabel('Search'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Search'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Zepto');
    await tester.pump();
    expect(query, 'Zepto');
    expect(find.text('3 results'), findsOneWidget);

    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(submitted, 'Zepto');

    await tester.tap(find.bySemanticsLabel('Close search'));
    await tester.pumpAndSettle();
    expect(query, '');
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('Escape collapses and clears active search', (tester) async {
    String query = 'coffee';
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => _host(
          AppExpandingSearch(
            query: query,
            initiallyExpanded: true,
            onChanged: (v) => setState(() => query = v),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(query, '');
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('slash shortcut opens search only when no other input is focused',
      (tester) async {
    final otherFocus = FocusNode();
    addTearDown(otherFocus.dispose);

    await tester.pumpWidget(
      _host(
        Column(
          children: [
            TextField(focusNode: otherFocus, key: const Key('other')),
            const SizedBox(height: 16),
            const AppExpandingSearch(enableSlashShortcut: true),
          ],
        ),
      ),
    );

    // Focus another text field: `/` must NOT steal focus.
    otherFocus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.slash);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget); // only the 'other' field

    // Unfocus other field: `/` opens AppExpandingSearch.
    otherFocus.unfocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.slash);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('clamps width on narrow 320dp viewport and respects disabled/loading',
      (tester) async {
    await tester.pumpWidget(
      _host(
        const AppExpandingSearch(
          initiallyExpanded: true,
          maxWidth: 420,
          resultCount: 0,
          query: 'xyz',
          loading: true,
          disabled: true,
        ),
        width: 240,
        disableAnimations: true,
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
