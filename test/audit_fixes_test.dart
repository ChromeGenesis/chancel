// Regression tests for the Sept 2026 audit fixes.
//
// Surviving coverage — the product behaviour those fixes actually changed:
//   - BibleEngine.cleanVerseText: editorial `{...}` annotations are stripped
//     while `{expansions}` are kept inline, and no literal `\1` leaks into
//     verse text (replaceAll instead of replaceAllMapped corrupted every
//     verse containing a mid-line punctuation mark);
//   - LiveSongSlidePayload.fromSection, the SSOT factory whose totalSlides is
//     a SECTION count (counting lyric lines broke arrow-key navigation), plus
//     its JSON round-trip — that is the wire format the projector window
//     restores a live slide from;
//   - HypothesisTracker half-life decay (math.pow, not the old Taylor exp)
//     and the drop of stale low-evidence hypotheses.
//
// Dropped deliberately: the video-cache JSON path-escaping probes (they
// asserted dart:convert itself, not app code), whitespace/null-input cases of
// cleanVerseText, the metadata-only restatement of the factory, and the
// section-index clamp arithmetic done on literals inside the test itself.

import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/services/bible_engine.dart';
import 'package:chancel/services/hypothesis_tracker.dart';
import 'package:chancel/services/aho_corasick_spotter.dart';

void main() {
  group('BibleEngine.cleanVerseText', () {
    test('strips editorial braced annotations', () {
      expect(
        BibleEngine.cleanVerseText('In the beginning {Heb: bara} God created'),
        'In the beginning God created',
      );
      expect(
        BibleEngine.cleanVerseText('the water {that is: the flood} prevailed'),
        'the water prevailed',
      );
    });

    test('keeps braced expansions inline', () {
      expect(
        BibleEngine.cleanVerseText('the {sea} was divided'),
        'the sea was divided',
      );
    });

    // THE regression: replaceAll(pattern, r'\1') replaced "<space><punct>"
    // with the LITERAL two characters backslash-1 instead of the captured
    // whitespace, corrupting every verse with a mid-text punctuation mark.
    test('does not inject literal backslash-1 around punctuation', () {
      final cleaned = BibleEngine.cleanVerseText('Grace be unto you , and peace');
      expect(cleaned.contains(r'\1'), isFalse,
          reason: 'replaceAll with r"\\1" wrote literal "\\1" into verse text');
      expect(cleaned.contains('\\'), isFalse);
      expect(cleaned, 'Grace be unto you, and peace');
    });
  });

  group('LiveSongSlidePayload.fromSection (SSOT)', () {
    final song = SongItem(
      id: 's1',
      title: 'Amazing Grace',
      artist: 'John Newton',
      sections: [
        const SongSection(name: 'Verse 1', lines: ['a', 'b', 'c', 'd']),
        const SongSection(name: 'Chorus', lines: ['e', 'f']),
        const SongSection(name: 'Verse 2', lines: ['g']),
      ],
    );

    test('totalSlides counts SECTIONS, not lyric lines', () {
      final payload = LiveSongSlidePayload.fromSection(song, song.sections[0], 0);
      // 3 sections (7 lyric lines total) — the two call sites that counted
      // lines produced "1/7" and broke arrow-key navigation (slideIndex is a
      // section index).
      expect(payload.totalSlides, 3);
      expect(payload.slideIndex, 0);
      expect(payload.sectionName, 'Verse 1');
      expect(payload.lines, song.sections[0].lines);
    });

    test('JSON round-trip', () {
      final payload = LiveSongSlidePayload.fromSection(song, song.sections[1], 1);
      final restored = LiveSongSlidePayload.fromJson(payload.toJson());
      expect(restored.songId, payload.songId);
      expect(restored.sectionName, payload.sectionName);
      expect(restored.slideIndex, payload.slideIndex);
      expect(restored.totalSlides, payload.totalSlides);
      expect(restored.lines, payload.lines);
    });
  });

  group('HypothesisTracker decay', () {
    test('decays roughly by half after one half-life', () {
      final tracker = HypothesisTracker(decayHalfLifeSeconds: 30);
      AhoCorasickSpotter.build(
        BibleEngine.books,
        const [], // no key phrases needed for this probe
      );
      tracker.accumulate([
        const SpotterMatch(
          bookName: 'John',
          score: 0.80,
          kind: SpotterMatchKind.exactBook,
          matchedText: 'john',
        ),
      ]);
      final initial = tracker.hypotheses.first.evidenceScore;
      expect(initial, closeTo(0.80, 0.001));

      // Backdate the hypothesis by one half-life, then trigger a decay pass.
      tracker.hypotheses.first.lastSeen =
          DateTime.now().subtract(const Duration(seconds: 30));
      // topAboveThreshold applies decay on read.
      tracker.topAboveThreshold(99.0);
      final decayed = tracker.hypotheses.first.evidenceScore;
      expect(decayed, closeTo(initial / 2, 0.05),
          reason: 'math.pow half-life decay replaced the Taylor-series exp');
    });

    test('decay drops stale low-evidence hypotheses entirely', () {
      final tracker = HypothesisTracker(decayHalfLifeSeconds: 30);
      tracker.accumulate([
        const SpotterMatch(
          bookName: 'John',
          score: 0.10,
          kind: SpotterMatchKind.exactBook,
          matchedText: 'john',
        ),
      ]);
      tracker.hypotheses.first.lastSeen =
          DateTime.now().subtract(const Duration(minutes: 10));
      tracker.topAboveThreshold(99.0);
      expect(tracker.hypotheses, isEmpty);
    });
  });
}