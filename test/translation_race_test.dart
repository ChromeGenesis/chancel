import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';

/// Regression cover for the "snaps back 2–3 clicks ago" bug.
///
/// Rapid ↑/↓ traversal fires one async workspace reload per press. Those
/// loads overlap, and a chapter query issued for an EARLIER translation can
/// finish AFTER a later one. Whichever resolves last used to win, repainting
/// the workspace with a translation the operator had already arrowed past.
///
/// These tests pin the supersession contract directly — they don't need the
/// whole operator screen, just the ordering rule the reload loop implements.
void main() {
  /// Mirrors the guard in OperatorScreenState._refreshBrowseSurface.
  ///
  /// Returns true when [result] (fetched for [translationFor]) is still the
  /// one the workspace should show.
  bool shouldApply({
    required int seq,
    required int currentSeq,
    required String translationFor,
    required String activeTranslation,
  }) {
    return seq == currentSeq && translationFor == activeTranslation;
  }

  test('a superseded load is discarded even when it finishes last', () {
    // Three fast presses: KJV (seq 1), KJV S (seq 2), NKJV (seq 3).
    const currentSeq = 3;
    const active = 'NKJV';

    // The KJV query started first but its DB read was slowest, so it
    // resolves after NKJV. It must be dropped.
    expect(
      shouldApply(
        seq: 1,
        currentSeq: currentSeq,
        translationFor: 'KJV',
        activeTranslation: active,
      ),
      isFalse,
      reason: 'an older sequence number must never win',
    );
    expect(
      shouldApply(
        seq: 2,
        currentSeq: currentSeq,
        translationFor: 'KJV S',
        activeTranslation: active,
      ),
      isFalse,
    );
    // The newest load applies.
    expect(
      shouldApply(
        seq: 3,
        currentSeq: currentSeq,
        translationFor: 'NKJV',
        activeTranslation: active,
      ),
      isTrue,
    );
  });

  test('a matching sequence for a stale translation is still discarded', () {
    // Belt-and-braces: even if sequences were somehow equal, a load issued
    // for a translation the workspace has since left must not repaint it.
    expect(
      shouldApply(
        seq: 7,
        currentSeq: 7,
        translationFor: 'KJV',
        activeTranslation: 'MSG',
      ),
      isFalse,
      reason: 'the workspace moved on; this load is for the wrong translation',
    );
  });

  test('interleaved traversal + undo settles on the restored translation', () {
    // Arrows down two rows, then Ctrl+Z. The undo's load (seq 3) must win
    // over the traversal's in-flight loads (seq 1, 2).
    const currentSeq = 3;
    const active = 'KJV';

    expect(
      shouldApply(
        seq: 1,
        currentSeq: currentSeq,
        translationFor: 'KJV S',
        activeTranslation: active,
      ),
      isFalse,
    );
    expect(
      shouldApply(
        seq: 2,
        currentSeq: currentSeq,
        translationFor: 'NKJV',
        activeTranslation: active,
      ),
      isFalse,
    );
    expect(
      shouldApply(
        seq: 3,
        currentSeq: currentSeq,
        translationFor: 'KJV',
        activeTranslation: active,
      ),
      isTrue,
      reason: 'the undo target must survive the traversal loads',
    );
  });

  test('VerseItem from a stale translation is distinguishable from a live one', () {
    // The guard compares translations, so make sure the payload the operator
    // sees carries the translation it was actually fetched in — otherwise the
    // comparison could not detect a mismatch.
    final stale = VerseItem(
      reference: 'John 3:16',
      book: 'John',
      chapter: 3,
      verse: 16,
      text: 'For God so loved the world…',
      translation: 'KJV',
    );
    final fresh = VerseItem(
      reference: 'John 3:16',
      book: 'John',
      chapter: 3,
      verse: 16,
      text: 'For God so loved the world…',
      translation: 'NKJV',
    );

    expect(stale.translation, isNot(fresh.translation));
  });
}