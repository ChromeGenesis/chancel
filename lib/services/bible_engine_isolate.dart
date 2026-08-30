part of 'bible_engine.dart';

/// Persistent background worker isolate for SQLite FTS5 Bible searches.
///
/// Spun up once at app pre-warm ([BibleEngine.preWarmTranslations]).
/// Keeps the SQLite database connection open and ready in the worker isolate,
/// ensuring all subsequent user queries execute with 0ms isolate startup overhead
/// and zero blocking on the Flutter UI thread.
class _BibleSearchWorker {
  static final _worker = IsolateWorker<VerseItem>(
    name: 'BibleSearchWorker',
    workerEntry: _workerEntry,
    parseResults: (rawList) => rawList
        .map((e) => VerseItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );

  /// Spawns the persistent background isolate if not already active.
  static Future<void> init(String dbPath) async {
    await _worker.init({'dbPath': dbPath});
  }

  /// Sends an FTS5 search query to the persistent background isolate.
  /// Returns `null` if the worker isolate is not available (triggering main isolate fallback).
  static Future<List<VerseItem>?> searchFts({
    required String query,
    required String ftsQuery,
    required String searchCode,
    required String displayCode,
    required BibleTestamentFilter testament,
    required int limit,
  }) async {
    return _worker.sendRequest(message: {
      'type': 'search_fts',
      'query': query,
      'ftsQuery': ftsQuery,
      'searchCode': searchCode,
      'displayCode': displayCode,
      'testament': testament.name,
      'limit': limit,
    });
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
          final query = message['query'] as String? ?? '';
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
          final fetchLimit = limit < 100 ? 100 : limit;

          if (searchCode == displayCode) {
            sql = '''
              SELECT v.book_name, v.book_index, v.chapter, v.verse, f.text
              FROM verses_fts f
              JOIN verses v ON v.id = f.verse_id
              WHERE verses_fts MATCH ? AND f.translation = ?$testamentClause
              LIMIT ?
            ''';
            params = [ftsQuery, searchCode, fetchLimit];
          } else {
            sql = '''
              SELECT v.book_name, v.book_index, v.chapter, v.verse, tv.text
              FROM verses_fts f
              JOIN verses v ON v.id = f.verse_id
              JOIN translation_verses tv ON tv.verse_id = f.verse_id AND tv.translation = ?
              WHERE verses_fts MATCH ? AND f.translation = ?$testamentClause
              LIMIT ?
            ''';
            params = [displayCode, ftsQuery, searchCode, fetchLimit];
          }

          final ResultSet rows = db!.select(sql, params);
          final List<VerseItem> items = [];
          final Set<String> seenRefs = {};

          for (final row in rows) {
            final bookName = row['book_name'] as String;
            final ch = row['chapter'] as int;
            final v = row['verse'] as int;
            final ref = '$bookName $ch:$v';
            if (seenRefs.contains(ref)) continue;
            seenRefs.add(ref);

            final rawText = row['text'] as String;
            items.add(VerseItem(
              reference: ref,
              book: bookName,
              chapter: ch,
              verse: v,
              text: BibleEngine.cleanVerseText(rawText),
              translation: displayCode,
            ));
          }

          final ranked = _BibleSearch._rankVerses(items, query);
          final results = ranked.take(limit).map((v) => v.toJson()).toList();

          replyPort?.send({'id': id, 'results': results});
        } catch (e) {
          replyPort?.send({'id': id, 'error': '$e'});
        }
      }
    });
  }
}
