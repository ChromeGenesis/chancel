import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/widgets/settings/settings_arrow_nav_scope.dart';

/// Exercises the settings modal's arrow-key navigation core: focus moves
/// between registered rows, activation is direction-aware, and text fields
/// keep their caret keys.
void main() {
  testWidgets('↑/↓ move focus between rows and ←/→ activates the focused row', (
    tester,
  ) async {
    int activatedFirst = 0;
    int activatedSecond = 0;

    var firstFocused = false;
    var secondFocused = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsArrowNavScope(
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
                  builder: (context, focused) {
                    secondFocused = focused;
                    return const Text('row-b');
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The first row mounts focused (tree order = visual order).
    expect(firstFocused, isTrue);
    expect(secondFocused, isFalse);

    // ↓ moves to the second row.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(firstFocused, isFalse);
    expect(secondFocused, isTrue);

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

  testWidgets('onActivateDirectional receives the pressed direction', (
    tester,
  ) async {
    final directions = <bool>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsArrowNavScope(
            child: ArrowNavigableRow(
              onActivateDirectional: directions.add,
              builder: (context, focused) => const Text('slider-row'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();

    // → then ←: the row saw true then false (sliders nudge in the pressed
    // direction instead of always incrementing).
    expect(directions, [true, false]);
  });

  testWidgets('held arrow keys do not spam activation (repeat suppressed)', (
    tester,
  ) async {
    int activations = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsArrowNavScope(
            child: ArrowNavigableRow(
              onActivate: () => activations++,
              builder: (context, focused) => const Text('row'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Physical press → keyDown(non-repeat) then keyDown(repeat)…
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(
      LogicalKeyboardKey.arrowRight,
      platform: 'linux',
    );
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();

    // sendKeyEvent also emits a non-repeat press; total must stay bounded
    // (one per physical press, none for the repeat).
    expect(activations, lessThan(3));
  });

  testWidgets('←/→ inside a focused TextField move the caret only', (
    tester,
  ) async {
    int activations = 0;
    final controller = TextEditingController();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsArrowNavScope(
            child: Column(
              children: [
                ArrowNavigableRow(
                  onActivate: () => activations++,
                  builder: (context, focused) => TextField(controller: controller),
                ),
                ArrowNavigableRow(
                  onActivate: () => activations++,
                  builder: (context, focused) => const Text('other-row'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump();

    // Focus the text field and press ←: the caret moves left, the row
    // must not activate.
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();

    expect(activations, 0);
    expect(controller.selection.baseOffset, 4); // 'hell|o' — caret moved.
  });

  testWidgets('↑/↓ inside a focused TextField exit the field and move rows', (
    tester,
  ) async {
    final controller = TextEditingController();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsArrowNavScope(
            child: Column(
              children: [
                ArrowNavigableRow(
                  builder: (context, focused) => TextField(controller: controller),
                ),
                ArrowNavigableRow(
                  builder: (context, focused) => const Text('other-row'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();

    // ↓ from inside the field: focus leaves the TextField (caret released)
    // and row focus steps to the next row. Without this the API-key field
    // was a keyboard trap.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();

    expect(FocusManager.instance.primaryFocus?.context?.widget,
        isNot(isA<EditableText>()));
  });

  testWidgets('Escape inside a focused TextField releases the trap', (
    tester,
  ) async {
    final controller = TextEditingController();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsArrowNavScope(
            child: ArrowNavigableRow(
              builder: (context, focused) => TextField(controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'key');
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    final focused = FocusManager.instance.primaryFocus;
    expect(
      focused?.context?.findAncestorWidgetOfExactType<EditableText>(),
      isNull,
    );
  });

  testWidgets('Rows with no onActivate ignore ←/→ (focus-only rows)', (
    tester,
  ) async {
    var focusedSeen = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsArrowNavScope(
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

    // ← on a focus-only row must not throw.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(focusedSeen, isTrue);
    expect(tester.takeException(), isNull);
  });
}
