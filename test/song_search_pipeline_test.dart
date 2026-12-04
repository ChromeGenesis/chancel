// Covers the song-search pipeline, end to end, at every layer where a phrase
// query can be lost or mis-ranked:
//   - SongDecodeCache keeps a stable sections identity (so the ranker's lyric
//     cache hits) but never serves stale lyrics or titles
//   - the phrase pre-filter puts punctuation-split phrase hits in the re-rank
//     window, which the punctuation-sensitive SQL LIKE boost could miss
//   - an exact contiguous lyric phrase outranks a song that merely contains
//     every query token scattered about (the reported wrong-song bug), driven
//     through SongEngine.searchSongs and through the raw scorer
//   - phrase folding survives lyric punctuation ("Lord, come" / "lord come")
//   - scripture search already keeps exact phrases above keyword matches
// Dropped deliberately: the title/artist-vs-lyrics tier test (subsumed by the
// scoring order asserted above) and any assertion about what the search field
// or result rows look like.
// (Absorbed song_phrase_search_test.dart so the phrase-tier guarantee lives in
// one file instead of two overlapping ones.)

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/services/bible_engine.dart';
import 'package:chancel/services/song_engine.dart';
import 'package:chancel/services/song_engine_isolate.dart';
import 'package:chancel/services/song_search_ranker.dart';
import 'package:sqlite3/sqlite3.dart';

SongItem _song(String id, String title, String lines) => SongItem(
  id: id,
  title: title,
  artist: 'Artist',
  sections: [
    SongSection(name: 'Chorus', lines: [lines]),
  ],
);

SongItem _phraseSong(
  String id,
  String title,
  String artist,
  List<String> lines, {
  String section = 'Chorus',
}) => SongItem(
  id: id,
  title: title,
  artist: artist,
  sections: [SongSection(name: section, lines: lines)],
);

double _score(SongItem s, String query) {
  final prep = SongSearchRanker.prepareQuery(query);
  return SongSearchRanker.scoreSong(
    title: s.title,
    artist: s.artist,
    sections: s.sections,
    queryLower: prep.queryLower,
    rawTokens: prep.rawTokens,
    evalTokens: prep.evalTokens,
  );
}

Map<String, dynamic> _row(SongItem s) => {
  'id': s.id,
  'title': s.title,
  'artist': s.artist,
  'key': 'C',
  'ccli': '',
  'category': 'Worship',
  'sections_json': jsonEncode(s.sections.map((x) => x.toJson()).toList()),
};

