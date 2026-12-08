import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sqlite3/sqlite3.dart';

import '../models/extension_models.dart';
import '../models/song_models.dart';
import 'app_storage.dart';
import 'extension_urls.dart';

import 'logger.dart';
import 'song_search_ranker.dart';

final RegExp _thousandsSeparator = RegExp(r'(\d)(?=(\d{3})+(?!\d))');
final RegExp _nonLetterDigit = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

/// Per-extension content cache.
///
/// Packages are only pointers. Content is downloaded once into a SQLite file
/// with its own FTS index; only the rows a query needs are materialized. The
/// app never holds an extension's whole library in memory.
class ExtensionCache {
  static final ExtensionCache instance = ExtensionCache._();
  ExtensionCache._();

  static const _cacheDir = 'cache';

  final Map<String, Database> _connections = {};
  final Map<String, String> _syncedKeys = {};
  final Map<String, Future<void>> _syncing = {};

  /// Live download/index state per extension. Settings, the song view and the
  /// scripture view all read this so "installed" never looks like "ready"
  /// while the content is still in flight.
  final ValueNotifier<Map<String, ExtensionSyncStatus>> statuses =
      ValueNotifier(const <String, ExtensionSyncStatus>{});

  ExtensionSyncStatus statusOf(String id) =>
      statuses.value[id] ?? const ExtensionSyncStatus();

  /// Called the moment a package is installed, before the background fetch
  /// starts, so the UI never shows an empty "installed" card.
  void markPending(String id) => _setStatus(
    id,
    const ExtensionSyncStatus(state: ExtensionSyncState.pending),
  );

  void _setStatus(String id, ExtensionSyncStatus status) {
    statuses.value = <String, ExtensionSyncStatus>{
      ...statuses.value,
      id: status,
    };
  }

  final Map<String, List<({int book, int chapter, int verse, String text})>>
  _versesCache = {};

  Future<File> _fileFor(String id) async {
    final dir = await AppStorage.getExtensionsDirectory();
    final cache = Directory('${dir.path}${Platform.pathSeparator}$_cacheDir');
    if (!cache.existsSync()) await cache.create(recursive: true);
    return File('${cache.path}${Platform.pathSeparator}$id.db');
  }

  Future<void> remove(String id) async {
    // Wait for any in-flight rebuild so it cannot recreate the file after it
    // has been deleted below.
    final pending = _syncing[id];
    if (pending != null) {
      try {
        await pending;
      } catch (_) {}
    }
    _connections.remove(id)?.close();
    _syncedKeys.remove(id);
    _syncing.remove(id);
    if (statuses.value.containsKey(id)) {
      statuses.value = <String, ExtensionSyncStatus>{...statuses.value}
        ..remove(id);
    }
    _versesCache.removeWhere((key, _) => key.startsWith('$id:'));
    final file = await _fileFor(id);
    try {
      if (file.existsSync()) await file.delete();
      for (final suffix in ['-wal', '-shm']) {
        final sidecar = File('${file.path}$suffix');
        if (sidecar.existsSync()) await sidecar.delete();
      }
    } catch (e) {
      Logger.error('Could not delete extension cache for $id: $e');
    }
  }

  /// Dumps an extension's cache back to the authoring JSON shape. Used by the
  /// Song Kit so new songs can be appended without losing translations or
  /// lyrics that came from the original package.
  Future<Map<String, dynamic>> exportContent(
    InstalledExtension extension,
  ) async {
    await ensureSynced(extension);
    final db = await _connection(extension.id);
    final songs = db
        .select(
          'SELECT id, title, artist, key, ccli, category, sections_json '
          'FROM songs ORDER BY id;',
        )
        .map(
          (row) => {
            'id': row['id'],
            'title': row['title'],
            'artist': row['artist'],
            'key': row['key'],
            'ccli': row['ccli'],
            'category': row['category'],
            'sections': jsonDecode(row['sections_json'] as String),
          },
        )
        .toList();
    final lyrics = db
        .select(
          'SELECT title_norm, artist_norm, text FROM lyrics '
          'ORDER BY title_norm, artist_norm;',
        )
        .map(
          (row) => {
            'title': row['title_norm'],
            'artist': row['artist_norm'],
            'text': row['text'],
          },
        )
        .toList();
    final translations = db
        .select(
          'SELECT id, name, language, verses_json FROM translations ORDER BY id;',
        )
        .map(
          (row) => {
            'id': row['id'],
            'name': row['name'],
            'language': row['language'],
            'verses': jsonDecode(row['verses_json'] as String),
          },
        )
        .toList();
    return {'songs': songs, 'lyrics': lyrics, 'translations': translations};
  }

