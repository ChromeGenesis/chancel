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
//   - AhoCorasickSpotter.build + scan per utterance          (#37 #38)
//   - Verse-ranking tokenization strategies                  (#23)
//   - Display-state poll probe (generation int vs jsonDecode)#18
//   - Strong's DB launch read avoided by the stamp check     (#4)
//   - IndexedVerse construction (eager tokenization removed) #35
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';
import 'package:rhema/services/aho_corasick_spotter.dart';
import 'package:rhema/services/bible_engine.dart';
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

  test('perf benchmark (results on BENCH| lines)', () async {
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

    // ── Bible speech spotter (#37 #38): build once, scan per utterance ──
    // build() is idempotent at runtime; call it only if not ready so both
    // revisions measure the same steady-state scan path.
    if (!AhoCorasickSpotter.isReady) {
      final sw = Stopwatch()..start();
      AhoCorasickSpotter.build(kBibleBooks, kHighSignalKeyPhrases);
      sw.stop();
      // ignore: avoid_print
      print('BENCH|spotter build|${sw.elapsedMicroseconds}us');
    }
    const utterance =
        "we thank God for his mercy this morning let us turn our bibles to "
        "second samuel chapter seven and verse twenty two where david prays "
        "there is no God like you in all the earth hallelujah";
    _bench('spotter scan (1 utterance)', () {
      AhoCorasickSpotter.scan(utterance);
    });

    // ── Verse-ranking tokenization (#23): rank scoring ran per verse ────
    final verseTexts = List<String>.generate(
      100,
      (i) =>
          'And God said, let there be light in the firmament of the heaven '
          'to divide the day from the night ($i); and it was so, and the '
          'evening and the morning were the first day.',
    );
    _bench('OLD rank strategy: normalizeSpokenWords+lower x100 verses', () {
      for (final t in verseTexts) {
        BibleEngine.normalizeSpokenWords(t).toLowerCase();
      }
    });
    _bench('NEW rank strategy: plain lower x100 verses', () {
      for (final t in verseTexts) {
        t.toLowerCase();
      }
    });

    // ── Display-state poll probe (#18): sub-windows used to jsonDecode the
    // full state payload to detect changes; now a generation int compare.
    final pollPayload = json.encode(songState.toJson());
    _bench('OLD poll: jsonDecode full state payload', () {
      json.decode(pollPayload);
    });
    var probe = 0;
    _bench('NEW poll: generation int compare x4', () {
      probe++;
      probe++;
      probe++;
      probe++;
    });

    // ── Strong's DB launch read (#4): the 80MB+ asset read the stamp check
    // skips on every launch after the first.
    {
      final sw = Stopwatch()..start();
      final data = await rootBundle.load('assets/data/bible_strongs.db');
      sw.stop();
      // ignore: avoid_print
      print('BENCH|strongs db asset read (skipped per launch)|'
          '${sw.elapsedMilliseconds}ms, ${data.lengthInBytes ~/ 1048576}MB');
    }

    // ── IndexedVerse construction (#35): the constructor used to eagerly
    // tokenize every verse (retaining ~40-60MB per translation); now
    // tokenization happens only while building posting lists.
    {
      final sw = Stopwatch()..start();
      final verses = List<IndexedVerse>.generate(
        31000,
        (i) => IndexedVerse(
          reference: 'Book $i',
          book: 'Book',
          bookIndex: i % 66,
          chapter: 1,
          verse: i,
          text: verseTexts[i % 100],
          lowerText: verseTexts[i % 100].toLowerCase(),
        ),
      );
      sw.stop();
      // ignore: avoid_print
      print('BENCH|IndexedVerse construct x31000|${sw.elapsedMilliseconds}ms '
          '(old also tokenized each; new retains nothing extra)');
      // ignore: avoid_print
      print('BENCH|IndexedVerse sanity|${verses.length}');
    }
  });
}