void main() {
  test('decode cache reuses unchanged songs and refreshes changed ones', () {
    final cache = SongDecodeCache();
    final row = _row(_song('a', 'Amazing Grace', 'Now let us praise'));

    // Unchanged row must yield the same instance, otherwise the ranker's
    // identity-keyed lyric cache misses on every keystroke.
    expect(identical(cache.fromRow(row), cache.fromRow(row)), isTrue);
    expect(cache.length, 1);

    // Changed lyrics must not be served from cache.
    final newLyrics = _row(_song('a', 'Amazing Grace', 'Totally rewritten'));
    final afterLyrics = cache.fromRow(newLyrics);
    expect(identical(afterLyrics, cache.fromRow(row)), isFalse);
    expect(afterLyrics.sections.single.lines, ['Totally rewritten']);

    // Changed title must invalidate too.
    final newTitle = _row(
      _song('a', 'Amazing Grace (Live)', 'Totally rewritten'),
    );
    expect(cache.fromRow(newTitle).title, 'Amazing Grace (Live)');

    cache.clear();
    expect(cache.length, 0);
  });

  test('exact contiguous lyric phrase beats scattered token coverage', () {
    // The reported failure: `searchSongs('You are the wisdom')` ranked this
    // fragmented song *above* the one holding the phrase verbatim, and only
    // surfaced the right song once the query was widened. Driven through
    // SongEngine.searchSongs so this covers the real entry point.
    final engine = SongEngine.instance;
    engine.debugSetSongs([
      _phraseSong('exact', 'Wonderful', 'Some Artist', [
        'You are the wisdom before time began',
        'You are the power that has no name',
      ], section: 'Verse 1'),
      _phraseSong('fragmented', 'You Are The World', 'Wisdom Collective', [
        'The world stands still',
        'Wisdom has a name',
        'You are welcome here',
      ]),
    ]);

    const query = 'You are the wisdom';
    final short = engine.searchSongs(query).map((s) => s.id).toList();
    final widened = engine
        .searchSongs('$query before time began')
        .map((s) => s.id)
        .toList();
    expect(short.first, 'exact');
    expect(widened.first, 'exact');

    // And the tier, not luck, is what does it.
    expect(
      _score(engine.songs.firstWhere((s) => s.id == 'exact'), query),
      greaterThan(
        _score(engine.songs.firstWhere((s) => s.id == 'fragmented'), query),
      ),
    );
  });

  test('phrase matching survives punctuation in the lyric', () {
    // "Lord, come" must match the lyric "Lord, come and give you" — before,
    // the comma split the sequence and it silently fell back to token coverage.
    const query = 'lord come and give you';
    final punctuated = _phraseSong('punctuated', 'Some Song', 'Some Band', [
      'Lord, come and give you strength!',
    ]);
    final scattered = _phraseSong('scattered', 'Give', 'Lord Come You', [
      'Lord, we give you all',
      'Come and go',
    ]);

    expect(
      SongSearchRanker.phraseText('Lord, come  and--give!'),
      'lord come and give',
    );
    expect(_score(punctuated, query), greaterThan(_score(scattered, query)));
  });

  test('phrase pre-filter pulls punctuation-split phrases into the window', () {
    // Read-only: this is the shipped release asset (gitignored, fetched from
    // the rhema-data-v1 release). Opening it read-write lets SQLite rewrite the
    // file, which silently changes its sha256 and breaks the manifest check.
    // A read-only open still *creates* a 0-byte file at a wrong path, so the
    // existence check comes first.
    final file = File('assets/data/worship_songs.db');
    expect(
      file.existsSync(),
      isTrue,
      reason: 'run `python3 scripts/fetch_data_assets.py` before this test',
    );
    final db = sqlite3.open(file.path, mode: OpenMode.readOnly);

    // Find a real lyric phrase that is contiguous as words but NOT as a raw
    // substring, so the punctuation-sensitive LIKE boost cannot see it while
    // the FTS tokenizer can.
    String? phrase;
    String? ownerId;
    final songs = db.select('SELECT id, sections_json FROM songs LIMIT 600');
    for (final s in songs) {
      final raw = s['sections_json'] as String;
      for (final m in RegExp(r'"([^"]{40,})"').allMatches(raw)) {
        final line = SongSearchRanker.phraseText(m.group(1)!);
        final words = line
            .split(RegExp(r'\s+'))
            .where((w) => w.length > 2)
            .toList();
        if (words.length < 5) continue;
        final rawLower = m.group(1)!.toLowerCase().replaceAll("'", '');
        for (var i = 0; i + 3 < words.length; i++) {
          final p = words.skip(i).take(4).join(' ');
          if (rawLower.contains(p)) continue;
          if (!line.contains(p)) continue;
          phrase = p;
          ownerId = s['id'] as String;
          break;
        }
        if (phrase != null) break;
      }
      if (phrase != null) break;
    }

    // Skip rather than fail if the bundled data has no such phrase.
    if (phrase == null) {
      db.close();
      return;
    }

    final prep = SongSearchRanker.prepareQuery(phrase);
    expect(prep.phraseFts, isNotEmpty);

    // The pre-filter finds the owner even though LIKE cannot.
    final phraseRows = db.select(kSongFtsPhraseSql, [prep.phraseFts]);
    expect(phraseRows.map((r) => r['id']), contains(ownerId));
    expect(phraseRows.length, lessThanOrEqualTo(kMaxReRankedRows));

    // The pre-filter seeds the window first, so the owner is re-ranked in Dart.
    final mainRows = db.select(kSongFtsSql, [
      prep.queryLower,
      '${prep.queryLower}%',
      '%${prep.queryLower}%',
      prep.ftsTokens,
    ]);
    final window = <String>{
      for (final r in phraseRows.take(kMaxReRankedRows)) r['id'] as String,
      for (final r in mainRows.take(kMaxReRankedRows)) r['id'] as String,
    };
    expect(window, contains(ownerId));
    db.close();
  });

  test('scripture search ranks an exact phrase above any keyword match', () {
    // Guards the tier separation the song ranker lacked: the verbatim phrase
    // floor (8,500) must stay above the keyword ceiling (8,300).
    final weakestPhrase = SearchConfidenceScorer.scoreVerbatimPhrase(
      normalizedQuery: 'in him',
      verseText:
          'a much longer verse so the density bonus is near zero '
          'and only the base tier applies here',
      hasExactWordBoundary: true,
    );
    final strongestKeywords = SearchConfidenceScorer.scoreKeywordMatch(
      matchedKeywords: 5,
      totalKeywords: 5,
      inSequenceCount: 5,
      proximityFraction: 1.0,
      densityFraction: 1.0,
    );

    expect(weakestPhrase, greaterThan(strongestKeywords));

    // A curated topic match may still outrank a weak keyword match, but must
    // never outrank an exact phrase.
    final strongestTopic = SearchConfidenceScorer.scoreTopicMatch(
      matchFraction: 1.0,
      significantWordCount: 3,
    );
    expect(strongestTopic, lessThan(weakestPhrase));
  });
}

