import 'dart:async';
import 'dart:isolate';
import 'package:sqlite3/sqlite3.dart';
import '../models/models.dart';
import 'artist_directory.dart';
import 'isolate_worker.dart';
import 'logger.dart';
import 'song_search_fuzzy.dart';
import 'song_search_ranker.dart';

/// Shared SQL-ranked song query (SSOT for the worker isolate fast path and
/// SongEngine's main-isolate fallback). Ranking happens fully in SQLite:
/// BM25 (negative, lower = better) minus title/artist/lyrics-phrase boosts,
/// so exact title matches always survive the candidate window. The window is
/// deliberately larger than what gets parsed (see kMaxParsedRows) so the
/// boosts can pull true matches in from a wide BM25 pool.
/// Popularity tuning for the usage boost in [kSongFtsSql]. The ceiling
/// (50 uses x 30 points = 1,500) stays well below the title/artist tiers
/// (25k+) so usage reorders lyric-level matches only, never manufactures
/// relevance.
const int kUsageBoostPerUse = 30;
const int kUsageBoostMaxUses = 50;
const int kMaxUsageBoost = kUsageBoostPerUse * kUsageBoostMaxUses;

const String kSongFtsSql =
    '''
  SELECT s.id, s.title, s.artist, s.key, s.ccli, s.category, s.sections_json,
    bm25(songs_fts, 2.0, 1.5, 1.0)
    - CASE
        WHEN s.title_lower = ?1 THEN 100000
        WHEN s.title_lower LIKE ?2 THEN 60000
        WHEN s.title_lower LIKE ?3 THEN 30000
        ELSE 0
      END
    - CASE
        WHEN s.artist_lower = ?1 THEN 60000
        WHEN s.artist_lower LIKE ?2 THEN 35000
        WHEN s.artist_lower LIKE ?3 THEN 20000
        ELSE 0
      END
    - CASE WHEN s.lyrics_text_lower LIKE ?3 THEN 50000 ELSE 0 END
    - MIN(COALESCE(u.use_count, 0), $kUsageBoostMaxUses) * $kUsageBoostPerUse AS score
  FROM songs_fts f
  JOIN songs s ON f.id = s.id
  LEFT JOIN song_usage u ON u.song_id = s.id
  WHERE songs_fts MATCH ?4
  ORDER BY score ASC
  LIMIT 250
''';

const String kEnsureSongUsageSql = '''
  CREATE TABLE IF NOT EXISTS song_usage (
    song_id      TEXT PRIMARY KEY,
    use_count    INTEGER NOT NULL DEFAULT 0,
    last_used_at INTEGER NOT NULL DEFAULT 0
  );
''';

/// Ensures precomputed normalized columns (`title_lower`, `artist_lower`,
/// `lyrics_text_lower`) exist on `songs` for instantaneous ASCII/diacritic SQL ranking.
void ensureSearchColumns(Database db) {
  final cols = db.select('PRAGMA table_info(songs);');
  final colNames = cols.map((r) => r['name'] as String).toSet();
  if (!colNames.contains('title_lower')) {
    db.execute('ALTER TABLE songs ADD COLUMN title_lower TEXT;');
  }
  if (!colNames.contains('artist_lower')) {
    db.execute('ALTER TABLE songs ADD COLUMN artist_lower TEXT;');
  }
  if (!colNames.contains('lyrics_text_lower')) {
    db.execute('ALTER TABLE songs ADD COLUMN lyrics_text_lower TEXT;');
  }

  final unpopulated = db.select(
    'SELECT 1 FROM songs WHERE title_lower IS NULL LIMIT 1;',
  );
  if (unpopulated.isNotEmpty) {
    final rows = db.select(
      'SELECT id, title, artist, sections_json FROM songs WHERE title_lower IS NULL;',
    );
    final stmt = db.prepare(
      'UPDATE songs SET title_lower = ?, artist_lower = ?, lyrics_text_lower = ? WHERE id = ?;',
    );
    try {
      db.execute('BEGIN TRANSACTION;');
      for (final r in rows) {
        final id = r['id'] as String;
        final title = r['title'] as String? ?? '';
        final artist = r['artist'] as String? ?? '';
        final secJson = r['sections_json'] as String? ?? '';
        stmt.execute([
          SongSearchRanker.normalizeForSearch(title),
          SongSearchRanker.normalizeForSearch(artist),
          SongSearchRanker.normalizeForSearch(secJson),
          id,
        ]);
      }
      db.execute('COMMIT;');
    } catch (e) {
      try {
        db.execute('ROLLBACK;');
      } catch (_) {}
      Logger.error('Song search column backfill failed: $e');
    } finally {
      stmt.close();
    }
  }
}

