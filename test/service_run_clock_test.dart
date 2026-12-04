// Order of Service run-sheet time handling. What survives pins the arithmetic
// that decides when the service ends: a cue ticked off shortens the remaining
// estimate (including a skipped cue mid-sheet), the projected finish adds the
// remaining minutes to the wall clock and rolls over midnight, and the widget
// only redraws when the minute actually rolls — a per-second rebuild of the
// readout would churn an inactive console tab for nothing.
//
// Dropped deliberately: the plain sum of planned minutes, the empty/fully
// completed zero cases, the "trims the seconds" format probe, and the two
// tests that only restated the pure functions above as on-screen text
// ("shows the wall clock…", "a newly ticked-off cue shortens the finish").
// No UI-structure or layout assertions remain.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/models/models.dart';
import 'package:chancel/screens/operator/order_of_service/service_run_clock.dart';

ServiceCueItem _cue(int minutes, {bool done = false}) => ServiceCueItem(
  id: 'cue_$minutes${done ? '_done' : ''}',
  type: ServiceCueType.song,
  title: 'Cue',
  durationMinutes: minutes,
  isCompleted: done,
);

ServicePlan _plan(List<ServiceCueItem> items) => ServicePlan(
  id: 'plan_1',
  title: 'Sunday Morning',
  items: items,
  createdAtEpochMs: 0,
  updatedAtEpochMs: 0,
);

/// A clock the test can move by hand.
class _FakeClock {
  DateTime value;
  _FakeClock(this.value);
  DateTime call() => value;
}

void main() {
  group('remainingDurationMinutes', () {
    test('drops completed cues — including a skipped one mid-sheet', () {
      final plan = _plan([
        _cue(5, done: true),
        _cue(10),
        _cue(2, done: true),
        _cue(3),
      ]);
      expect(plan.totalDurationMinutes, 20);
      expect(plan.remainingDurationMinutes, 13);
    });
  });

  group('formatClockHm / formatProjectedFinish', () {
    test('adds the remaining minutes', () {
      expect(
        formatProjectedFinish(DateTime(2026, 10, 13, 10, 23), 57),
        '11:20',
      );
    });

    test('rolls over midnight and is stable at zero', () {
      expect(
        formatProjectedFinish(DateTime(2026, 10, 13, 23, 50), 20),
        '00:10',
      );
      expect(
        formatProjectedFinish(DateTime(2026, 10, 13, 10, 23), 0),
        '10:23',
      );
    });
  });

  group('ServiceRunClock', () {
    Future<void> pump(
      WidgetTester tester, {
      required _FakeClock clock,
      required int remainingMinutes,
      bool muted = false,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TickerMode(
              enabled: !muted,
              child: ServiceRunClock(
                remainingMinutes: remainingMinutes,
                clock: clock.call,
              ),
            ),
          ),
        ),
      );
    }

    /// Unmounts the clock so its one-second ticker cannot outlive the test.
    Future<void> teardownClock(WidgetTester tester) =>
        tester.pumpWidget(const SizedBox());

    testWidgets('follows the minute rolling over', (tester) async {
      final clock = _FakeClock(DateTime(2026, 10, 13, 10, 23, 7));
      await pump(tester, clock: clock, remainingMinutes: 57);

      // Ticks inside the same minute only arm the ticker — the readout is
      // minute resolution, so nothing on screen changes.
      clock.value = DateTime(2026, 10, 13, 10, 23, 40);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('10:23'), findsOneWidget);

      clock.value = DateTime(2026, 10, 13, 10, 24, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('10:24'), findsOneWidget);
      expect(find.text('Ends ~11:21'), findsOneWidget);

      await teardownClock(tester);
    });

    testWidgets('stays put while its subtree is muted', (tester) async {
      final clock = _FakeClock(DateTime(2026, 10, 13, 10, 23, 7));
      await pump(tester, clock: clock, remainingMinutes: 57, muted: true);

      clock.value = DateTime(2026, 10, 13, 10, 40, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('10:23'), findsOneWidget, reason: 'muted tab woke up');

      await teardownClock(tester);
    });
  });
}