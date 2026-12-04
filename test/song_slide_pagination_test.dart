// Covers the song slide pagination contract:
//   - the orphan rule: a trailing single-row chunk is absorbed by the slide
//     before it instead of becoming a half-empty sheet of its own
//   - the absorption never crosses a section edge
//   - collapsed repeat runs ("x2"/"x3") count as ONE row against the cap, while
//     the lines handed to the projector stay expanded (sing-order invariant)
//   - flat slide indexes, part numbering and "SECTION (CONT.)" labels
// Dropped deliberately: the 5-row default constant, the at-cap/tight-cap
// variants of the orphan rule (restated by the two boundary tests below), and
// the slidesForSection/fromSection/empty-section projections — the SSOT
// fromSection factory is covered by audit_fixes_test.dart.

import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/models/models.dart';

SongSection _section(String name, int rows) => SongSection(
  name: name,
  lines: List.generate(rows, (i) => '$name line ${i + 1}'),
);

SongItem _song(List<SongSection> sections) => SongItem(
  id: 'song-test',
  title: 'Test Song',
  artist: 'Test Artist',
  sections: sections,
);

List<LiveSongSlidePayload> _slides(SongItem song, int cap) =>
    LiveSongSlidePayload.slidesForSong(song, maxLinesPerSlide: cap);

void main() {
  group('orphan rule', () {
    test('6 rows at cap 5 stay on one slide instead of 5 + 1', () {
      final slides = _slides(_song([_section('Chorus', 6)]), 5);
      expect(slides, hasLength(1));
      expect(slides.single.lines, hasLength(6));
      expect(slides.single.partCount, 1);
    });

    test('7 rows split 5 + 2 (no orphan to absorb)', () {
      final slides = _slides(_song([_section('Chorus', 7)]), 5);
      expect(slides.map((s) => s.lines.length), [5, 2]);
      expect(slides.map((s) => s.partCount), [2, 2]);
    });

    test('the absorbed row never merges across a section edge', () {
      final slides = _slides(
        _song([_section('Verse 1', 6), _section('Verse 2', 6)]),
        5,
      );
      expect(slides, hasLength(2));
      expect(slides.map((s) => s.sectionName), ['Verse 1', 'Verse 2']);
      expect(slides.map((s) => s.lines.length), [6, 6]);
      expect(slides.map((s) => s.partCount), [1, 1]);
    });

    test('a collapsed repeat run counts as one row against the cap', () {
      // 4 plain rows + an x2 run = 5 display rows, well inside a 5-row cap.
      final slides = _slides(
        _song([
          SongSection(
            name: 'Chorus',
            lines: [
              ...List.generate(4, (i) => 'line ${i + 1}'),
              'line 4 x2',
            ],
          ),
        ]),
        5,
      );
      expect(slides, hasLength(1));
      expect(slides.single.lines, hasLength(6));
      expect(SongSection.collapseRuns(slides.single.lines), hasLength(4));
    });
  });

  group('numbering', () {
    test('part counts, labels and flat indexes span the whole song', () {
      final song = _song([_section('Verse 1', 7), _section('Chorus', 3)]);
      final slides = _slides(song, 5);

      expect(slides, hasLength(3));
      expect(slides.map((s) => s.slideIndex), [0, 1, 2]);
      expect(slides.every((s) => s.totalSlides == 3), isTrue);
      expect(slides.map((s) => s.partIndex), [0, 1, 0]);
      expect(slides.map((s) => s.partCount), [2, 2, 1]);
      // Continuations are spelled out. The old "Verse 1 1/2" ran into the
      // slide counter on the projector and read as "VERSE 11/2".
      expect(slides.map((s) => s.displaySectionName), [
        'Verse 1',
        'Verse 1 (cont.)',
        'Chorus',
      ]);
      expect(slides.map((s) => s.sectionIndex), [0, 0, 1]);
    });
  });
}
