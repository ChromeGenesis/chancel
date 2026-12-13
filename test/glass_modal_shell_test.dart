import 'package:chancel/widgets/glass_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(WidgetTester tester, {required double maxHeight}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: GlassModalShell(
          maxHeight: maxHeight,
          title: 'Delete Song',
          subtitle: 'Are you sure?',
          body: const Text('A short confirmation body.'),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a dialog capped below the 300px comfort floor still opens', (
    tester,
  ) async {
    // Regression: (screenHeight - 88).clamp(300, maxHeight) throws when a
    // caller asks for a shorter modal, which put the app on the red error
    // screen the moment the dialog opened.
    await _pump(tester, maxHeight: 240);

    expect(find.text('Delete Song'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a normal dialog keeps the 300px floor', (tester) async {
    await _pump(tester, maxHeight: 700);

    expect(find.text('Delete Song'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
