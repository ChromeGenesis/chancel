// Performance benchmark for the hot paths touched by the perf audit series.
//
// Run it the same way in two checkouts (pre-fix baseline and HEAD) and diff
// the printed numbers:
//
//   flutter test test/perf_bench_test.dart
//
// Benchmarks only pure-Dart / headless-measurable paths:
//   - SongSearchRanker.prepareQuery / scoreSong / rankSongs  (#10 #11 #24 #25)
//   - findBestLyricMatch batch (tile lyric rows)             (#27)
//   - DisplayState.toJson payload size + serialize time      (#19)
//   - ThemeData construction (cached vs rebuilt per access)  (#29)
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';
import 'package:rhema/services/display_sync.dart';
import 'package:rhema/services/song_search_ranker.dart';
import 'package:rhema/services/theme_service.dart';

const _runs = 20;
const _warmup = 3;

double _bench(String label, void Function() body) {
  for (var i = 0; i < _warmup; i++) {
    body();
  }
  final sw = Stopwatch()..start();
  for (var i = 0; i < _runs; i++) {
    body();
  }
  sw.stop();
  final perRun = sw.elapsedMicroseconds / _runs;
  // ignore: avoid_print
  print('BENCH|$label|${perRun.toStringAsFixed(1)}us');
  return perRun;
}

List<SongItem> _syntheticLibrary(int count) {
  final words = [
    'glory', 'hallelujah', 'ocean', 'grace', 'redeemer', 'joy', 'light',
    'fire', 'spirit', 'worthy', 'lamb', 'throne', 'forever', 'faithful',
    'mountain', 'river', 'shadow', 'morning', 'mercy', 'love',
  ];
  final songs = <SongItem>[];
  for (var i = 0; i < count; i++) {
    final sections = <SongSection>[];
    for (var s = 0; s < 6; s++) {
      final lines = List<String>.generate(
        5,
        (l) =>
            '${words[(i + s) % words.length]} ${words[(i + l) % words.length]} '
            '${words[(s + l + 3) % words.length]} to the King of kings',
      );
      sections.add(
        SongSection(name: s.isEven ? 'Verse ${s + 1}' : 'Chorus', lines: lines),
      );
    }
    songs.add(
      SongItem(
        id: 'song_$i',
        title: '${words[i % words.length]} song $i',
        artist: 'Artist ${i % 50}',
        sections: sections,
      ),
    );
  }
  return songs;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('perf benchmark (results on BENCH| lines)', () {
    final library = _syntheticLibrary(1000);
    final queries = [
      'joy',
      'glory hallelujah',
      'worthy is the lamb',
      'ocean of grace forever faithful',
    ];

    // Query prep (runs once per search)
    _bench('prepareQuery x4', () {
      for (final q in queries) {
        SongSearchRanker.prepareQuery(q);
      }
    });

    // Per-keystroke scoring over the whole library (#11/#24/#25 path)
    _bench('scoreSong over 1000 songs x4 queries', () {
      for (final q in queries) {
        final qPrep = SongSearchRanker.prepareQuery(q);
        for (final s in library) {
          SongSearchRanker.scoreSong(
            title: s.title,
            artist: s.artist,
            sections: s.sections,
            queryLower: qPrep.queryLower,
            rawTokens: qPrep.rawTokens,
            evalTokens: qPrep.evalTokens,
          );
        }
      }
    });

    // Rank end-to-end (score + sort + usage tiebreak)
    _bench('rankSongs 1000 songs x4 queries', () {
      for (final q in queries) {
        SongSearchRanker.rankSongs(library, q);
      }
    });

    // Lyric-match rows for a result page of 15 tiles (#27)
    final results = SongSearchRanker.rankSongs(library, 'glory hallelujah');
    _bench('findBestLyricMatch 15 tiles', () {
      for (final s in results.take(15)) {
        SongSearchRanker.findBestLyricMatch(s, 'glory hallelujah');
      }
    });

    // Interlinear-heavy IPC payload (#19): 40 words of Strong's data riding
    // along on every commit when the live content is a song.
    final interlinear = List<InterlinearWordData>.generate(
      40,
      (i) => InterlinearWordData(
        original: 'אֱלֹהִים$i',
        strongs: 'H43$i',
        english: 'God, god, judge $i',
        definition:
            'god, judge, god of power, mighty one, exceeding God of majesty $i',
        parsing: 'noun masculine plural',
        isHebrew: true,
      ),
    );
    final songState = DisplayState(
      contentType: ContentType.song,
      isLive: true,
      activeSongSlide: LiveSongSlidePayload(
        songId: 's1',
        songTitle: 'Glory',
        songArtist: 'A',
        sectionName: 'Chorus',
        lines: List.generate(6, (i) => 'line $i of the chorus'),
        slideIndex: 1,
        totalSlides: 6,
      ),
      activeScripture: VerseItem(
        reference: 'Psalm 119:105',
        book: 'Psalm',
        chapter: 119,
        verse: 105,
        text: 'Your word is a lamp to my feet and a light to my path.',
        translation: 'KJV',
      ),
      interlinearWords: interlinear,
      showInterlinear: true,
    );
    String jsonStr = '';
    _bench('DisplayState.toJson (stale scripture+interlinear)', () {
      jsonStr = json.encode(songState.toJson());
    });
    // ignore: avoid_print
    print('BENCH|payload bytes|${jsonStr.length}');

    // ThemeData construction (#29): cached getter in new code vs full rebuild
    // (GoogleFonts text theme, extensions) in old code.
    _bench('ThemeData access x4 (dark+light)', () {
      AppThemeService.darkTheme;
      AppThemeService.darkTheme;
      AppThemeService.lightTheme;
      AppThemeService.lightTheme;
    });
  });
}
