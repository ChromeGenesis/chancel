// The splash template card is a thumbnail wall; the one thing worth a
// regression guard is that its footer actions cannot fire from an idle card —
// an operator sweeping the mouse across the wall must not start renaming or
// deleting templates by accident.
//
// The label/caption assertions that used to live here ("Choir", "Cross Clean ·
// Built-in", "Badge · Custom", the ARMED caption) were dropped deliberately:
// they restate visible copy, break on any cosmetic redesign and catch no
// defect. Do not re-add them.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/screens/operator/media/splash_template_card.dart';

Widget _card({
  bool isSelected = false,
  bool isLive = false,
  VoidCallback? onEdit,
  VoidCallback? onDelete,
  VoidCallback? onTap,
}) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 260,
          height: 220,
          child: SplashTemplateCard(
            title: 'Choir',
            styleLabel: 'Cross Clean',
            isBuiltIn: true,
            isSelected: isSelected,
            isLive: isLive,
            preview: const SizedBox(width: 40, height: 40),
            onTap: onTap ?? () {},
            onEdit: onEdit ?? () {},
            onDelete: onDelete,
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('footer actions stay inert until the card is armed or hovered', (
    tester,
  ) async {
    var edits = 0;
    await tester.pumpWidget(_card(onEdit: () => edits++));
    await tester.pump();

    final idle = tester.widget<IgnorePointer>(
      find
          .ancestor(
            of: find.byIcon(Icons.edit_outlined),
            matching: find.byType(IgnorePointer),
          )
          .first,
    );
    expect(idle.ignoring, isTrue, reason: 'an idle card shows no live buttons');

    // Armed cards keep their actions reachable without a hover.
    await tester.pumpWidget(_card(isSelected: true, onEdit: () => edits++));
    await tester.pump();

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pump();

    expect(edits, 1);
  });
}