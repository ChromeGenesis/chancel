// The splash template card carries the identity a wall of thumbnails cannot:
// what the template is called and which layout family it uses. Its footer
// actions are hidden until hover — but on the ARMED card they stay on screen,
// because that is the card an operator is most likely to be renaming.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/screens/operator/media/splash_template_card.dart';
import 'package:rhema/widgets/glass_widgets.dart';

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
  testWidgets('names the template and its layout family', (tester) async {
    await tester.pumpWidget(_card());
    await tester.pump();

    expect(find.text('Choir'), findsOneWidget);
    expect(find.text('Cross Clean · Built-in'), findsOneWidget);
  });

  testWidgets('marks a user template as custom', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 260,
            height: 220,
            child: SplashTemplateCard(
              title: 'Easter',
              styleLabel: 'Badge',
              isBuiltIn: false,
              isSelected: false,
              isLive: false,
              preview: const SizedBox(width: 40, height: 40),
              onTap: () {},
              onEdit: () {},
              onDelete: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Badge · Custom'), findsOneWidget);
  });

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

  testWidgets('the card body goes live without touching its actions', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _card(isSelected: true, onTap: () => taps++, onEdit: () {}),
    );
    await tester.pump();

    await tester.tap(find.text('Choir'));
    await tester.pump();

    expect(taps, 1);
  });

  testWidgets('the live badge states the status in words', (tester) async {
    await tester.pumpWidget(_card(isSelected: true, isLive: true));
    await tester.pump();

    expect(find.byType(LiveBadge), findsOneWidget);
    expect(find.text('ARMED'), findsNothing);
  });
}
