// Benchmark: current Dart-side rerank pipeline vs SQL-side ranking.
//
// Pipeline A (current app): kSongFtsSql (FTS5 MATCH, LIMIT 100) -> parse all
// 100 rows incl. sections_json -> SongSearchRanker.rankSongs.
//
// Pipeline B (proposed): one SQL query that computes bm25 + title/artist/
// phrase boosts and returns the final top-20; Dart parses only 20 rows.
//
// Run: dart run tool/search_bench.dart
import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'bench/song_models.dart';
import 'bench/song_search_ranker.dart';

const kSongFtsSql = '''
  SELECT s.id, s.title, s.artist, s.key, s.ccli, s.category, s.sections_json,
    bm25(songs_fts, 20.0, 10.0, 1.0)
    - CASE
        WHEN lower(s.title) = ?1 THEN 100000
        WHEN lower(s.title) LIKE ?2 THEN 60000
        WHEN s.title LIKE ?3 THEN 25000
        ELSE 0
      END
    - CASE
        WHEN lower(s.artist) = ?1 THEN 60000
        WHEN lower(s.artist) LIKE ?2 THEN 35000
        WHEN s.artist LIKE ?3 THEN 20000
        ELSE 0
      END
    - CASE WHEN lower(s.sections_json) LIKE ?3 THEN 10000 ELSE 0 END
    - MIN(COALESCE(u.use_count, 0), 50) * 30 AS score
  FROM songs_fts f
  JOIN songs s ON f.id = s.id
  LEFT JOIN song_usage u ON u.song_id = s.id
  WHERE songs_fts MATCH ?4
  ORDER BY score ASC
  LIMIT 250
''';

const kSqlRankedSql = '''
SELECT id, title, artist, key, ccli, category, sections_json, score FROM (
  SELECT s.id, s.title, s.artist, s.key, s.ccli, s.category, s.sections_json,
    bm25(songs_fts, 20.0, 10.0, 1.0)
    - CASE
        WHEN lower(s.title) = ?1 THEN 100000
        WHEN lower(s.title) LIKE ?2 THEN 60000
        WHEN s.title LIKE ?3 THEN 25000
        ELSE 0
      END
    - CASE
        WHEN lower(s.artist) = ?1 THEN 60000
        WHEN lower(s.artist) LIKE ?2 THEN 35000
        WHEN s.artist LIKE ?3 THEN 20000
        ELSE 0
      END
    - CASE WHEN lower(s.sections_json) LIKE ?3 THEN 10000 ELSE 0 END AS score
  FROM songs_fts f
  JOIN songs s ON f.id = s.id
  WHERE songs_fts MATCH ?4
  ORDER BY score ASC
  LIMIT 20
)
''';