  /// True when the on-disk cache matches the extension's source version.
  Future<bool> isSynced(InstalledExtension extension) async {
    final key = '${extension.source.version}:${extension.source.checksum}';
    if (_syncedKeys[extension.id] == key) return true;
    final file = await _fileFor(extension.id);
    if (!file.existsSync()) return false;
    Database? probe;
    try {
      probe = sqlite3.open(file.path, mode: OpenMode.readOnly);
      final rows = probe.select(
        "SELECT k, v FROM meta WHERE k IN ('version','checksum');",
      );
      final meta = {for (final r in rows) r['k'] as String: r['v'] as String};
      return meta['version'] == extension.source.version &&
          meta['checksum'] == extension.source.checksum;
    } catch (_) {
      return false;
    } finally {
      probe?.close();
    }
  }

  /// Warms caches in the background. Failures are logged, never thrown.
  Future<void> prefetch(Iterable<InstalledExtension> extensions) async {
    for (final extension in extensions) {
      try {
        await ensureSynced(extension);
      } catch (e) {
        Logger.warning('Could not warm extension cache ${extension.id}: $e');
      }
    }
  }

  Future<List<int>> _fetch(
    InstalledExtension extension, {
    void Function(int received, int? total)? onProgress,
  }) async {
    final source = extension.source;
    if (source.kind == ExtensionSourceKind.asset) {
      final data = await rootBundle.load(source.location);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    }
    if (source.kind == ExtensionSourceKind.file) {
      // Locally authored content: no network, but the checksum checked below
      // still has to match what was authored.
      return File(source.location).readAsBytes();
    }
    return fetchValidatedBytes(
      source.location,
      allowedHosts: extension.manifest.networkHosts,
      maxBytes: 64 * 1024 * 1024,
      onProgress: onProgress,
    );
  }

  /// Downloads and indexes the source on first use, or when its version or
  /// checksum changes. Subsequent calls are no-ops.
  Future<void> ensureSynced(InstalledExtension extension) async {
    final key = '${extension.source.version}:${extension.source.checksum}';
    if (_syncedKeys[extension.id] == key) {
      if (statuses.value[extension.id]?.state != ExtensionSyncState.ready) {
        _setStatus(
          extension.id,
          const ExtensionSyncStatus(state: ExtensionSyncState.ready),
        );
      }
      return;
    }
    final inFlight = _syncing[extension.id];
    if (inFlight != null) return inFlight;

    final future = _rebuildCache(extension, key);
    _syncing[extension.id] = future;
    try {
      await future;
      // A concurrent source change may have invalidated the in-flight sync.
      if (_syncedKeys[extension.id] != key) {
        await _rebuildCache(extension, key);
      }
    } finally {
      _syncing.remove(extension.id);
    }
  }

