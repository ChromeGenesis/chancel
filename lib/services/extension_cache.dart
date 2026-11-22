import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:sqlite3/sqlite3.dart';

import '../models/extension_models.dart';
import '../models/song_models.dart';
import 'app_storage.dart';
import 'logger.dart';
import 'song_search_ranker.dart';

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

  Future<File> _fileFor(String id) async {
    final dir = await AppStorage.getExtensionsDirectory();
    final cache = Directory('${dir.path}${Platform.pathSeparator}$_cacheDir');
    if (!cache.existsSync()) await cache.create(recursive: true);
    return File('${cache.path}${Platform.pathSeparator}$id.db');
  }

  Future<void> remove(String id) async {
    _connections.remove(id)?.close();
    _syncedKeys.remove(id);
    final file = await _fileFor(id);
    try {
      if (file.existsSync()) await file.delete();
    } catch (e) {
      Logger.error('Could not delete extension cache for $id: $e');
    }
  }

  Future<List<int>> _fetch(InstalledExtension extension) async {
    final source = extension.source;
    if (source.kind == ExtensionSourceKind.asset) {
      final data = await rootBundle.load(source.location);
      return data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
    }
    final uri = Uri.parse(source.location);
    if (!uri.isAbsolute || !(uri.isScheme('http') || uri.isScheme('https'))) {
      throw const FormatException('Extension source must be an http(s) url');
    }
    final response = await http.get(uri).timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw StateError('Content download failed (${response.statusCode})');
    }
    return response.bodyBytes;
  }

  /// Downloads and indexes the source on first use, or when its version or
  /// checksum changes. Subsequent calls are no-ops.
  Future<void> ensureSynced(InstalledExtension extension) async {
    final key = '${extension.source.version}:${extension.source.checksum}';
    if (_syncedKeys[extension.id] == key) return;

    final file = await _fileFor(extension.id);
    Database? probe;
    try {
      if (file.existsSync()) {
        probe = sqlite3.open(file.path, mode: OpenMode.readOnly);
        final rows = probe.select(
          "SELECT v FROM meta WHERE k IN ('version','checksum');",
        );
        final meta = {for (final r in rows) r['k'] as String: r['v'] as String};
        if (meta['version'] == extension.source.version &&
            meta['checksum'] == extension.source.checksum) {
          _syncedKeys[extension.id] = key;
          return;
        }
      }
    } catch (_) {
      // Unreadable/stale cache — rebuild below.
    } finally {
      probe?.close();
    }

    final bytes = await _fetch(extension);
    final payload = ExtensionPayload.decode(bytes);
    if (extension.source.checksum.isNotEmpty) {
      // Checksum verification is done by the caller at install time for the
      // package; for content the source may rotate, so only a pinned checksum
      // is enforced here.
      final digest = sha256.convert(bytes).toString();
      if (digest != extension.source.checksum) {
        throw StateError('Content checksum mismatch for ${extension.id}');
      }
    }

    if (file.existsSync()) await file.delete();
    final db = sqlite3.open(file.path);
    try {
      _createSchema(db);
      _populate(db, payload);
      db.execute(
        "INSERT INTO meta(k, v) VALUES ('version', ?), ('checksum', ?);",
        [extension.source.version, extension.source.checksum],
      );
    } catch (e) {
      db.close();
      if (file.existsSync()) {
        try {
          await file.delete();
        } catch (_) {}
      }
      rethrow;
    }
    db.close();
    _syncedKeys[extension.id] = key;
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
      for (final row in payload.list('songs')) {
        final id = (row['id'] as String? ?? '').trim();
        final title = (row['title'] as String? ?? '').trim();
        if (id.isEmpty || title.isEmpty) continue;
        final sections = (row['sections'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((s) => {
                  'name': (s['name'] as String? ?? '').toString(),
                  'lines': (s['lines'] as List<dynamic>? ?? const [])
                      .map((line) => line.toString())
                      .toList(),
                })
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
        ftsStmt.execute([id, title, artist, sectionsJson]);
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
        if (id.isEmpty || name.isEmpty) continue;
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
          .map((t) => '"${t.replaceAll('"', '')}"')
          .join(' ');
    }
    if (tokens.isEmpty) return const [];

    final result = <SongItem>[];
    for (final extension in extensions) {
      if (!extension.manifest.provides(ExtensionCapability.songProvider)) {
        continue;
      }
      try {
        await ensureSynced(extension);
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
    for (final extension in extensions) {
      if (!extension.manifest.provides(ExtensionCapability.lyricsProvider)) {
        continue;
      }
      try {
        await ensureSynced(extension);
        final rows = (await _connection(extension.id)).select(
          'SELECT text FROM lyrics WHERE title_norm = ? '
          'AND (artist_norm = ? OR artist_norm = \'\') LIMIT 1;',
          [wantedTitle, wantedArtist],
        );
        if (rows.isNotEmpty) return rows.first['text'] as String;
      } catch (e) {
        Logger.error('Extension lyrics read failed for ${extension.id}: $e');
      }
    }
    return null;
  }

  Future<List<ExtensionTranslation>> translations(
    Iterable<InstalledExtension> extensions,
  ) async {
    final result = <ExtensionTranslation>[];
    for (final extension in extensions) {
      if (!extension.manifest.provides(
        ExtensionCapability.scriptureProvider,
      )) {
        continue;
      }
      try {
        await ensureSynced(extension);
        final rows = (await _connection(extension.id)).select(
          'SELECT id, name, language, verses_json FROM translations;',
        );
        for (final row in rows) {
          final verses = <({int book, int chapter, int verse, String text})>[];
          for (final value
              in jsonDecode(row['verses_json'] as String) as List<dynamic>) {
            if (value is! Map) continue;
            final book = int.tryParse(value['book']?.toString() ?? '');
            final chapter = int.tryParse(value['chapter']?.toString() ?? '');
            final verse = int.tryParse(value['verse']?.toString() ?? '');
            if (book == null || chapter == null || verse == null) continue;
            verses.add(
              (
                book: book,
                chapter: chapter,
                verse: verse,
                text: value['text']?.toString() ?? '',
              ),
            );
          }
          result.add(
            ExtensionTranslation(
              id: row['id'] as String,
              name: row['name'] as String,
              language: row['language'] as String? ?? 'en',
              verses: verses,
            ),
          );
        }
      } catch (e) {
        Logger.error('Extension translations read failed: $e');
      }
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

  static String normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();
}
