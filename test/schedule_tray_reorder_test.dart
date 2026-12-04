// Verifies cue reordering in the sidebar schedule tray. The tray renders a
// ReorderableListView whose onReorderItem calls [ScheduleTrayService.moveCue],
// so the index contract and undo are what can actually be wrong here.
//
// Index contract: onReorderItem reports POST-REMOVAL indices. Flutter already
// discounts the lifted item (reorderable_list.dart `_handleReorderItem`), so
// moveCue must not adjust again. The regression tests below pin that.
//
// Survivors: the forward double-discount regression, the out-of-range clamp,
// the undo restore, and the fact that a no-op move pushes no undo frame.
// Dropped deliberately: the plain backward drag (the undo test already drives
// moveCue(2, 0) and asserts the same ['c', 'a', 'b'] outcome, so the guarantee
// is pinned once) and the adjacent forward swap (a sub-case of the regression
// above). Gesture-level reordering is covered in
// test/schedule_tray_drag_handle_test.dart. Do not re-add either.
import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/models/models.dart';
import 'package:chancel/services/schedule_tray_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

ServiceCueItem _cue(String id) => ServiceCueItem(
  id: id,
  type: ServiceCueType.song,
  title: id,
  durationMinutes: 1,
);

List<String> _ids(ScheduleTrayService s) => s.items.map((c) => c.id).toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final service = ScheduleTrayService.instance;
    // The service is a process-wide singleton, so both the items and the undo
    // stack survive between tests. clear() resets the items; tests that care
    // about the undo stack reset it explicitly.
    await service.clear();
    await service.addCue(_cue('a'));
    await service.addCue(_cue('b'));
    await service.addCue(_cue('c'));
    expect(_ids(service), ['a', 'b', 'c']);
  });

  test('forward drag is not discounted twice (regression)', () async {
    final service = ScheduleTrayService.instance;
    // Dragging 'a' to the last slot reports post-removal index 2, not 3.
    // Re-adjusting inside moveCue used to send it to index 1 instead.
    await service.moveCue(0, 2);
    expect(_ids(service), ['b', 'c', 'a']);
  });

  test('out-of-range indices are clamped, not thrown', () async {
    final service = ScheduleTrayService.instance;
    await service.moveCue(0, 99);
    expect(_ids(service), ['b', 'c', 'a']);
  });

  test('undo restores the previous order', () async {
    final service = ScheduleTrayService.instance;
    await service.moveCue(2, 0);
    expect(_ids(service), ['c', 'a', 'b']);
    expect(service.canUndo, isTrue);
    await service.undo();
    expect(_ids(service), ['a', 'b', 'c']);
  });

  test('a no-op move changes nothing and pushes no undo frame', () async {
    final service = ScheduleTrayService.instance;
    // One real move, so there is exactly one undo frame to consume.
    await service.moveCue(2, 0);
    expect(_ids(service), ['c', 'a', 'b']);

    await service.moveCue(1, 1);
    expect(_ids(service), ['c', 'a', 'b']);

    // If the no-op had pushed a frame, this undo would be a self-undo and
    // leave [c, a, b] in place. Reaching [a, b, c] proves it pushed nothing.
    await service.undo();
    expect(_ids(service), ['a', 'b', 'c']);
  });
}