  Future<void> _rebuildCache(InstalledExtension extension, String key) async {
    final file = await _fileFor(extension.id);
    Database? probe;
    try {
      if (file.existsSync()) {
        probe = sqlite3.open(file.path, mode: OpenMode.readOnly);
        final rows = probe.select(
          "SELECT k, v FROM meta WHERE k IN ('version','checksum');",
        );
        final meta = {for (final r in rows) r['k'] as String: r['v'] as String};
        if (meta['version'] == extension.source.version &&
            meta['checksum'] == extension.source.checksum) {
          _syncedKeys[extension.id] = key;
          _setStatus(
            extension.id,
            ExtensionSyncStatus(
              state: ExtensionSyncState.ready,
              detail: _describe(probe),
            ),
          );
          return;
        }
      }
    } catch (_) {
      // Unreadable/stale cache — rebuild below.
    } finally {
      probe?.close();
    }

    _setStatus(
      extension.id,
      const ExtensionSyncStatus(state: ExtensionSyncState.downloading),
    );
    try {
      final bytes = await _fetch(
        extension,
        onProgress: (received, total) => _setStatus(
          extension.id,
          ExtensionSyncStatus(
            state: ExtensionSyncState.downloading,
            received: received,
            total: total,
          ),
        ),
      );
      final payload = ExtensionPayload.decode(bytes);
      if (extension.source.kind != ExtensionSourceKind.asset &&
          extension.source.checksum.isEmpty) {
        throw StateError('Extension content has no pinned checksum');
      }
      if (extension.source.checksum.isNotEmpty) {
        final digest = sha256.convert(bytes).toString();
        if (digest != extension.source.checksum) {
          throw StateError('Content checksum mismatch for ${extension.id}');
        }
      }

      _setStatus(
        extension.id,
        const ExtensionSyncStatus(state: ExtensionSyncState.indexing),
      );
      // A source change replaces the file, so any open reader must be released
      // first — otherwise later queries would keep reading the deleted inode.
      _connections.remove(extension.id)?.close();
      if (file.existsSync()) await file.delete();
      final db = sqlite3.open(file.path);
      String? detail;
      try {
        _createSchema(db);
        _populate(db, payload);
        db.execute(
          "INSERT INTO meta(k, v) VALUES ('version', ?), ('checksum', ?);",
          [extension.source.version, extension.source.checksum],
        );
        detail = _describe(db);
      } finally {
        db.close();
      }
      _syncedKeys[extension.id] = key;
      _setStatus(
        extension.id,
        ExtensionSyncStatus(state: ExtensionSyncState.ready, detail: detail),
      );
    } catch (e) {
      _setStatus(
        extension.id,
        ExtensionSyncStatus(
          state: ExtensionSyncState.failed,
          error: e.toString(),
        ),
      );
      if (file.existsSync()) {
        try {
          await file.delete();
          for (final suffix in ['-wal', '-shm']) {
            final sidecar = File('${file.path}$suffix');
            if (sidecar.existsSync()) await sidecar.delete();
          }
        } catch (_) {}
      }
      rethrow;
    }
  }

  /// Short, truthful summary of what the cache now contains. Shown next to
  /// "Ready" so an operator knows which part of the app to look in.
  static String _countLabel(int value) => value.toString().replaceAllMapped(
    _thousandsSeparator,
    (match) => '${match[1]},',
  );

  static String _describe(Database db) {
    int count(String table) {
      try {
        return (db.select('SELECT COUNT(*) AS n FROM $table;').first['n']
                as num)
            .toInt();
      } catch (_) {
        return 0;
      }
    }

    final parts = <String>[];
    final songs = count('songs');
    final lyrics = count('lyrics');
    final translations = count('translations');
    if (songs > 0) {
      parts.add('${_countLabel(songs)} songs');
    }
    if (lyrics > 0) {
      parts.add('${_countLabel(lyrics)} lyric sets');
    }
    if (translations > 0) {
      parts.add('${_countLabel(translations)} translations');
    }
    return parts.join(' · ');
  }

