// Covers the song slide pagination contract:
//   - the 5-row default cap shared by the theme setting and the paginator
//   - the orphan rule: a trailing single-row chunk is absorbed by the slide
//     before it instead of becoming a half-empty sheet of its own
//   - flat slide indexes, part numbering and "SECTION (CONT.)" labels
//   - collapsed repeat runs (an "x6" vamp) count as ONE row, while the lines
//     handed to the projector stay expanded (sing-order invariant)

import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';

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
  group('default split threshold', () {
    test('is 5 rows, shared by the paginator and the theme setting', () {
      expect(LiveSongSlidePayload.defaultMaxLinesPerSlide, 5);
      expect(DisplayThemeConfig().slideLines, 5);
      expect(DisplayThemeConfig.fromJson(<String, dynamic>{}).slideLines, 5);
      expect(DisplayThemeConfig().toJson()['slideLines'], 5);
    });

    test('a section at the cap stays a single slide', () {
      final slides = _slides(_song([_section('Chorus', 5)]), 5);
      expect(slides, hasLength(1));
      expect(slides.single.lines, hasLength(5));
      expect(slides.single.partCount, 1);
    });
  });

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

    test('11 rows split 5 + 6, never 5 + 5 + 1', () {
      final slides = _slides(_song([_section('Chorus', 11)]), 5);
      expect(slides.map((s) => s.lines.length), [5, 6]);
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

    test('holds for the tightest caps too', () {
      // cap 2: 5 rows would chunk 2 + 2 + 1 -> 2 + 3.
      final tight = _slides(_song([_section('Vamp', 5)]), 2);
      expect(tight.map((s) => s.lines.length), [2, 3]);

      // cap 3: 4 rows would chunk 3 + 1 -> a single 4-row slide.
      final three = _slides(_song([_section('Vamp', 4)]), 3);
      expect(three, hasLength(1));
      expect(three.single.lines, hasLength(4));
    });

    test('a collapsed repeat run can be the absorbed orphan row', () {
      // 5 plain rows + an "x3" run = 6 display rows, 8 expanded lines.
      final section = SongSection(
        name: 'Outro',
        lines: [...List.generate(5, (i) => 'line ${i + 1}'), 'line 5 x3'],
      );
      final slides = _slides(_song([section]), 5);
      expect(slides, hasLength(1));
      expect(slides.single.lines, hasLength(8));
      expect(slides.single.lines.last, 'line 5');
    });
  });

  group('repeat runs', () {
    test('an x6 vamp is one display row and one slide', () {
      final slides = _slides(
        _song([SongSection(name: 'Vamp', lines: const ['i pray x6'])]),
        5,
      );
      expect(slides, hasLength(1));
      expect(slides.single.partCount, 1);
      // Lines stay expanded for sing-order; the projector collapses them.
      expect(slides.single.lines, hasLength(6));
      expect(SongSection.collapseRuns(slides.single.lines).single.count, 6);
    });

    test('a repeated run counts as one row against the cap', () {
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

    test('slidesForSection lists one section only, in order', () {
      final song = _song([_section('Verse 1', 7), _section('Chorus', 3)]);
      final verse = LiveSongSlidePayload.slidesForSection(
        song,
        0,
        maxLinesPerSlide: 5,
      );
      expect(verse.map((s) => s.partIndex), [0, 1]);
      expect(verse.every((s) => s.sectionName == 'Verse 1'), isTrue);
      expect(
        LiveSongSlidePayload.slidesForSection(
          song,
          1,
          maxLinesPerSlide: 5,
        ).map((s) => s.sectionName),
        ['Chorus'],
      );
    });

    test('fromSection projects the first sub-slide of the section', () {
      final song = _song([_section('Verse 1', 7), _section('Chorus', 3)]);
      final slide = LiveSongSlidePayload.fromSection(
        song,
        song.sections[0],
        0,
        maxLinesPerSlide: 5,
      );
      expect(slide.sectionIndex, 0);
      expect(slide.partIndex, 0);
      expect(slide.partCount, 2);
      expect(slide.slideIndex, 0);
      expect(slide.lines, hasLength(5));
    });

    test('empty sections keep a place in the flat index', () {
      final slides = _slides(
        _song([_section('Intro', 0), _section('Chorus', 2)]),
        5,
      );
      expect(slides, hasLength(2));
      expect(slides.first.lines, isEmpty);
      expect(slides.last.slideIndex, 1);
      expect(slides.last.lines, hasLength(2));
    });
  });
}
