import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/screens/operator/order_of_service/service_inspector_pane.dart';

/// The inspector resolves a cue's scripture asynchronously. Selecting a new
/// cue starts a fresh load while the previous one may still be in flight, so a
/// slow earlier resolution must not land last and repaint the pane with
/// wording for a cue the operator already moved off.
///
/// Survivors cover all three outcomes of that guard — the newest load for the
/// still-selected cue is accepted, and both a superseded sequence number and
/// a resolved-but-no-longer-selected cue are dropped. This file is the single
/// home for the "stale async result must not win" guarantee after
/// test/translation_race_test.dart was deleted (it asserted a copy of the rule
/// defined inside the test, so reverting the production guard would not have
/// failed it).
///
/// Dropped deliberately: the post-dispose case — `mounted` is the standard
/// Flutter dispose guard rather than a load-ordering rule. Do not re-add it.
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
  });
}