  static void _createSchema(Database db) {
    db.execute('''
      CREATE TABLE songs (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        artist TEXT NOT NULL DEFAULT '',
        key TEXT NOT NULL DEFAULT 'C',
        ccli TEXT NOT NULL DEFAULT '',
        category TEXT NOT NULL DEFAULT 'Hymn',
        sections_json TEXT NOT NULL
      );
      CREATE VIRTUAL TABLE songs_fts USING fts5(
        id UNINDEXED, title, artist, lyrics_text
      );
      CREATE TABLE lyrics (
        title_norm TEXT NOT NULL,
        artist_norm TEXT NOT NULL,
        text TEXT NOT NULL
      );
      CREATE TABLE translations (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        language TEXT NOT NULL DEFAULT 'en',
        verses_json TEXT NOT NULL
      );
      CREATE TABLE meta (k TEXT PRIMARY KEY, v TEXT NOT NULL);
    ''');
  }

  static void _populate(Database db, ExtensionPayload payload) {
    final songStmt = db.prepare('''
      INSERT INTO songs(id, title, artist, key, ccli, category, sections_json)
      VALUES (?, ?, ?, ?, ?, ?, ?);
    ''');
    final ftsStmt = db.prepare('''
      INSERT INTO songs_fts(id, title, artist, lyrics_text) VALUES (?, ?, ?, ?);
    ''');
    final lyricStmt = db.prepare('''
      INSERT INTO lyrics(title_norm, artist_norm, text) VALUES (?, ?, ?);
    ''');
    final translationStmt = db.prepare('''
      INSERT INTO translations(id, name, language, verses_json)
      VALUES (?, ?, ?, ?);
    ''');
    try {
      db.execute('BEGIN TRANSACTION;');
      final seenSongs = <String>{};
      final seenTranslations = <String>{};
      for (final row in payload.list('songs')) {
        final id = (row['id'] as String? ?? '').trim();
        final title = (row['title'] as String? ?? '').trim();
        if (id.isEmpty || title.isEmpty || !seenSongs.add(id)) continue;
        final sections = (row['sections'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map(
              (s) => {
                'name': (s['name'] as String? ?? '').toString(),
                'lines': (s['lines'] as List<dynamic>? ?? const [])
                    .map((line) => line.toString())
                    .toList(),
              },
            )
            .toList();
        final sectionsJson = json.encode(sections);
        final artist = (row['artist'] as String? ?? '').toString();
        songStmt.execute([
          id,
          title,
          artist,
          (row['key'] as String? ?? 'C').toString(),
          (row['ccli'] as String? ?? '').toString(),
          (row['category'] as String? ?? 'Hymn').toString(),
          sectionsJson,
        ]);
        final searchableText = sections
            .map(
              (s) => '${s['name']} ${(s['lines'] as List<String>).join(' ')}',
            )
            .join(' ');
        ftsStmt.execute([id, title, artist, searchableText]);
      }
      for (final row in payload.list('lyrics')) {
        final title = normalize(row['title']?.toString() ?? '');
        final artist = normalize(row['artist']?.toString() ?? '');
        final text = (row['text'] as String? ?? '').trim();
        if (title.isEmpty || text.isEmpty) continue;
        lyricStmt.execute([title, artist, text]);
      }
      for (final row in payload.list('translations')) {
        final id = (row['id'] as String? ?? '').trim();
        final name = (row['name'] as String? ?? '').trim();
        if (id.isEmpty || name.isEmpty || !seenTranslations.add(id)) continue;
        translationStmt.execute([
          id,
          name,
          (row['language'] as String? ?? 'en').toString(),
          json.encode(row['verses'] as List<dynamic>? ?? const []),
        ]);
      }
      db.execute('COMMIT;');
    } catch (_) {
      db.execute('ROLLBACK;');
      rethrow;
    } finally {
      songStmt.close();
      ftsStmt.close();
      lyricStmt.close();
      translationStmt.close();
    }
  }

  Future<Database> _connection(String id) async {
    var db = _connections[id];
    if (db != null) return db;
    final file = await _fileFor(id);
    final path = file.path;
    if (!File(path).existsSync()) {
      throw StateError('Extension cache for $id is missing');
    }
    db = sqlite3.open(path, mode: OpenMode.readOnly);
    _connections[id] = db;
    return db;
  }

  /// Metadata-only rows for the library grid. Sections are left empty and
  /// loaded on demand when the operator opens a song.
  Future<List<SongItem>> songSummaries(
    Iterable<InstalledExtension> extensions,
  ) async {
    final result = <SongItem>[];
    for (final extension in extensions) {
      if (!extension.manifest.provides(ExtensionCapability.songProvider)) {
        continue;
      }
      try {
        if (!await isSynced(extension)) continue;
        final rows = (await _connection(extension.id)).select(
          'SELECT id, title, artist, key, ccli, category FROM songs '
          'ORDER BY title COLLATE NOCASE;',
        );
        for (final row in rows) {
          result.add(
            SongItem(
              id: '${extension.id}:${row['id'] as String}',
              title: row['title'] as String,
              artist: row['artist'] as String? ?? '',
              key: row['key'] as String? ?? 'C',
              ccli: row['ccli'] as String? ?? '',
              category: row['category'] as String? ?? 'Hymn',
              sections: const [],
            ),
          );
        }
      } catch (e) {
        Logger.error('Extension library read failed for ${extension.id}: $e');
      }
    }
    return result;
  }

  Future<List<SongItem>> search(
    Iterable<InstalledExtension> extensions,
    String query, {
    int limit = 40,
  }) async {
    final prep = SongSearchRanker.prepareQuery(query);
    var tokens = prep.ftsTokens.trim();
    if (tokens.isEmpty) {
      tokens = prep.rawTokens
          .where((t) => t.length >= 2)
          .map((t) => '"${normalize(t)}"')
          .where((t) => t != '""')
          .join(' ');
    }
    if (tokens.isEmpty) return const [];

    final result = <SongItem>[];
    for (final extension in extensions) {
      if (!extension.manifest.provides(ExtensionCapability.songProvider)) {
        continue;
      }
      try {
        // Never download on a keystroke. Caches are warmed in the background;
        // a source that has not synced yet simply contributes no results.
        if (!await isSynced(extension)) continue;
        final rows = (await _connection(extension.id)).select(
          'SELECT s.id, s.title, s.artist, s.key, s.ccli, s.category, '
          's.sections_json, bm25(songs_fts) AS score '
          'FROM songs_fts f JOIN songs s ON f.id = s.id '
          'WHERE songs_fts MATCH ? ORDER BY score ASC LIMIT ?;',
          [tokens, limit],
        );
        for (final row in rows) {
          result.add(
            SongItem(
              id: '${extension.id}:${row['id'] as String}',
              title: row['title'] as String,
              artist: row['artist'] as String? ?? '',
              key: row['key'] as String? ?? 'C',
              ccli: row['ccli'] as String? ?? '',
              category: row['category'] as String? ?? 'Hymn',
              sections: _sections(row['sections_json'] as String? ?? '[]'),
            ),
          );
        }
      } catch (e) {
        Logger.error('Extension search failed for ${extension.id}: $e');
      }
    }
    return result;
  }

  Future<SongItem?> getSong(
    InstalledExtension extension,
    String localId,
  ) async {
    try {
      await ensureSynced(extension);
      final rows = (await _connection(extension.id)).select(
        'SELECT id, title, artist, key, ccli, category, sections_json '
        'FROM songs WHERE id = ? LIMIT 1;',
        [localId],
      );
      if (rows.isEmpty) return null;
      final row = rows.first;
      return SongItem(
        id: '${extension.id}:${row['id'] as String}',
        title: row['title'] as String,
        artist: row['artist'] as String? ?? '',
        key: row['key'] as String? ?? 'C',
        ccli: row['ccli'] as String? ?? '',
        category: row['category'] as String? ?? 'Hymn',
        sections: _sections(row['sections_json'] as String? ?? '[]'),
      );
    } catch (e) {
      Logger.error('Extension song read failed: $e');
      return null;
    }
  }

  Future<String?> lyricsFor(
    Iterable<InstalledExtension> extensions,
    String title,
    String artist,
  ) async {
    final wantedTitle = normalize(title);
    final wantedArtist = normalize(artist);
    String? blankFallback;
    for (final extension in extensions) {
      if (!extension.manifest.provides(ExtensionCapability.lyricsProvider)) {
        continue;
      }
      try {
        await ensureSynced(extension);
        final db = await _connection(extension.id);
        final exact = db.select(
          'SELECT text FROM lyrics WHERE title_norm = ? '
          'AND artist_norm = ? LIMIT 1;',
          [wantedTitle, wantedArtist],
        );
        if (exact.isNotEmpty) return exact.first['text'] as String;
        if (blankFallback == null) {
          final generic = db.select(
            'SELECT text FROM lyrics WHERE title_norm = ? '
            'AND artist_norm = \'\' LIMIT 1;',
            [wantedTitle],
          );
          if (generic.isNotEmpty) {
            blankFallback = generic.first['text'] as String;
          }
        }
      } catch (e) {
        Logger.error('Extension lyrics read failed for ${extension.id}: $e');
      }
    }
    return blankFallback;
  }

  /// Metadata only — never loads the verses of every translation into memory.
  Future<List<ExtensionTranslation>> translationSummaries(
    Iterable<InstalledExtension> extensions,
  ) async {
    final result = <ExtensionTranslation>[];
    for (final extension in extensions) {
      if (!extension.manifest.provides(ExtensionCapability.scriptureProvider)) {
        continue;
      }
      try {
        if (!await isSynced(extension)) continue;
        final rows = (await _connection(
          extension.id,
        )).select('SELECT id, name, language FROM translations;');
        for (final row in rows) {
          result.add(
            ExtensionTranslation(
              id: row['id'] as String,
              name: row['name'] as String,
              language: row['language'] as String? ?? 'en',
              verses: const [],
            ),
          );
        }
      } catch (e) {
        Logger.error('Extension translation list failed: $e');
      }
    }
    return result;
  }

  /// Verses for one translation, optionally narrowed to a chapter. This is
  /// the only path that materializes verse text.
  Future<List<({int book, int chapter, int verse, String text})>> versesOf(
    InstalledExtension extension,
    String translationId, {
    int? book,
    int? chapter,
  }) async {
    final result = <({int book, int chapter, int verse, String text})>[];
    final key = '${extension.id}:$translationId';
    try {
      if (!await isSynced(extension)) return result;
      var all = _versesCache[key];
      if (all == null) {
        final rows = (await _connection(extension.id)).select(
          'SELECT verses_json FROM translations WHERE id = ? LIMIT 1;',
          [translationId],
        );
        if (rows.isEmpty) return result;
        all = [];
        for (final value
            in jsonDecode(rows.first['verses_json'] as String)
                as List<dynamic>) {
          if (value is! Map) continue;
          final vBook = int.tryParse(value['book']?.toString() ?? '');
          final vChapter = int.tryParse(value['chapter']?.toString() ?? '');
          final vVerse = int.tryParse(value['verse']?.toString() ?? '');
          if (vBook == null || vChapter == null || vVerse == null) continue;
          all.add((
            book: vBook,
            chapter: vChapter,
            verse: vVerse,
            text: value['text']?.toString() ?? '',
          ));
        }
        _versesCache[key] = all;
      }
      for (final v in all) {
        if (book != null && v.book != book) continue;
        if (chapter != null && v.chapter != chapter) continue;
        result.add(v);
      }
    } catch (e) {
      Logger.error('Extension verse read failed: $e');
    }
    return result;
  }

  static List<SongSection> _sections(String json) {
    try {
      return (jsonDecode(json) as List<dynamic>)
          .whereType<Map>()
          .map(
            (s) => SongSection(
              name: (s['name'] as String? ?? '').toString(),
              lines: (s['lines'] as List<dynamic>? ?? const [])
                  .map((line) => line.toString())
                  .toList(),
            ),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static String normalize(String value) =>
      value.toLowerCase().replaceAll(_nonLetterDigit, ' ').trim();
}
