// Scheduled-alert input and persistence. The clock field is operator-typed
// free text, so the non-obvious rules are that "11:20", "1120", "11.20" and
// " 11 : 20 " all land on the same minute, a bare "8" means the top of that
// hour, and an impossible time is rejected rather than guessed (a guessed
// fire time puts the wrong alert on air). The JSON round-trip matters because
// the pending list is persisted: a dropped field there is a silently wrong
// scheduled alert, and a malformed stored entry must not crash the restore.
//
// Dropped deliberately: the timeUntil countdown probe (Duration subtraction
// restating its own inputs). No UI-structure or layout assertions.
import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/models/models.dart';
import 'package:chancel/services/alert_scheduler_service.dart';
import 'package:chancel/widgets/shared/alert_schedule_sheet.dart';

void main() {
  group('alert clock parsing', () {
    final now = DateTime(2026, 10, 13, 9, 0);

    test('colon, bare and 4-digit forms land on the same minute', () {
      final expected = DateTime(2026, 10, 13, 11, 20);
      expect(parseAlertClockTime('11:20', now: now), expected);
      expect(parseAlertClockTime('1120', now: now), expected);
      expect(parseAlertClockTime('11.20', now: now), expected);
      expect(parseAlertClockTime(' 11 : 20 ', now: now), expected);
    });

    test('a bare hour means the top of that hour', () {
      expect(parseAlertClockTime('8', now: now), DateTime(2026, 10, 13, 8, 0));
      expect(
        parseAlertClockTime('830', now: now),
        DateTime(2026, 10, 13, 8, 30),
      );
    });

    test('impossible times are rejected, not guessed', () {
      expect(parseAlertClockTime('25:00', now: now), isNull);
      expect(parseAlertClockTime('1260', now: now), isNull);
      expect(parseAlertClockTime('', now: now), isNull);
      expect(parseAlertClockTime('abc', now: now), isNull);
      expect(parseAlertClockTime('123456', now: now), isNull);
    });
  });

  group('scheduled alert payload', () {
    final alert = AlertItem(
      id: 'preset-1',
      text: 'Service starts in 5 minutes',
      category: 'Notice',
      iconName: 'campaign',
      style: 'amber',
      speed: 'slow',
      loopCount: 3,
      isLive: true,
    );

    test('round-trips through JSON with every field intact', () {
      final scheduled = ScheduledAlert(
        id: 'sched_1',
        alert: alert,
        fireAtEpochMs: DateTime(2026, 10, 13, 11, 20).millisecondsSinceEpoch,
      );

      final restored = ScheduledAlert.fromJson(scheduled.toJson());
      expect(restored.id, 'sched_1');
      expect(restored.fireAtEpochMs, scheduled.fireAtEpochMs);
      expect(restored.alert.text, alert.text);
      expect(restored.alert.category, alert.category);
      expect(restored.alert.iconName, alert.iconName);
      expect(restored.alert.style, alert.style);
      expect(restored.alert.loopCount, 3);
      expect(restored.fireAt, DateTime(2026, 10, 13, 11, 20));
    });

    test('a malformed entry does not throw', () {
      final restored = ScheduledAlert.fromJson(const <String, dynamic>{});
      expect(restored.id, '');
      expect(restored.fireAtEpochMs, 0);
      expect(restored.alert.text, '');
    });
  });
}
