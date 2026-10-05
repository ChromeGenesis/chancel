// Verifies cue reordering in the sidebar schedule tray. The tray renders a
// ReorderableListView whose onReorderItem calls [ScheduleTrayService
// .reorderCues], so the index arithmetic and undo are what can actually be
// wrong here.
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';
import 'package:rhema/services/schedule_tray_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

ServiceCueItem _cue(String id) => ServiceCueItem(
  id: id,
  type: ServiceCueType.song,
  title: id,
  durationMinutes: 1,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('reorderCues moves a cue and undo restores the old order', () async {
    final service = ScheduleTrayService.instance;
    service.clear();
    await service.addCue(_cue('a'));
    await service.addCue(_cue('b'));
    await service.addCue(_cue('c'));
    expect(service.items.map((c) => c.id), ['a', 'b', 'c']);

    // Dragging 'c' above 'a' reports oldIndex 2, newIndex 0.
    await service.reorderCues(2, 0);
    expect(service.items.map((c) => c.id), ['c', 'a', 'b']);

    // Dragging 'c' down past the end reports oldIndex 0, newIndex 3.
    await service.reorderCues(0, 3);
    expect(service.items.map((c) => c.id), ['a', 'b', 'c']);

    expect(service.canUndo, isTrue);
    await service.undo();
    expect(service.items.map((c) => c.id), ['c', 'a', 'b']);
  });
}