/// Exact-phrase pre-filter for the Dart re-rank window.
///
/// Runs ahead of [kSongFtsSql] so a song whose lyrics contain the query phrase
/// word-for-word always reaches the window that gets re-scored. The main query
/// only boosts a phrase hit through `lyrics_text_lower LIKE`, which fails when
/// punctuation sits inside the phrase ("Lord, come" against "lord come"), and
/// such rows otherwise ranked on BM25 alone and could fall past the window.
/// The FTS tokenizer matches across punctuation, so this query finds them.
/// Bounded by [kMaxReRankedRows] because its only job is to seed the window.
const String kSongFtsPhraseSql =
    '''
  SELECT s.id, s.title, s.artist, s.key, s.ccli, s.category, s.sections_json,
    bm25(songs_fts, 2.0, 1.5, 1.0) AS score
  FROM songs_fts f
  JOIN songs s ON f.id = s.id
  WHERE songs_fts MATCH ?1
  ORDER BY score ASC
  LIMIT $kMaxReRankedRows
''';

/// Trigram twin of [kSongFtsSql], used only when the primary query returns
/// nothing (typos, partial words). The trigram index must exist — see
/// [_ensureTrigramIndex].
const String kSongTrigramSql = '''
  SELECT s.id, s.title, s.artist, s.key, s.ccli, s.category, s.sections_json,
    bm25(songs_fts_tri) as score
  FROM songs_fts_tri f
  JOIN songs s ON f.id = s.id
  WHERE songs_fts_tri MATCH ?1
  ORDER BY score ASC
  LIMIT 100
''';

/// Rows fully parsed (sections_json decode) out of the SQL-ordered candidate
/// window. SQL has already applied the same title > artist > lyrics hierarchy
/// the Dart ranker uses, so the tail of the window adds little beyond scroll
/// depth while dominating parse cost.
const int kMaxParsedRows = 100;

/// Rows re-scored in Dart out of the SQL-ordered window. SQL has already
/// applied the relevance hierarchy, so only the head benefits from the
/// Dart ranker's finer scoring; the rest ships as-is.
const int kMaxReRankedRows = 30;

/// Builds the lazy trigram FTS twin used for fuzzy/typo fallback searches.
/// Runs once per database file inside the worker isolate so the UI never
/// blocks on it.
void _ensureTrigramIndex(Database db) {
  final exists = db.select(
    "SELECT 1 FROM sqlite_master WHERE type='table' AND name='songs_fts_tri' LIMIT 1;",
  );
  if (exists.isNotEmpty) return;
  db.execute(
    "CREATE VIRTUAL TABLE songs_fts_tri USING fts5("
    "id UNINDEXED, title, artist, lyrics_text, tokenize='trigram');",
  );
  db.execute(
    'INSERT INTO songs_fts_tri(id, title, artist, lyrics_text) '
    'SELECT id, title, artist, lyrics_text FROM songs_fts;',
  );
}

/// FTS5 MATCH string for the trigram fallback: trigram substring matching
/// needs tokens of at least 3 characters.
String? trigramMatchFor(List<String> rawTokens) {
  final tokens = rawTokens.where((t) => t.length >= 3).toList();
  if (tokens.isEmpty) return null;
  return tokens.map((t) => '"$t"').join(' ');
}

/// Wire format for search results crossing back to the main isolate: the raw
/// sections JSON string travels instead of parsed section lists, roughly
/// halving the per-keystroke copy volume through the SendPort.
Map<String, dynamic> songToWire(SongItem s) => {
  'id': s.id,
  'title': s.title,
  'artist': s.artist,
  'key': s.key,
  'ccli': s.ccli,
  'category': s.category,
  'sections_json': s.sectionsJson,
};

Map<String, dynamic> _dbRowToWire(Map<dynamic, dynamic> row) => {
  'id': row['id'] as String,
  'title': row['title'] as String,
  'artist': row['artist'] as String? ?? '',
  'key': row['key'] as String? ?? 'C',
  'ccli': row['ccli'] as String? ?? '',
  'category': row['category'] as String? ?? 'Worship',
  'sections_json': row['sections_json'] as String,
};

