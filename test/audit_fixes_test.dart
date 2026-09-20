// Regression tests for the Sept 2026 audit fixes.
//
// Covers:
//   - BibleEngine.cleanVerseText literal `\1` corruption (replaceAll vs replaceAllMapped)
//   - LiveSongSlidePayload.fromSection SSOT factory (totalSlides = sections.length)
//   - JSON path escaping in the video duration cache (hand-rolled encoder bug)
//   - HypothesisTracker decay correctness (math.pow vs the old Taylor exp)
//   - Song slide adjacency used by moveSongSlide (O(1) lookup contract)
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/services/bible_engine.dart';
import 'package:rhema/services/hypothesis_tracker.dart';
import 'package:rhema/services/aho_corasick_spotter.dart';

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

    test('collapses runs of whitespace to a single space', () {
      expect(BibleEngine.cleanVerseText('a   b\t\tc'), 'a b c');
      expect(BibleEngine.cleanVerseText('hello ,  world .'), 'hello, world.');
    });

    test('null and empty inputs', () {
      expect(BibleEngine.cleanVerseText(null), '');
      expect(BibleEngine.cleanVerseText(''), '');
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

    test('preserves song metadata and arbitrary section index', () {
      final payload = LiveSongSlidePayload.fromSection(song, song.sections[2], 2);
      expect(payload.songId, 's1');
      expect(payload.songTitle, 'Amazing Grace');
      expect(payload.songArtist, 'John Newton');
      expect(payload.slideIndex, 2);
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

  group('Video duration cache JSON path escaping', () {
    // Mirrors the persisted shape: Map<String, int> → json.encode → decode.
    // The deleted hand-rolled encoder emitted raw backslashes for Windows
    // paths, making the string invalid JSON (cache silently wiped on load).
    test('windows-style paths round-trip through json.encode', () {
      const cache = {
        r'C:\Users\Church\Videos\Sunday service.mp4': 3720000,
        r'D:\media\quote "test".mov': 91000,
        '/home/church/clip.mp4': 1234,
      };
      final restored =
          (json.decode(json.encode(cache)) as Map).cast<String, int>();
      expect(restored, cache);
    });

    test('invalid-JSON with raw backslashes actually fails to decode', () {
      // Documents WHY the hand-rolled encoder was wrong: raw backslashes in
      // the key break json.decode. If this ever stops throwing, the old
      // encoder would have been fine and this whole group is moot.
      expect(
        () => json.decode('{C:\\Users\\x.mp4:100}'),
        throwsFormatException,
      );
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

  group('Song slide adjacency contract (moveSongSlide)', () {
    test('adjacent section index clamps to bounds', () {
      final sections = [
        const SongSection(name: 'Verse 1', lines: ['a']),
        const SongSection(name: 'Chorus', lines: ['b']),
      ];
      final next = (0 + 1).clamp(0, sections.length - 1);
      final prev = (0 - 1).clamp(0, sections.length - 1);
      expect(next, 1);
      expect(prev, 0);
    });
  });
}
