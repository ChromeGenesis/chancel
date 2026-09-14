import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/widgets/settings/settings_arrow_nav_scope.dart';

/// Exercises the settings modal's arrow-key navigation core: focus moves
/// between registered rows and activation cycles their values.
void main() {
  testWidgets('↑/↓ move focus between rows and ←/→ activates the focused row', (
    tester,
  ) async {
    int activatedFirst = 0;
    int activatedSecond = 0;

    var firstFocused = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsArrowNavScope(
            onChanged: () {},
            child: Column(
              children: [
                ArrowNavigableRow(
                  onActivate: () => activatedFirst++,
                  builder: (context, focused) {
                    firstFocused = focused;
                    return const Text('row-a');
                  },
                ),
                ArrowNavigableRow(
                  onActivate: () => activatedSecond++,
                  builder: (context, focused) => const Text('row-b'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The first row is focused initially (index 0) once the scope autofocuses.
    expect(firstFocused, isTrue);

    // ↓ moves to the second row.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(firstFocused, isFalse);

    // ← activates the second (now focused) row, not the first.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(activatedSecond, 1);
    expect(activatedFirst, 0);

    // ↑ wraps back to the first row and → activates it.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(firstFocused, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(activatedFirst, 1);
  });

  testWidgets('Rows with no onActivate ignore ←/→ (text fields keep editing)', (
    tester,
  ) async {
    var focusedSeen = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsArrowNavScope(
            onChanged: () {},
            child: ArrowNavigableRow(
              builder: (context, focused) {
                focusedSeen = focused;
                return const Text('text-row');
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // ← on a focus-only row is handled but must not throw.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(focusedSeen, isTrue);
    expect(tester.takeException(), isNull);
  });
}
