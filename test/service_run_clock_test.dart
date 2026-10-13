// Covers the Order of Service run-sheet QoL additions around time:
//   - ServicePlan.remainingDurationMinutes follows the run-sheet (a cue ticked
//     off must shorten the estimate immediately);
//   - formatProjectedFinish / formatClockHm render minute-resolution times
//     from the HH:mm:ss SSOT, including the midnight rollover;
//   - ServiceRunClock shows both, only rebuilds when the minute rolls, and
//     does nothing at all while its subtree is muted (an inactive console tab).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';
import 'package:rhema/screens/operator/order_of_service/service_run_clock.dart';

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
    test('sums the planned minutes when nothing is ticked off', () {
      expect(_plan([_cue(5), _cue(10), _cue(2)]).remainingDurationMinutes, 17);
    });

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

    test('is zero for an empty or fully completed run-sheet', () {
      expect(_plan([]).remainingDurationMinutes, 0);
      expect(_plan([_cue(5, done: true)]).remainingDurationMinutes, 0);
    });
  });

  group('formatClockHm / formatProjectedFinish', () {
    test('trims the seconds off the shared clock format', () {
      expect(formatClockHm(DateTime(2026, 10, 13, 9, 5, 42)), '09:05');
    });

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

    testWidgets('shows the wall clock and the projected finish', (
      tester,
    ) async {
      final clock = _FakeClock(DateTime(2026, 10, 13, 10, 23, 7));
      await pump(tester, clock: clock, remainingMinutes: 57);

      expect(find.text('10:23'), findsOneWidget);
      expect(find.text('Ends ~11:20'), findsOneWidget);

      await teardownClock(tester);
    });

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

    testWidgets('a newly ticked-off cue shortens the finish', (tester) async {
      final clock = _FakeClock(DateTime(2026, 10, 13, 10, 23));
      await pump(tester, clock: clock, remainingMinutes: 57);
      expect(find.text('Ends ~11:20'), findsOneWidget);

      await pump(tester, clock: clock, remainingMinutes: 52);
      expect(find.text('Ends ~11:15'), findsOneWidget);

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