SongItem parseRow(dynamic row) => SongItem(
      id: row['id'] as String,
      title: row['title'] as String,
      artist: row['artist'] as String,
      key: row['key'] as String? ?? 'C',
      ccli: row['ccli'] as String? ?? '',
      category: row['category'] as String? ?? 'Worship',
      sections: (json.decode(row['sections_json'] as String) as List<dynamic>)
          .map((e) => SongSection.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

List<String> topIds(List<SongItem> songs, int n) =>
    songs.take(n).map((s) => s.id).toList();

double median(List<double> xs) {
  final s = xs.toList()..sort();
  final n = s.length;
  return n.isOdd ? s[n ~/ 2] : (s[n ~/ 2 - 1] + s[n ~/ 2]) / 2;
}

double p90(List<double> xs) {
  final s = xs.toList()..sort();
  return s[(s.length * 0.9).floor().clamp(0, s.length - 1)];
}

void main(List<String> args) {
  final db = sqlite3.open('assets/data/worship_songs.db');
  db.execute('PRAGMA cache_size = -16000;');
  db.execute('''
    CREATE TABLE IF NOT EXISTS song_usage (
      song_id      TEXT PRIMARY KEY,
      use_count    INTEGER NOT NULL DEFAULT 0,
      last_used_at INTEGER NOT NULL DEFAULT 0
    );
  ''');

  final queries = [
    'i no dey',
    'you no dey use me play',
    'jesus',
    'love',
    'nothing on earth',
    'hallelujah we praise',
    'mma mma',
    'grace has brought me',
  ];

  const warmup = 3, iters = 25;

  // Full JSON-parse cost of the whole library, for context.
  final allRows = db.select(
    'SELECT id, title, artist, key, ccli, category, sections_json FROM songs',
  );
  final sw = Stopwatch()..start();
  for (final r in allRows) {
    parseRow(r);
  }
  sw.stop();
  print('Context: parsing ALL ${allRows.length} songs takes ${sw.elapsedMilliseconds}ms\n');

  final results = <String, List<List<String>>>{};

  for (final q in queries) {
    final p = SongSearchRanker.prepareQuery(q);

    // --- Pipeline A: current (SQL-ranked FTS -> parse top 50 -> Dart rerank) ---
    final timesA = <double>[];
    List<SongItem> outA = [];
    for (var i = 0; i < iters + warmup; i++) {
      final t = Stopwatch()..start();
      final ftsRows = db.select(kSongFtsSql, [
        p.queryLower,
        '${p.queryLower}%',
        '%${p.queryLower}%',
        p.ftsTokens,
      ]);
      final candidates =
          ftsRows.take(50).map(parseRow).toList();
      outA = SongSearchRanker.rankSongs(candidates, q);
      t.stop();
      if (i >= warmup) timesA.add(t.elapsedMicroseconds / 1000.0);
    }

    // Split A: FTS query vs parse vs rank
    final tQ = <double>[], tP = <double>[], tR = <double>[];
    for (var i = 0; i < iters; i++) {
      var t = Stopwatch()..start();
      final ftsRows = db.select(kSongFtsSql, [
        p.queryLower,
        '${p.queryLower}%',
        '%${p.queryLower}%',
        p.ftsTokens,
      ]);
      t.stop();
      tQ.add(t.elapsedMicroseconds / 1000.0);

      t = Stopwatch()..start();
      final candidates = ftsRows.take(50).map(parseRow).toList();
      t.stop();
      tP.add(t.elapsedMicroseconds / 1000.0);

      t = Stopwatch()..start();
      SongSearchRanker.rankSongs(candidates, q);
      t.stop();
      tR.add(t.elapsedMicroseconds / 1000.0);
    }

    // --- Pipeline B: SQL-ranked, parse top 20 only ---
    final timesB = <double>[];
    List<SongItem> outB = [];
    for (var i = 0; i < iters + warmup; i++) {
      final t = Stopwatch()..start();
      final rows = db.select(kSqlRankedSql, [
        p.queryLower,
        '${p.queryLower}%',
        '%${p.queryLower}%',
        p.ftsTokens,
      ]);
      outB = rows.map(parseRow).toList();
      t.stop();
      if (i >= warmup) timesB.add(t.elapsedMicroseconds / 1000.0);
    }

    final idsA = topIds(outA, 10);
    final idsB = topIds(outB, 10);
    final overlap = idsA.toSet().intersection(idsB.toSet()).length;

    results[q] = [idsA, idsB];

    print('Query: "$q"');
    print('  A (current):  median ${median(timesA).toStringAsFixed(2)}ms  '
        'p90 ${p90(timesA).toStringAsFixed(2)}ms'
        '   [fts ${median(tQ).toStringAsFixed(2)} | parse ${median(tP).toStringAsFixed(2)} | rank ${median(tR).toStringAsFixed(2)}]');
    print('  B (SQL):      median ${median(timesB).toStringAsFixed(2)}ms  '
        'p90 ${p90(timesB).toStringAsFixed(2)}ms');
    print('  speedup: ${(median(timesA) / median(timesB)).toStringAsFixed(1)}x   '
        'top10 overlap: $overlap/10   (A: ${outA.length} results, B: ${outB.length})');
    print('  A top3: ${idsA.take(3).join(", ")}');
    print('  B top3: ${idsB.take(3).join(", ")}');
    print('');
  }

  db.dispose();
}
