import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'package:sqlite3/sqlite3.dart';
import '../models/models.dart';
import 'logger.dart';
import 'song_search_ranker.dart';

/// Persistent background worker isolate for SQLite FTS5 and custom song searches.
///
/// Spun up once when [SongEngine] initializes.
/// Keeps the SQLite connection open in the background isolate, providing sub-millisecond
/// searches without isolate startup overhead or UI thread blocking.
class SongSearchWorker {
  static SendPort? _workerPort;
  static ReceivePort? _responsePort;
  static bool _isReady = false;
  static bool _isSpawning = false;
  static int _seq = 0;
  static final Map<int, Completer<List<SongItem>?>> _pending = {};

  static bool get isReady => _isReady;

  /// Spawns the persistent background isolate.
  static Future<void> init(String dbPath, List<SongItem> customSongs) async {
    if (_isReady || _isSpawning) return;
    _isSpawning = true;

    try {
      final initPort = ReceivePort();
      await Isolate.spawn(_workerEntry, initPort.sendPort);

      final workerPort = await initPort.first.timeout(
        const Duration(seconds: 10),
      );
      initPort.close();

      if (workerPort is! SendPort) {
        _isSpawning = false;
        return;
      }
      _workerPort = workerPort;

      _responsePort?.close();
      _responsePort = ReceivePort();
      _responsePort!.listen(_handleResponse);

      final readyPort = ReceivePort();
      workerPort.send({
        'type': 'init',
        'dbPath': dbPath,
        'customSongs': customSongs.map((s) => s.toJson()).toList(),
        'replyPort': _responsePort!.sendPort,
        'readyPort': readyPort.sendPort,
      });

      final readyMsg = await readyPort.first.timeout(
        const Duration(seconds: 10),
      );
      readyPort.close();

      if (readyMsg == 'ready') {
        _isReady = true;
      }
    } catch (e) {
      Logger.warning('SongSearchWorker init error: $e');
    } finally {
      _isSpawning = false;
    }
  }

  /// Synchronizes custom songs to the worker isolate.
  static void syncCustomSongs(List<SongItem> customSongs) {
    if (!_isReady || _workerPort == null) return;
    _workerPort!.send({
      'type': 'sync_custom_songs',
      'customSongs': customSongs.map((s) => s.toJson()).toList(),
    });
  }

  static void _handleResponse(dynamic message) {
    if (message is! Map) return;
    final id = message['id'] as int?;
    if (id == null) return;

    final completer = _pending.remove(id);
    if (completer != null && !completer.isCompleted) {
      final error = message['error'];
      if (error != null) {
        completer.complete(null);
      } else {
        final rawList = message['results'] as List<dynamic>?;
        if (rawList != null) {
          final songs = rawList
              .map((e) => SongItem.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList();
          completer.complete(songs);
        } else {
          completer.complete(null);
        }
      }
    }
  }

  /// Performs async song search in background isolate.
  static Future<List<SongItem>?> searchSongs({
    required String query,
    required String filter,
  }) async {
    if (!_isReady || _workerPort == null) {
      return null;
    }

    final id = ++_seq;
    final completer = Completer<List<SongItem>?>();
    _pending[id] = completer;

    _workerPort!.send({
      'type': 'search_songs',
      'id': id,
      'query': query,
      'filter': filter,
    });

    try {
      return await completer.future.timeout(const Duration(seconds: 3));
    } catch (e) {
      _pending.remove(id);
      return null;
    }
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
