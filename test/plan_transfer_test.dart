import 'package:chancel/models/models.dart';
import 'package:chancel/services/plan_transfer_service.dart';
import 'package:flutter_test/flutter_test.dart';

ServicePlan _plan() => ServicePlan(
  id: 'plan-1',
  title: 'Sunday Morning',
  theme: 'Faith',
  leader: 'Worship Team',
  date: '2026-12-13',
  items: const [
    ServiceCueItem(
      id: 'cue-1',
      type: ServiceCueType.song,
      title: 'Amazing Grace',
      subtitle: 'John Newton',
      durationMinutes: 5,
      payload: {'songId': 'song-1'},
    ),
    ServiceCueItem(
      id: 'cue-2',
      type: ServiceCueType.scripture,
      title: 'John 3:16',
      durationMinutes: 3,
      payload: {'scriptureRef': 'John 3:16', 'translation': 'KJV'},
    ),
  ],
  createdAtEpochMs: 1000,
  updatedAtEpochMs: 2000,
);

void main() {
  test('a plan survives export and import', () {
    final restored = PlanTransferService.decode(
      PlanTransferService.encode(_plan()),
    );

    expect(restored, isNotNull);
    expect(restored!.title, 'Sunday Morning');
    expect(restored.leader, 'Worship Team');
    expect(restored.items, hasLength(2));
    expect(restored.items.first.type, ServiceCueType.song);
    expect(restored.items.first.songId, 'song-1');
    expect(restored.items.last.scriptureRef, 'John 3:16');
  });

  test('a foreign json file is rejected', () {
    expect(PlanTransferService.decode('{"format":"something-else"}'), isNull);
    expect(PlanTransferService.decode('not json'), isNull);
  });
}
