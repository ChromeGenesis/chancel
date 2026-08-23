part of 'bible_engine.dart';

/// Persistent background worker isolate for SQLite FTS5 Bible searches.
///
/// Spun up once at app pre-warm ([BibleEngine.preWarmTranslations]).
/// Keeps the SQLite database connection open and ready in the worker isolate,
/// ensuring all subsequent user queries execute with 0ms isolate startup overhead
/// and zero blocking on the Flutter UI thread.
class _BibleSearchWorker {
  static SendPort? _workerPort;
  static ReceivePort? _responsePort;
  static bool _isReady = false;
  static bool _isSpawning = false;
  static int _seq = 0;
  static final Map<int, Completer<List<VerseItem>?>> _pending = {};

  /// Spawns the persistent background isolate if not already active.
  static Future<void> init(String dbPath) async {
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
      Logger.warning('BibleSearchWorker init error: $e');
    } finally {
      _isSpawning = false;
    }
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
          final verses = rawList
              .map((e) => VerseItem.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList();
          completer.complete(verses);
        } else {
          completer.complete(null);
        }
      }
    }
  }

  /// Sends an FTS5 search query to the persistent background isolate.
  /// Returns `null` if the worker isolate is not available (triggering main isolate fallback).
  static Future<List<VerseItem>?> searchFts({
    required String ftsQuery,
    required String searchCode,
    required String displayCode,
    required BibleTestamentFilter testament,
    required int limit,
  }) async {
    if (!_isReady || _workerPort == null) {
      return null;
    }

    final id = ++_seq;
    final completer = Completer<List<VerseItem>?>();
    _pending[id] = completer;

    _workerPort!.send({
      'type': 'search_fts',
      'id': id,
      'ftsQuery': ftsQuery,
      'searchCode': searchCode,
      'displayCode': displayCode,
      'testament': testament.name,
      'limit': limit,
    });

    try {
      return await completer.future.timeout(const Duration(seconds: 3));
    } catch (e) {
      _pending.remove(id);
      return null;
    }
  }

  /// Background isolate entry point.
  static void _workerEntry(SendPort mainSendPort) {
    final commandPort = ReceivePort();
    mainSendPort.send(commandPort.sendPort);

    Database? db;
    SendPort? replyPort;

    commandPort.listen((dynamic message) {
      if (message is! Map) return;
      final type = message['type'] as String?;

      if (type == 'init') {
        final dbPath = message['dbPath'] as String;
        replyPort = message['replyPort'] as SendPort?;
        final readyPort = message['readyPort'] as SendPort?;

        try {
          db = sqlite3.open(dbPath);
          db!.execute('PRAGMA journal_mode = WAL;');
          db!.execute('PRAGMA synchronous = NORMAL;');
          // Warm up FTS5 root pages
          db!.select('SELECT rowid FROM verses_fts LIMIT 1;');
          readyPort?.send('ready');
        } catch (e) {
          readyPort?.send('error: $e');
        }
      } else if (type == 'search_fts') {
        final id = message['id'] as int;
        if (db == null) {
          replyPort?.send({'id': id, 'error': 'Database not initialized'});
          return;
        }

        try {
          final ftsQuery = message['ftsQuery'] as String;
          final searchCode = message['searchCode'] as String;
          final displayCode = message['displayCode'] as String;
          final testamentStr = message['testament'] as String;
          final limit = message['limit'] as int;

          String testamentClause = '';
          if (testamentStr == 'ot') {
            testamentClause = ' AND v.book_index < 39';
          } else if (testamentStr == 'nt') {
            testamentClause = ' AND v.book_index >= 39';
          }

          final String sql;
          final List<dynamic> params;

          if (searchCode == displayCode) {
            sql = '''
              SELECT v.book_name, v.book_index, v.chapter, v.verse, f.text
              FROM verses_fts f
              JOIN verses v ON v.id = f.verse_id
              WHERE verses_fts MATCH ? AND f.translation = ?$testamentClause
              LIMIT ?
            ''';
            params = [ftsQuery, searchCode, limit];
          } else {
            sql = '''
              SELECT v.book_name, v.book_index, v.chapter, v.verse, tv.text
              FROM verses_fts f
              JOIN verses v ON v.id = f.verse_id
              JOIN translation_verses tv ON tv.verse_id = f.verse_id AND tv.translation = ?
              WHERE verses_fts MATCH ? AND f.translation = ?$testamentClause
              LIMIT ?
            ''';
            params = [displayCode, ftsQuery, searchCode, limit];
          }

          final ResultSet rows = db!.select(sql, params);
          final List<Map<String, dynamic>> results = [];
          final Set<String> seenRefs = {};

          for (final row in rows) {
            final bookName = row['book_name'] as String;
            final ch = row['chapter'] as int;
            final v = row['verse'] as int;
            final ref = '$bookName $ch:$v';
            if (seenRefs.contains(ref)) continue;
            seenRefs.add(ref);

            final rawText = row['text'] as String;
            results.add({
              'reference': ref,
              'book': bookName,
              'chapter': ch,
              'verse': v,
              'text': BibleEngine.cleanVerseText(rawText),
              'translation': displayCode,
            });
          }

          replyPort?.send({'id': id, 'results': results});
        } catch (e) {
          replyPort?.send({'id': id, 'error': '$e'});
        }
      }
    });
  }
}
