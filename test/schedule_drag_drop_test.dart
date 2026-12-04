// Pins the reported schedule drag bug end to end: the feedback pill used to
// render at `pointer - grabPointInsideTheCard` while Flutter hit-tested drop
// targets at the raw pointer, so the visible pill and the drop zone pointed
// at two different places and the first drag usually missed.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/widgets/shared/schedule_drag_feedback.dart';

/// Mirrors the schedule layout: a drag source tile that is far larger than
/// the feedback pill, with the drop target below it.
Widget _harness({
  required List<String> accepted,
  required VoidCallback onHover,
}) {
  return MaterialApp(
    home: Scaffold(
      body: Column(
        children: [
          SizedBox(
            width: 360,
            height: 64,
            child: Draggable<String>(
              data: 'cue',
              dragAnchorStrategy: ScheduleDragFeedback.anchorBelowPointer,
              feedback: const ScheduleDragFeedback(
                icon: Icons.library_music_outlined,
                title: 'Amazing Grace',
                color: Color(0xFF38BDF8),
              ),
              child: const Text('Amazing Grace'),
            ),
          ),
          Expanded(
            child: DragTarget<String>(
              onWillAcceptWithDetails: (details) {
                onHover();
                return true;
              },
              onAcceptWithDetails: (details) => accepted.add(details.data),
              builder: (context, candidateData, rejectedData) => Container(
                width: double.infinity,
                color: candidateData.isEmpty
                    ? Colors.transparent
                    : Colors.amber.withAlpha(40),
                child: const Text('SCHEDULE'),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

void main() {
  testWidgets('pill hugs the pointer, target registers on the first drag, '
      'drop is accepted', (tester) async {
    final accepted = <String>[];
    var hovers = 0;

    await tester.pumpWidget(
      _harness(accepted: accepted, onHover: () => hovers++),
    );
    await tester.pumpAndSettle();

    final source = tester.getCenter(find.text('Amazing Grace'));
    final gesture = await tester.startGesture(source);
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveBy(const Offset(0, 12));
    await tester.pump();

    // The pill sits a fixed nudge below the cursor, not at the grab offset
    // inside the 64px source tile.
    final pill = tester.getTopLeft(find.byType(ScheduleDragFeedback));
    expect(
      (pill.dy - (source.dy + 12)).abs(),
      closeTo(ScheduleDragFeedback.kFeedbackDropOffset, 2),
    );

    // Hovering the tray registers straight away — no warm-up re-grab.
    await gesture.moveTo(tester.getCenter(find.text('SCHEDULE')));
    await tester.pump();
    expect(hovers, greaterThan(0));
    expect(
      find.byWidgetPredicate(
        (w) => w is Container && w.color == Colors.amber.withAlpha(40),
      ),
      findsOneWidget,
      reason: 'target should highlight while the drag is over it',
    );

    await gesture.up();
    await tester.pumpAndSettle();
    expect(accepted, ['cue']);
  });
}