/// Reuses decoded [SongItem]s across searches so the lyric-normalization cache
/// in [SongSearchRanker] can hit.
///
/// The ranker normalizes each song's lyrics once per `sections` list identity
/// and stores the result in an `Expando`. A search decodes its candidate rows
/// fresh on every keystroke, so that cache missed every time and the re-rank
/// head re-normalized its lyrics from scratch on each keystroke. Measured over
/// the bundled library, a fresh decode cost 831 microseconds per song against
/// 87 microseconds with a stable identity, so the head was paying about 25
/// milliseconds per keystroke for normalization it had already done.
///
/// Entries are keyed by song id and revalidated on every hit against every
/// column the decoders read, compared raw — so editing *any* of them (a
/// rewritten lyric set, a corrected title, a changed key or category) always
/// produces a fresh decode. The comparisons are string identity checks against
/// the already-materialized row values, which is far cheaper than parsing the
/// sections JSON. Call [clear] whenever the underlying rows are replaced
/// wholesale (a database rebuild).
class SongDecodeCache {
  final Map<String, _DecodedSong> _entries = {};

  /// Number of songs currently held. Bounded by the number of distinct songs
  /// a search has returned, so it never exceeds the library size.
  int get length => _entries.length;

  void clear() => _entries.clear();

  /// Decodes a `songs` / `custom_songs` row, reusing the previous instance
  /// when the row is unchanged.
  SongItem fromRow(Map<dynamic, dynamic> row) {
    final sections = row['sections_json'] as String;
    return _reuse(
      id: row['id'] as String,
      source: _Source(row, sections),
      decode: () => SongItem.fromDbRow(row),
    );
  }

  /// Decodes a worker wire payload. Mirrors [fromRow] so both ends of the
  /// worker benefit; the worker decodes once to rank, and the main isolate
  /// decodes the reply once to display.
  SongItem fromWire(Map<String, dynamic> wire) {
    final id = wire['id'];
    final sections = wire['sections_json'];
    if (id is! String || sections is! String) {
      // Custom-song payloads carry a decoded `sections` list instead of the
      // raw JSON. They arrive through their own messages and are not part of
      // the per-keystroke search path, so decode them without caching.
      return SongItem.fromSearchWire(wire);
    }
    return _reuse(
      id: id,
      source: _Source(wire, sections),
      decode: () => SongItem.fromSearchWire(wire),
    );
  }

  SongItem _reuse({
    required String id,
    required _Source source,
    required SongItem Function() decode,
  }) {
    final hit = _entries[id];
    if (hit != null && hit.source.matches(source)) return hit.item;
    final item = decode();
    _entries[id] = _DecodedSong(source, item);
    return item;
  }
}

/// The columns [SongItem.fromDbRow] / [SongItem.fromSearchWire] read, held raw.
///
/// Raw on purpose: the `?? 'C'` / `?? 'Worship'` defaults belong to the
/// decoders, and duplicating them here to compare decoded values would be a
/// second source of truth for the same mapping. Two sources *match* when the
/// fields that decide the decode are equal; a raw value is compared as-is, so
/// a null column and an empty one are correctly treated as different rows.
class _Source {
  final Object? title;
  final Object? artist;
  final Object? key;
  final Object? ccli;
  final Object? category;
  final String sections;

  _Source(Map<dynamic, dynamic> row, this.sections)
    : title = row['title'],
      artist = row['artist'],
      key = row['key'],
      ccli = row['ccli'],
      category = row['category'];

  bool matches(_Source other) =>
      title == other.title &&
      artist == other.artist &&
      key == other.key &&
      ccli == other.ccli &&
      category == other.category &&
      sections == other.sections;
}

class _DecodedSong {
  final _Source source;
  final SongItem item;

  const _DecodedSong(this.source, this.item);
}

/// Persistent background worker isolate for SQLite FTS5 and custom song searches.
///
/// Spun up once when [SongEngine] initializes.
/// Keeps the SQLite connection open in the background isolate, providing sub-millisecond
/// searches without isolate startup overhead or UI thread blocking.
class SongSearchWorker {
  /// Main-isolate decode cache for worker replies. The worker already ranked
  /// with its own decode; this keeps the receiving end from re-decoding the
  /// same lyrics on every keystroke. See [SongDecodeCache].
  static final SongDecodeCache _replyCache = SongDecodeCache();

