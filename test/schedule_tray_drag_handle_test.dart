// Gesture-level regression tests for the schedule tray's reorder affordance.
//
// The bug: the tray wrapped every row in ReorderableDelayedDragStartListener
// with no visible grip, so a reorder only started after a ~500ms hold. An
// operator who pressed and dragged — what "drag to reorder" implies — saw
// nothing happen and reported reordering as broken. Each row now carries an
// explicit ReorderableDragStartListener grip (same idiom as ServiceCueCard).
//
// These drive the REAL SidebarScheduleTray through a real pointer gesture.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';
import 'package:rhema/screens/operator/sidebar/schedule_tray.dart';
import 'package:rhema/services/schedule_tray_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

ServiceCueItem _cue(String id) => ServiceCueItem(
  id: id,
  type: ServiceCueType.song,
  title: id,
  subtitle: '3m Countdown',
  durationMinutes: 3,
);

Widget _app() => MaterialApp(
  home: Scaffold(
    // Mirrors operator_sidebar.dart: a fixed-width column holding the tray.
    body: Row(
      children: [
        SizedBox(
          width: 240,
          child: Column(children: [Expanded(child: SidebarScheduleTray())]),
        ),
      ],
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final service = ScheduleTrayService.instance;
    await service.clear();
    await service.addCue(_cue('a'));
    await service.addCue(_cue('b'));
    await service.addCue(_cue('c'));
  });

  List<String> ids() => ScheduleTrayService.instance.items
      .map((c) => c.id)
      .toList();

  /// ScheduleTrayService debounces its writes by 500ms; cancel that timer so
  /// the test binding does not trip "a Timer is still pending". Must run
  /// inside the test body — the binding's timer check happens before
  /// tearDown callbacks.
  void flush() => ScheduleTrayService.instance.flushPendingSave();

  Future<void> settle(WidgetTester tester) async {
    await tester.pumpAndSettle();
    flush();
  }

  /// Drags from the centre of one row to the centre of another in small
  /// steps, with [holdFirst] controlling whether a long-press delay is
  /// observed before the first move.
  Future<void> dragRow(
    WidgetTester tester,
    String from,
    String to, {
    bool holdFirst = false,
  }) async {
    final start = tester.getCenter(find.text(from).first);
    final dest = tester.getCenter(find.text(to).first);
    final gesture = await tester.startGesture(start);
    if (holdFirst) {
      await tester.pump(const Duration(milliseconds: 600));
    }
    for (int i = 1; i <= 6; i++) {
      await gesture.moveTo(Offset.lerp(start, dest, i / 6)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await settle(tester);
  }

  testWidgets('every row exposes a visible drag grip', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(
      find.byIcon(Icons.drag_indicator),
      findsNWidgets(3),
      reason: 'each schedule row should advertise that it can be dragged',
    );
  });

  testWidgets('dragging the grip reorders without a long press', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(ids(), ['a', 'b', 'c']);

    // Immediate press-and-drag from the grip — the gesture that used to be
    // swallowed. No hold before the first move.
    final grip = find.byIcon(Icons.drag_indicator).first;
    final start = tester.getCenter(grip);
    final dest = tester.getCenter(find.text('c').first);

    final gesture = await tester.startGesture(start);
    for (int i = 1; i <= 6; i++) {
      await gesture.moveTo(Offset.lerp(start, dest, i / 6)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await settle(tester);

    expect(ids(), ['b', 'c', 'a']);
  });

  testWidgets('long-press drag on the row body still works', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await dragRow(tester, 'a', 'c', holdFirst: true);
    expect(ids(), ['b', 'c', 'a']);
  });

  testWidgets('the order survives a rebuild of the tray', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await dragRow(tester, 'a', 'c', holdFirst: true);
    expect(ids(), ['b', 'c', 'a']);

    // Rebuild from scratch; the grips must still line up with their rows.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(_app());
    await settle(tester);

    expect(ids(), ['b', 'c', 'a']);
    expect(find.byIcon(Icons.drag_indicator), findsNWidgets(3));
  });
}