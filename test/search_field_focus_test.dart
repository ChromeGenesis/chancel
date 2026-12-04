// Pins the reported search-field behaviour: selecting all on the *first*
// focus (so a new query replaces the old one in a keystroke) while still
// letting a later click place the caret for in-place editing.
//
// This file deliberately keeps exactly one test. It asserts caret state, not
// visible structure — hint text, focus-ring size and label wording are not
// pinned here on purpose, so a restyle of the search field does not turn this
// into a screenshot. Do not add structure assertions back to it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/widgets/glass/glass_search_field.dart';

bool _selectsAll(TextEditingController c) =>
    c.text.isNotEmpty &&
    c.selection.baseOffset == 0 &&
    c.selection.extentOffset == c.text.length;

void main() {
  testWidgets('first focus selects all; a second click places the caret', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'wisdom');
    final focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: GlassSearchField(
                controller: controller,
                focusNode: focusNode,
                hintText: 'Search songs & hymns...',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(_selectsAll(controller), isTrue);

    // Previously onTap re-selected on every click, so the caret could never
    // be placed anywhere but the ends.
    await tester.tapAt(
      tester.getTopLeft(find.byType(TextField)) + const Offset(60, 20),
    );
    await tester.pumpAndSettle();

    expect(controller.selection.isCollapsed, isTrue);
    expect(controller.selection.extentOffset, greaterThan(0));
    expect(controller.selection.extentOffset, lessThan(controller.text.length));
  });
}
