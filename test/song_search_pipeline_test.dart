// Covers the song-search pipeline fixes:
//   - SongDecodeCache keeps a stable sections identity (so the ranker's lyric
//     cache hits) but never serves stale lyrics or titles
//   - the phrase pre-filter puts punctuation-split phrase hits in the re-rank
//     window, which the punctuation-sensitive SQL LIKE boost could miss
//   - scripture search already keeps exact phrases above keyword matches

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/services/bible_engine.dart';
import 'package:rhema/services/song_engine_isolate.dart';
import 'package:rhema/services/song_search_ranker.dart';
import 'package:sqlite3/sqlite3.dart';

SongItem _song(String id, String title, String lines) => SongItem(
  id: id,
  title: title,
  artist: 'Artist',
  sections: [
    SongSection(name: 'Chorus', lines: [lines]),
  ],
);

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
