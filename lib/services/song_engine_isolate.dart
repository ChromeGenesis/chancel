import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'package:sqlite3/sqlite3.dart';
import '../models/models.dart';
import 'isolate_worker.dart';
import 'song_search_ranker.dart';

/// Persistent background worker isolate for SQLite FTS5 and custom song searches.
///
/// Spun up once when [SongEngine] initializes.
/// Keeps the SQLite connection open in the background isolate, providing sub-millisecond
/// searches without isolate startup overhead or UI thread blocking.
class SongSearchWorker {
  static final _worker = IsolateWorker<SongItem>(
    name: 'SongSearchWorker',
    workerEntry: _workerEntry,
    parseResults: (rawList) => rawList
        .map((e) => SongItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );

  static bool get isReady => _worker.isReady;

  /// Spawns the persistent background isolate.
  static Future<void> init(String dbPath, List<SongItem> customSongs) async {
    await _worker.init({
      'dbPath': dbPath,
      'customSongs': customSongs.map((s) => s.toJson()).toList(),
    });
  }

  /// Synchronizes custom songs to the worker isolate.
  static void syncCustomSongs(List<SongItem> customSongs) {
    _worker.sendMessage({
      'type': 'sync_custom_songs',
      'customSongs': customSongs.map((s) => s.toJson()).toList(),
    });
  }

  /// Performs async song search in background isolate.
  static Future<List<SongItem>?> searchSongs({
    required String query,
    required String filter,
  }) async {
    return _worker.sendRequest(message: {
      'type': 'search_songs',
      'query': query,
      'filter': filter,
    });
  }

  /// Worker isolate entry point.
  static void _workerEntry(SendPort mainSendPort) {
    final commandPort = ReceivePort();
    mainSendPort.send(commandPort.sendPort);

    Database? db;
    SendPort? replyPort;
    List<SongItem> customSongs = [];

    commandPort.listen((dynamic message) {
      if (message is! Map) return;
      final type = message['type'] as String?;

      if (type == 'init') {
        final dbPath = message['dbPath'] as String;
        final rawCustom = message['customSongs'] as List<dynamic>? ?? [];
        customSongs = rawCustom
            .map((e) => SongItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        replyPort = message['replyPort'] as SendPort?;
        final readyPort = message['readyPort'] as SendPort?;

        try {
          db = sqlite3.open(dbPath);
          db!.execute('PRAGMA journal_mode = WAL;');
          db!.execute('PRAGMA synchronous = NORMAL;');
          db!.select('SELECT rowid FROM songs_fts LIMIT 1;');
          readyPort?.send('ready');
        } catch (e) {
          readyPort?.send('error: $e');
        }
      } else if (type == 'sync_custom_songs') {
        final rawCustom = message['customSongs'] as List<dynamic>? ?? [];
        customSongs = rawCustom
            .map((e) => SongItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } else if (type == 'search_songs') {
        final id = message['id'] as int;
        final query = (message['query'] as String? ?? '').trim();
        final filter = message['filter'] as String? ?? 'all';

        try {
          if (filter == 'custom') {
            if (query.isEmpty) {
              replyPort?.send({
                'id': id,
                'results': customSongs.map((s) => s.toJson()).toList(),
              });
            } else {
              final ranked = SongSearchRanker.rankSongs(customSongs, query);
              replyPort?.send({
                'id': id,
                'results': ranked.map((s) => s.toJson()).toList(),
              });
            }
            return;
          }

          if (query.isEmpty) {
            replyPort?.send({'id': id, 'results': <Map<String, dynamic>>[]});
            return;
          }

          final qPrep = SongSearchRanker.prepareQuery(query);
          final candidates = <SongItem>[];
          final matchedIds = <String>{};

          // 1. Gather custom songs matching query
          for (final s in customSongs) {
            final score = SongSearchRanker.scoreSong(
              title: s.title,
              artist: s.artist,
              sections: s.sections,
              queryLower: qPrep.queryLower,
              evalTokens: qPrep.evalTokens,
            );
            if (score > 0) {
              candidates.add(s);
              matchedIds.add(s.id);
            }
          }

          // 2. Query SQLite FTS5 with BM25 ranking
          if (db != null && qPrep.ftsTokens.isNotEmpty) {
            final ResultSet ftsRows = db!.select('''
              SELECT s.id, s.title, s.artist, s.key, s.ccli, s.category, s.sections_json,
                     bm25(songs_fts, 20.0, 10.0, 1.0) as bm25_rank
              FROM songs_fts f
              JOIN songs s ON f.id = s.id
              WHERE songs_fts MATCH ?
              ORDER BY bm25_rank ASC
              LIMIT 100
            ''', [qPrep.ftsTokens]);

            for (final row in ftsRows) {
              final songId = row['id'] as String;
              if (matchedIds.contains(songId)) continue;
              matchedIds.add(songId);

              final sectionsRaw = json.decode(row['sections_json'] as String) as List<dynamic>;
              final sections = sectionsRaw
                  .map((e) => SongSection.fromJson(e as Map<String, dynamic>))
                  .toList();

              candidates.add(SongItem(
                id: songId,
                title: row['title'] as String,
                artist: row['artist'] as String,
                key: (row['key'] as String?) ?? 'C',
                ccli: (row['ccli'] as String?) ?? '',
                category: (row['category'] as String?) ?? 'Worship',
                sections: sections,
              ));
            }
          }

          final ranked = SongSearchRanker.rankSongs(candidates, query);
          replyPort?.send({
            'id': id,
            'results': ranked.map((s) => s.toJson()).toList(),
          });
        } catch (e) {
          replyPort?.send({'id': id, 'error': '$e'});
        }
      }
    });
  }
}
