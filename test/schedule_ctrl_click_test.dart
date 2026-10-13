// Clicking a cue in the schedule tray only ever fires it — never navigates,
// which is what makes "click the next cue" safe to do blind. Follow-the-live
// -item (F7's action) is therefore behind a deliberate modifier: Ctrl+click.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';
import 'package:rhema/screens/operator/sidebar/cue_tile.dart';

Future<void> _pumpTile(
  WidgetTester tester, {
  required VoidCallback onTap,
  VoidCallback? onReveal,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SidebarCueItemTile(
          index: 0,
          cue: const ServiceCueItem(
            id: 'cue_1',
            type: ServiceCueType.song,
            title: 'Way Maker',
            subtitle: 'Sinach',
            durationMinutes: 5,
          ),
          isLive: onReveal != null,
          onTap: onTap,
          onDelete: () {},
          onReveal: onReveal,
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('a plain click only fires the cue', (tester) async {
    var taps = 0;
    var reveals = 0;
    await _pumpTile(
      tester,
      onTap: () => taps++,
      onReveal: () => reveals++,
    );

    await tester.tap(find.text('Way Maker'));
    await tester.pump();

    expect(taps, 1);
    expect(reveals, 0);
  });

  testWidgets('Ctrl+click reveals the live item instead of firing it', (
    tester,
  ) async {
    var taps = 0;
    var reveals = 0;
    await _pumpTile(
      tester,
      onTap: () => taps++,
      onReveal: () => reveals++,
    );

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    addTearDown(() => tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft));
    await tester.tap(find.text('Way Maker'));
    await tester.pump();

    expect(reveals, 1);
    expect(taps, 0);
  });

  testWidgets('Ctrl+click on a cue with nothing to reveal just fires it', (
    tester,
  ) async {
    var taps = 0;
    await _pumpTile(tester, onTap: () => taps++);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    addTearDown(() => tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft));
    await tester.tap(find.text('Way Maker'));
    await tester.pump();

    expect(taps, 1);
  });
}
