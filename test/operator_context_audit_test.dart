import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/screens/operator/order_of_service/service_inspector_pane.dart';

/// The inspector resolves a cue's scripture asynchronously. Selecting a new
/// cue starts a fresh load while the previous one may still be in flight, so a
/// slow earlier resolution must not land last and repaint the pane with
/// wording for a cue the operator already moved off.
void main() {
  group('isStaleScriptureResult', () {
    test('accepts the result of the newest load for the still-selected cue', () {
      expect(
        ServiceInspectorPaneState.isStaleScriptureResult(
          mounted: true,
          seq: 7,
          latestSeq: 7,
          requestedCueId: 'cue_a',
          selectedCueId: 'cue_a',
        ),
        isFalse,
      );
    });

    test('discards a slow earlier load that landed after a newer one', () {
      expect(
        ServiceInspectorPaneState.isStaleScriptureResult(
          mounted: true,
          seq: 6,
          latestSeq: 7,
          requestedCueId: 'cue_a',
          selectedCueId: 'cue_b',
        ),
        isTrue,
        reason: 'a superseded resolution must not win the race',
      );
    });

    test('discards a result whose cue is no longer the selected one', () {
      expect(
        ServiceInspectorPaneState.isStaleScriptureResult(
          mounted: true,
          seq: 7,
          latestSeq: 7,
          requestedCueId: 'cue_a',
          selectedCueId: 'cue_b',
        ),
        isTrue,
        reason: 'matching sequences still do not make the wrong cue current',
      );
    });

    test('discards anything after the pane is disposed', () {
      expect(
        ServiceInspectorPaneState.isStaleScriptureResult(
          mounted: false,
          seq: 7,
          latestSeq: 7,
          requestedCueId: 'cue_a',
          selectedCueId: 'cue_a',
        ),
        isTrue,
      );
    });
  });
}