  static final _worker = IsolateWorker<SongItem>(
    name: 'SongSearchWorker',
    workerEntry: _workerEntry,
    parseResults: (rawList) => rawList
        .map((e) => _replyCache.fromWire(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );

  /// Drops the reply-side decode cache. Called when the underlying rows are
  /// replaced (database rebuild).
  static void clearDecodeCache() => _replyCache.clear();

  static bool get isReady => _worker.isReady;

  /// Completes once the worker's init attempt has finished (ready or failed).
  static Future<void> get ready => _worker.readiness;

  /// Spawns the persistent background isolate.
  static Future<void> init(String dbPath, List<SongItem> customSongs) async {
    await _worker.init({
      'dbPath': dbPath,
      'customSongs': customSongs.map((s) => s.toJson()).toList(),
    });
  }

  /// Synchronizes custom songs to the worker isolate (full library; only used
  /// at init — per-mutation updates should use [upsertCustomSong] /
  /// [deleteCustomSong] deltas).
  static void syncCustomSongs(List<SongItem> customSongs) {
    _worker.sendMessage({
      'type': 'sync_custom_songs',
      'customSongs': customSongs.map((s) => s.toJson()).toList(),
    });
  }

  /// Applies a single-song delta to the worker isolate's custom library
  /// instead of reserializing the whole library per mutation.
  static void upsertCustomSong(SongItem song) {
    _worker.sendMessage({'type': 'upsert_custom_song', 'song': song.toJson()});
  }

  /// Removes a single song from the worker isolate's custom library.
  static void deleteCustomSongById(String songId) {
    _worker.sendMessage({'type': 'delete_custom_song', 'songId': songId});
  }

  /// Records one live usage of [songId] in the worker isolate (persisted to
  /// the song_usage table and applied to future search rankings).
  static void recordUsage(String songId) {
    _worker.sendMessage({'type': 'record_usage', 'songId': songId});
  }

  /// Moves the firing history of merged-away duplicates onto the surviving
  /// song: totals are summed, the newest firing time wins, and the dropped
  /// rows are deleted so `song_usage` does not accumulate orphans for songs
  /// that no longer exist.
  static void mergeUsage({
    required String keepId,
    required List<String> dropIds,
  }) {
    if (keepId.isEmpty || dropIds.isEmpty) return;
    _worker.sendMessage({
      'type': 'merge_usage',
      'keepId': keepId,
      'dropIds': dropIds,
    });
  }

  /// Kills the worker isolate (see [IsolateWorker.shutdown]). Called on
  /// window close so the process actually exits instead of lingering on
  /// the DB file.
  static void shutdown() {
    _worker.shutdown();
  }

  /// Tells the worker to close its SQLite connection immediately.
  ///
  /// Called BEFORE the main isolate deletes/replaces a corrupt DB file:
  /// Windows refuses file deletion while any handle is open, so the worker
  /// must release its handle first or the heal silently fails.
  static void closeDatabase() {
    _worker.sendMessage({'type': 'close_db'});
  }

  /// Tells the worker to reopen its SQLite connection after the main
  /// isolate has rebuilt the database file from the bundled asset.
  static void reopenDatabase(String dbPath) {
    _worker.sendMessage({'type': 'reopen_db', 'dbPath': dbPath});
  }

  /// Performs async song search in background isolate. [artistKeys] /
  /// [languageKeys] are folded match keys (see [ArtistDirectory]); empty
  /// sets = no filter.
  static Future<({List<SongItem>? songs, bool fuzzy})> searchSongs({
    required String query,
    required String filter,
    Set<String> artistKeys = const {},
    Set<String> languageKeys = const {},
  }) async {
    final reply = await _worker.sendRequestEnvelope(
      message: {
        'type': 'search_songs',
        'query': query,
        'filter': filter,
        'artistKeys': artistKeys.toList(),
        'languageKeys': languageKeys.toList(),
      },
    );
    if (reply == null) return (songs: null, fuzzy: false);
    final rawList = reply['results'] as List<dynamic>?;
    if (rawList == null) return (songs: null, fuzzy: false);
    return (
      songs: rawList
          .map((e) => _replyCache.fromWire(Map<String, dynamic>.from(e as Map)))
          .toList(),
      fuzzy: reply['fuzzy'] == true,
    );
  }

  /// Worker isolate entry point.
  static void _workerEntry(SendPort mainSendPort) {
    final commandPort = ReceivePort();
    mainSendPort.send(commandPort.sendPort);

    Database? db;
    String? dbPath;
    SendPort? replyPort;
    List<SongItem> customSongs = [];
    // Worker-side decode cache; see [SongDecodeCache].
    final decodeCache = SongDecodeCache();
    final Map<String, ({int count, int lastUsed})> usageCounts = {};

    commandPort.listen((dynamic message) {
      if (message is! Map) return;
      final type = message['type'] as String?;

      if (type == 'init') {
        decodeCache.clear();
        final msgPath = message['dbPath'] as String;
        final rawCustom = message['customSongs'] as List<dynamic>? ?? [];
        customSongs = rawCustom
            .map((e) => SongItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        replyPort = message['replyPort'] as SendPort?;
        final readyPort = message['readyPort'] as SendPort?;

        try {
          db = sqlite3.open(msgPath);
          dbPath = msgPath;
          db!.execute('PRAGMA busy_timeout = 5000;');
          db!.execute('PRAGMA journal_mode = WAL;');
          db!.execute('PRAGMA synchronous = NORMAL;');
          db!.execute(
            'PRAGMA mmap_size = 268435456;',
          ); // 256MB memory-mapped I/O for zero-copy page cache
          db!.execute(
            'PRAGMA cache_size = -16384;',
          ); // 16MB SQLite page cache in RAM
          db!.execute('PRAGMA temp_store = MEMORY;');
          db!.execute(kEnsureSongUsageSql);
          ensureSearchColumns(db!);
          for (final r in db!.select(
            'SELECT song_id, use_count, last_used_at FROM song_usage;',
          )) {
            usageCounts[r['song_id'] as String] = (
              count: r['use_count'] as int,
              lastUsed: r['last_used_at'] as int,
            );
          }
          // If customSongs was not supplied or was empty at init, self-heal from SQLite
          if (customSongs.isEmpty) {
            try {
              final customRows = db!.select(
                'SELECT id, title, artist, musical_key AS key, ccli, category, sections_json FROM custom_songs;',
              );
              customSongs = customRows
                  .map((r) => SongItem.fromDbRow(r, keyColumn: 'key'))
                  .toList();
            } catch (_) {}
          }
          db!.select('SELECT rowid FROM songs_fts LIMIT 1;');
          db!.select('SELECT id FROM custom_songs LIMIT 1;');
          readyPort?.send('ready');
          // Built after 'ready' so the UI starts searching immediately; the
          // one-off index build only delays the worker's first few requests.
          _ensureTrigramIndex(db!);
        } catch (e) {
          readyPort?.send('error: $e');
        }
      } else if (type == 'close_db') {
        // Release the file handle so the main isolate can delete/replace
        // the corrupt database file (mandatory on Windows).
        try {
          db?.close();
        } catch (_) {}
        db = null;
      } else if (type == 'reopen_db') {
        // The main isolate rebuilt the DB from the bundled asset; reconnect
        // with the same pragma setup as init and rebuild the lazy trigram
        // twin (the fresh copy doesn't have it).
        decodeCache.clear();
        try {
          db?.close();
        } catch (_) {}
        db = null;
        final newPath = (message['dbPath'] as String?) ?? dbPath;
        if (newPath != null) {
          try {
            db = sqlite3.open(newPath);
            dbPath = newPath;
            db!.execute('PRAGMA busy_timeout = 5000;');
            db!.execute('PRAGMA journal_mode = WAL;');
            db!.execute('PRAGMA synchronous = NORMAL;');
            db!.execute('PRAGMA mmap_size = 268435456;');
            db!.execute('PRAGMA cache_size = -16384;');
            db!.execute('PRAGMA temp_store = MEMORY;');
            db!.execute(kEnsureSongUsageSql);
            ensureSearchColumns(db!);
            db!.select('SELECT rowid FROM songs_fts LIMIT 1;');
            _ensureTrigramIndex(db!);
          } catch (e) {
            Logger.warning('Worker reopen_db failed: $e');
            try {
              db?.close();
            } catch (_) {}
            db = null;
          }
        }
      } else if (type == 'record_usage') {
        final songId = message['songId'] as String? ?? '';
        if (songId.isNotEmpty && db != null) {
          try {
            final now = DateTime.now().millisecondsSinceEpoch;
            db!.execute(
              "INSERT INTO song_usage (song_id, use_count, last_used_at) "
              "VALUES (?, 1, ?) "
              "ON CONFLICT(song_id) DO UPDATE SET "
              "use_count = use_count + 1, last_used_at = excluded.last_used_at;",
              [songId, now],
            );
            usageCounts[songId] = (
              count: (usageCounts[songId]?.count ?? 0) + 1,
              lastUsed: now,
            );
          } catch (e) {
            Logger.error('Could not record song usage for $songId: $e');
          }
        }
      } else if (type == 'merge_usage') {
        final keepId = message['keepId'] as String? ?? '';
        final dropIds = (message['dropIds'] as List<dynamic>? ?? const [])
            .map((e) => e as String)
            .toList();
        if (keepId.isNotEmpty && dropIds.isNotEmpty && db != null) {
          try {
            var added = 0;
            var lastUsed = usageCounts[keepId]?.lastUsed ?? 0;
            for (final dropId in dropIds) {
              final row = db!.select(
                'SELECT use_count, last_used_at FROM song_usage '
                'WHERE song_id = ?;',
                [dropId],
              );
              if (row.isNotEmpty) {
                added += (row.first['use_count'] as int?) ?? 0;
                final dropLast = (row.first['last_used_at'] as int?) ?? 0;
                if (dropLast > lastUsed) lastUsed = dropLast;
              }
              db!.execute('DELETE FROM song_usage WHERE song_id = ?;', [
                dropId,
              ]);
              usageCounts.remove(dropId);
            }
            if (added > 0) {
              db!.execute(
                "INSERT INTO song_usage (song_id, use_count, last_used_at) "
                "VALUES (?, ?, ?) "
                "ON CONFLICT(song_id) DO UPDATE SET "
                "use_count = use_count + excluded.use_count, "
                "last_used_at = MAX(last_used_at, excluded.last_used_at);",
                [keepId, added, lastUsed],
              );
              final current = usageCounts[keepId];
              usageCounts[keepId] = (
                count: (current?.count ?? 0) + added,
                lastUsed: lastUsed > (current?.lastUsed ?? 0)
                    ? lastUsed
                    : current!.lastUsed,
              );
            }
          } catch (e) {
            Logger.warning('Worker merge_usage failed: $e');
          }
        }
      } else if (type == 'sync_custom_songs') {
        final rawCustom = message['customSongs'] as List<dynamic>? ?? [];
        customSongs = rawCustom
            .map((e) => SongItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } else if (type == 'upsert_custom_song') {
        final raw = message['song'] as Map<dynamic, dynamic>?;
        if (raw != null) {
          final song = SongItem.fromJson(Map<String, dynamic>.from(raw));
          final idx = customSongs.indexWhere((s) => s.id == song.id);
          if (idx != -1) {
            customSongs[idx] = song;
          } else {
            customSongs.insert(0, song);
          }
        }
      } else if (type == 'delete_custom_song') {
        final songId = message['songId'] as String? ?? '';
        if (songId.isNotEmpty) {
          customSongs.removeWhere((s) => s.id == songId);
        }
      } else if (type == 'search_songs') {
        final id = message['id'] as int;
        final query = (message['query'] as String? ?? '').trim();
        final filter = message['filter'] as String? ?? 'all';
        final rawKeys = message['artistKeys'] as List<dynamic>? ?? const [];
        final artistKeys = {for (final k in rawKeys) k as String};
        final rawLangKeys =
            message['languageKeys'] as List<dynamic>? ?? const [];
        final languageKeys = {for (final k in rawLangKeys) k as String};

        try {
          bool passes(SongItem s) =>
              ArtistDirectory.songMatchesArtists(s, artistKeys) &&
              ArtistDirectory.songMatchesLanguages(s, languageKeys);

          if (filter == 'custom') {
            if (query.isEmpty) {
              replyPort?.send({
                'id': id,
                'results': customSongs.where(passes).map(songToWire).toList(),
              });
            } else {
              final filtered = customSongs.where(passes).toList();
              final ranked = SongSearchRanker.rankSongs(
                filtered,
                query,
                usage: usageCounts,
              );
              if (ranked.isEmpty) {
                final ids = SongSearchFuzzy.rankIds(
                  [
                    for (final s in filtered)
                      (id: s.id, title: s.title, artist: s.artist),
                  ],
                  query,
                  limit: kMaxReRankedRows,
                  usage: {
                    for (final entry in usageCounts.entries)
                      entry.key: entry.value.count,
                  },
                );
                if (ids.isNotEmpty) {
                  final byId = {for (final s in filtered) s.id: s};
                  replyPort?.send({
                    'id': id,
                    'fuzzy': true,
                    'results': [
                      for (final songId in ids)
                        if (byId[songId] != null) songToWire(byId[songId]!),
                    ],
                  });
                  return;
                }
              }
              replyPort?.send({
                'id': id,
                'results': ranked.map(songToWire).toList(),
              });
            }
            return;
          }

          if (query.isEmpty) {
            replyPort?.send({'id': id, 'results': <Map<String, dynamic>>[]});
            return;
          }

          final qPrep = SongSearchRanker.prepareQuery(query);
          // Candidate window: SQL-ordered FTS rows first, then custom songs.
          // Custom entries are pre-scored in Dart so the best ones (not just
          // every weak token hit) join the head of the re-rank window — the
          // window must admit strong custom matches even when FTS already
          // filled it with bundled rows, and vice versa (#custom-lockout).
          final headItems = <SongItem>[];
          final matchedIds = <String>{};
          final tailWire = <Map<String, dynamic>>[];

          if (db != null && qPrep.ftsTokens.isNotEmpty) {
            // Seed the re-rank window with exact phrase hits. These rows are
            // guaranteed word-for-word matches, and the tokenizer sees across
            // punctuation the SQL LIKE boost cannot.
            if (qPrep.phraseFts.isNotEmpty) {
              try {
                for (final row in db!.select(kSongFtsPhraseSql, [
                  qPrep.phraseFts,
                ])) {
                  final songId = row['id'] as String;
                  if (matchedIds.contains(songId)) continue;
                  matchedIds.add(songId);
                  if (headItems.length < kMaxReRankedRows) {
                    headItems.add(decodeCache.fromRow(row));
                  }
                }
              } catch (e) {
                Logger.warning('Song phrase pre-filter failed: $e');
              }
            }

            ResultSet? ftsRows;
            try {
              ftsRows = db!.select(kSongFtsSql, [
                qPrep.queryLower,
                '${qPrep.queryLower}%',
                '%${qPrep.queryLower}%',
                qPrep.ftsTokens,
              ]);

              // Fuzzy fallback: typos / partial words miss the token index;
              // trigram substring matching gives them a second chance.
              if (ftsRows.isEmpty) {
                final triMatch = trigramMatchFor(qPrep.rawTokens);
                if (triMatch != null) {
                  ftsRows = db!.select(kSongTrigramSql, [triMatch]);
                }
              }
            } catch (e) {
              final m = e.toString().toLowerCase();
              if (m.contains('malformed') ||
                  m.contains('not a database') ||
                  m.contains('unsupported file format')) {
                // Propagate corruption so the main isolate can heal the DB
                // and the user gets a retry instead of silently empty search.
                replyPort?.send({'id': id, 'error': 'db-corrupt'});
                return;
              }
              Logger.warning('Song FTS search failed: $e');
            }

            for (final row in (ftsRows ?? const [])) {
              final songId = row['id'] as String;
              if (matchedIds.contains(songId)) continue;
              matchedIds.add(songId);
              if (headItems.length < kMaxReRankedRows) {
                headItems.add(decodeCache.fromRow(row));
              } else {
                tailWire.add(_dbRowToWire(row));
              }
            }
          }

          // Merge top custom songs into any head slack left by FTS; overflow
          // to the tail instead of vanishing.
          final customHead = SongSearchRanker.pickTopCustomMatches(
            customSongs,
            query,
            qPrep: qPrep,
          );
          for (final s in customHead) {
            if (matchedIds.contains(s.id)) continue;
            matchedIds.add(s.id);
            if (headItems.length < kMaxReRankedRows) {
              headItems.add(s);
            } else {
              tailWire.add(songToWire(s));
            }
          }

          final ranked = SongSearchRanker.rankSongs(
            headItems,
            query,
            usage: usageCounts,
            qPrep: qPrep,
            cap: kMaxReRankedRows,
          );

          // Last resort for mistyped titles/artists. A typo can still find
          // lyric rows ("waymaker" appears in other songs' lyrics), so the
          // trigger is not "zero results": it is "the ranked head does not
          // already carry the query as a title/artist phrase". That keeps
          // exact title and artist searches untouched while rescuing the
          // query the operator meant.
          if (db != null &&
              qPrep.rawTokens.isNotEmpty &&
              qPrep.rawTokens.length <= 8 &&
              !_headHasMetadataTokens(ranked, qPrep.rawTokens)) {
            final metas = <SongSearchMeta>[
              for (final row in db!.select(
                'SELECT id, title, artist FROM songs;',
              ))
                (
                  id: row['id'] as String,
                  title: row['title'] as String? ?? '',
                  artist: row['artist'] as String? ?? '',
                ),
              for (final s in customSongs)
                (id: s.id, title: s.title, artist: s.artist),
            ];
            final ids = SongSearchFuzzy.rankIds(
              metas,
              query,
              limit: kMaxReRankedRows,
              usage: {
                for (final entry in usageCounts.entries)
                  entry.key: entry.value.count,
              },
            );
            if (ids.isNotEmpty) {
              final customById = {for (final s in customSongs) s.id: s};
              final bundledIds = [
                for (final songId in ids)
                  if (!customById.containsKey(songId)) songId,
              ];
              final rowsById = <String, Map<String, dynamic>>{};
              if (bundledIds.isNotEmpty) {
                final placeholders = List.filled(
                  bundledIds.length,
                  '?',
                ).join(',');
                for (final row in db!.select(
                  'SELECT id, title, artist, key, ccli, category, '
                  'sections_json FROM songs WHERE id IN ($placeholders);',
                  bundledIds,
                )) {
                  rowsById[row['id'] as String] = row;
                }
              }
              final fuzzy = <SongItem>[];
              for (final songId in ids) {
                final custom = customById[songId];
                if (custom != null) {
                  if (passes(custom)) fuzzy.add(custom);
                  continue;
                }
                final row = rowsById[songId];
                if (row == null) continue;
                final song = decodeCache.fromRow(row);
                if (passes(song)) fuzzy.add(song);
              }
              if (fuzzy.isNotEmpty) {
                // The close matches replace the stray lyric hits: the
                // operator mistyped a title, and a list of songs that merely
                // contain the typo in their lyrics is noise.
                replyPort?.send({
                  'id': id,
                  'fuzzy': true,
                  'results': fuzzy.map(songToWire).toList(),
                });
                return;
              }
            }
          }

          // Artist filter applies to both the ranked head and the raw FTS
          // tail (the tail skipped re-ranking, so filter it by the same
          // predicate before it reaches the UI).
          final headFiltered = (artistKeys.isEmpty && languageKeys.isEmpty)
              ? ranked
              : ranked.where(passes).toList();
          final tailFiltered = (artistKeys.isEmpty && languageKeys.isEmpty)
              ? tailWire
              : tailWire.where((w) => passes(SongItem.fromDbRow(w))).toList();
          replyPort?.send({
            'id': id,
            'results': [...headFiltered.map(songToWire), ...tailFiltered],
          });
        } catch (e) {
          replyPort?.send({'id': id, 'error': '$e'});
        }
      }
    });
  }
}

/// True when one of [songs] already carries every query token as a word
/// prefix in its title or artist. That is the signal an exact (or partial)
/// title/artist search already worked. Keeps the typo rescue from overriding
/// it: "way maker" and "worsh" match, while "waymaker" and "kign of kings"
/// do not.
bool _headHasMetadataTokens(Iterable<SongItem> songs, List<String> tokens) {
  if (tokens.isEmpty) return false;
  for (final song in songs) {
    final words = [
      ...SongSearchRanker.phraseText(song.title).split(' '),
      ...SongSearchRanker.phraseText(song.artist).split(' '),
    ].where((word) => word.isNotEmpty).toList();
    if (words.isEmpty) continue;
    var all = true;
    for (final token in tokens) {
      if (!words.any((word) => word.startsWith(token))) {
        all = false;
        break;
      }
    }
    if (all) return true;
  }
  return false;
}
