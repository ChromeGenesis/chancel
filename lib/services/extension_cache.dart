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
  final Map<String, String> _syncingKeys = {};

  /// Bumped whenever a cache finishes a first sync or an in-place update.
  /// [ExtensionService] listens so the song library reloads without a restart.
  final ValueNotifier<int> contentRevision = ValueNotifier(0);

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

  /// Decoded verse lists per extension translation, insertion-ordered.
  ///
  /// A full Bible extension translation is tens of MB of strings. The map used
  /// to grow for every translation ever read and was only cleared on a resync,
  /// so a session that browsed two or three translations kept them all. Bound
  /// it to the most recent two; revisiting an evicted translation re-decodes
  /// its JSON once.
  final Map<String, List<({int book, int chapter, int verse, String text})>>
  _versesCache = {};
  static const int _maxVersesCacheEntries = 2;

  void _rememberVerses(
    String key,
    List<({int book, int chapter, int verse, String text})> verses,
  ) {
    _versesCache.remove(key);
    _versesCache[key] = verses;
    while (_versesCache.length > _maxVersesCacheEntries) {
      _versesCache.remove(_versesCache.keys.first);
    }
  }

  void _forgetVerses(String id) {
    _versesCache.removeWhere((key, _) => key.startsWith('$id:'));
  }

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
    _syncingKeys.remove(id);
    if (statuses.value.containsKey(id)) {
      statuses.value = <String, ExtensionSyncStatus>{...statuses.value}
        ..remove(id);
    }
    _forgetVerses(id);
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
          'SELECT title, artist, text FROM lyrics '
          'ORDER BY title_norm, artist_norm;',
        )
        .map(
          (row) => {
            'title': row['title'],
            'artist': row['artist'],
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
      return _hasCurrentSchema(probe) &&
          meta['version'] == extension.source.version &&
          meta['checksum'] == extension.source.checksum;
    } catch (_) {
      return false;
    } finally {
      probe?.close();
    }
  }

  /// The lyrics cache gained display `title`/`artist` columns so a lyric-only
  /// entry can be shown as a real song. A cache built before that cannot
  /// answer [lyricSongSummaries], so it is rebuilt once instead of being read
  /// half-broken.
  static bool _hasCurrentSchema(Database db) {
    try {
      final columns = db
          .select('PRAGMA table_info(lyrics);')
          .map((row) => row['name'] as String)
          .toSet();
      if (!columns.contains('title') || !columns.contains('artist')) {
        return false;
      }
      // The lyrics FTS index and its sync triggers are part of the schema:
      // without them a cache can hold text that search will never see.
      final objects = db
          .select(
            "SELECT name FROM sqlite_master WHERE name IN "
            "('lyrics_fts','lyrics_ai','lyrics_ad','lyrics_au');",
          )
          .map((row) => row['name'] as String)
          .toSet();
      return objects.containsAll(const {
        'lyrics_fts',
        'lyrics_ai',
        'lyrics_ad',
        'lyrics_au',
      });
    } catch (_) {
      return false;
    }
  }

  /// True when a cache file exists, even if it predates the package's current
  /// checksum. Search and reading keep serving the previous content while an
  /// update downloads, so an update never blanks the library.
  ///
  /// [requireLyricSchema] is for lyric-only entry queries: a cache from before
  /// the display columns existed cannot answer them, and asking would only log
  /// a missing-column error. The prefetch rebuild migrates it.
  Future<bool> _hasUsableCache(
    String id, {
    bool requireLyricSchema = false,
  }) async {
    if (_syncedKeys.containsKey(id)) return true;
    final file = await _fileFor(id);
    if (!file.existsSync()) return false;
    Database? probe;
    try {
      probe = sqlite3.open(file.path, mode: OpenMode.readOnly);
      probe.select('SELECT 1 FROM meta LIMIT 1;');
      return !requireLyricSchema || _hasCurrentSchema(probe);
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
    if (inFlight != null) {
      if (_syncingKeys[extension.id] == key) return inFlight;
      // A different source changed while the old content was downloading.
      // Wait for that transfer, then start one for the current package.
      await inFlight;
      if (_syncedKeys[extension.id] == key) return;
    }

    final future = _rebuildCache(extension, key);
    _syncing[extension.id] = future;
    _syncingKeys[extension.id] = key;
    try {
      await future;
      // A concurrent source change may have invalidated the in-flight sync.
      if (_syncedKeys[extension.id] != key) {
        await _rebuildCache(extension, key);
      }
    } finally {
      if (identical(_syncing[extension.id], future)) {
        _syncing.remove(extension.id);
        _syncingKeys.remove(extension.id);
      }
    }
  }

  Future<void> _rebuildCache(InstalledExtension extension, String key) async {
    final file = await _fileFor(extension.id);
    Database? probe;
    String? existingDetail;
    var schemaCurrent = false;
    try {
      if (file.existsSync()) {
        probe = sqlite3.open(file.path, mode: OpenMode.readOnly);
        final rows = probe.select(
          "SELECT k, v FROM meta WHERE k IN ('version','checksum');",
        );
        final meta = {for (final r in rows) r['k'] as String: r['v'] as String};
        schemaCurrent = _hasCurrentSchema(probe);
        if (schemaCurrent && meta['checksum'] == extension.source.checksum) {
          existingDetail = _describe(probe);
          if (meta['version'] != extension.source.version) {
            // Content is unchanged; only the descriptor stamp moved. Write it
            // in place instead of re-downloading a library that already
            // matches.
            probe.close();
            probe = null;
            final db = sqlite3.open(file.path);
            try {
              db.execute(
                "INSERT OR REPLACE INTO meta(k, v) VALUES ('version', ?);",
                [extension.source.version],
              );
            } finally {
              db.close();
            }
          }
          _syncedKeys[extension.id] = key;
          _setStatus(
            extension.id,
            ExtensionSyncStatus(
              state: ExtensionSyncState.ready,
              detail: existingDetail,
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
      // Any reader must be released before the file changes; otherwise later
      // queries keep reading the old inode.
      _connections.remove(extension.id)?.close();

      String? detail;
      var applied = false;
      if (file.existsSync() && schemaCurrent) {
        Database? db;
        try {
          db = sqlite3.open(file.path);
          // Caches built before this index existed would otherwise keep doing
          // full scans for lyricsFor / lyricSongSummaries forever.
          db.execute(
            'CREATE INDEX IF NOT EXISTS lyrics_norm '
            'ON lyrics(title_norm, artist_norm);',
          );
          _applyIncrementally(
            db,
            payload,
            version: extension.source.version,
            checksum: extension.source.checksum,
          );
          detail = _describe(db);
          applied = true;
        } catch (e) {
          // The transaction rolled back, so the previous cache is intact.
          // Fall through to a full rebuild from a temp file.
          Logger.warning(
            'In-place update failed for ${extension.id}, rebuilding: $e',
          );
        } finally {
          db?.close();
        }
      }

      if (!applied) {
        detail = await _buildFreshCache(file, payload, extension);
      }

      _syncedKeys[extension.id] = key;
      _forgetVerses(extension.id);
      _setStatus(
        extension.id,
        ExtensionSyncStatus(state: ExtensionSyncState.ready, detail: detail),
      );
      contentRevision.value++;
    } catch (e) {
      _setStatus(
        extension.id,
        ExtensionSyncStatus(
          state: ExtensionSyncState.failed,
          error: e.toString(),
        ),
      );
      // Keep a usable old cache. A failed update should leave the operator
      // with the songs they already had, not an empty library.
      rethrow;
    }
  }

  /// Builds a complete cache beside the live file and swaps it in. The old
  /// file stays readable if the build fails.
  static Future<String> _buildFreshCache(
    File file,
    ExtensionPayload payload,
    InstalledExtension extension,
  ) async {
    final temp = File('${file.path}.new');
    try {
      if (temp.existsSync()) await temp.delete();
      final db = sqlite3.open(temp.path);
      String detail;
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
      // Remove sidecars belonging to the old file before the swap, otherwise
      // a stale WAL could be replayed into the new database.
      for (final suffix in ['-wal', '-shm']) {
        final sidecar = File('${file.path}$suffix');
        if (sidecar.existsSync()) await sidecar.delete();
      }
      try {
        await temp.rename(file.path);
      } catch (_) {
        // Windows cannot rename over an existing file.
        if (file.existsSync()) await file.delete();
        await temp.rename(file.path);
      }
      return detail;
    } catch (e) {
      try {
        if (temp.existsSync()) await temp.delete();
      } catch (_) {}
      rethrow;
    }
  }

  /// Applies a newer payload to an existing cache in one transaction.
  ///
  /// Unlike a rebuild, untouched songs, lyrics and translations stay where
  /// they are: only added or changed rows are written, and only changed songs
  /// are re-indexed for search. A typical additions-only release therefore
  /// costs the new rows, not the whole library.
  static void _applyIncrementally(
    Database db,
    ExtensionPayload payload, {
    required String version,
    required String checksum,
  }) {
    final tables = db
        .select(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name IN ('songs','songs_fts','lyrics','translations','meta');",
        )
        .map((row) => row['name'] as String)
        .toSet();
    if (tables.length != 5) {
      throw StateError('Cache schema is incomplete');
    }

    db.execute('BEGIN IMMEDIATE;');
    try {
      _applySongs(db, payload);
      _applyLyrics(db, payload);
      _applyTranslations(db, payload);
      db.execute(
        "INSERT OR REPLACE INTO meta(k, v) VALUES ('version', ?), "
        "('checksum', ?);",
        [version, checksum],
      );
      db.execute('COMMIT;');
    } catch (_) {
      try {
        db.execute('ROLLBACK;');
      } catch (_) {}
      rethrow;
    }
  }

  static void _applySongs(Database db, ExtensionPayload payload) {
    final existing = <String, String>{};
    for (final row in db.select(
      'SELECT id, title, artist, key, ccli, category, sections_json '
      'FROM songs;',
    )) {
      existing[row['id'] as String] = _canonical([
        row['title'],
        row['artist'],
        row['key'],
        row['ccli'],
        row['category'],
        row['sections_json'],
      ]);
    }
    final keep = <String>{};
    final insert = db.prepare(
      'INSERT OR REPLACE INTO songs'
      '(id, title, artist, key, ccli, category, sections_json) '
      'VALUES (?, ?, ?, ?, ?, ?, ?);',
    );
    final ftsDelete = db.prepare('DELETE FROM songs_fts WHERE id = ?;');
    final ftsInsert = db.prepare(
      'INSERT INTO songs_fts(id, title, artist, lyrics_text) '
      'VALUES (?, ?, ?, ?);',
    );
    try {
      for (final raw in payload.list('songs')) {
        final song = _songRow(raw);
        if (song == null || !keep.add(song.id)) continue;
        final digest = _canonical([
          song.title,
          song.artist,
          song.key,
          song.ccli,
          song.category,
          song.sectionsJson,
        ]);
        if (existing[song.id] == digest) continue;
        insert.execute([
          song.id,
          song.title,
          song.artist,
          song.key,
          song.ccli,
          song.category,
          song.sectionsJson,
        ]);
        ftsDelete.execute([song.id]);
        ftsInsert.execute([song.id, song.title, song.artist, song.searchText]);
      }
      for (final id in existing.keys) {
        if (keep.contains(id)) continue;
        db.execute('DELETE FROM songs WHERE id = ?;', [id]);
        ftsDelete.execute([id]);
      }
    } finally {
      insert.close();
      ftsDelete.close();
      ftsInsert.close();
    }
  }

  static void _applyLyrics(Database db, ExtensionPayload payload) {
    final existing = <String, String>{};
    final rowIds = <String, List<({int rid, String text})>>{};
    for (final row in db.select(
      'SELECT rowid AS rid, title_norm, artist_norm, text FROM lyrics;',
    )) {
      final key = '${row['title_norm']}\u0001${row['artist_norm']}';
      existing.putIfAbsent(key, () => row['text'] as String);
      rowIds.putIfAbsent(key, () => <({int rid, String text})>[]).add((
        rid: (row['rid'] as num).toInt(),
        text: row['text'] as String,
      ));
    }
    final incoming = _lyricsOf(payload);
    final delete = db.prepare('DELETE FROM lyrics WHERE rowid = ?;');
    final insert = db.prepare(
      'INSERT INTO lyrics(title_norm, artist_norm, title, artist, text) '
      'VALUES (?, ?, ?, ?, ?);',
    );
    try {
      for (final entry in incoming.entries) {
        final lyric = entry.value;
        final rows = rowIds[entry.key] ?? const <({int rid, String text})>[];
        if (existing[entry.key] == lyric.text) {
          // The text is unchanged. Keep exactly one row and drop duplicates
          // that an older cache build may have left behind, so the visible
          // count matches the published content.
          var kept = false;
          for (final row in rows) {
            if (!kept && row.text == lyric.text) {
              kept = true;
              continue;
            }
            delete.execute([row.rid]);
          }
          continue;
        }
        for (final row in rows) {
          delete.execute([row.rid]);
        }
        insert.execute([
          lyric.titleNorm,
          lyric.artistNorm,
          lyric.title,
          lyric.artist,
          lyric.text,
        ]);
      }
      for (final key in existing.keys) {
        if (incoming.containsKey(key)) continue;
        for (final row in rowIds[key] ?? const <({int rid, String text})>[]) {
          delete.execute([row.rid]);
        }
      }
    } finally {
      delete.close();
      insert.close();
    }
  }

  /// When a package carries the same normalized title + artist twice, keep the
  /// longer text: it is the one with the full lyric.
  static Map<
    String,
    ({
      String title,
      String artist,
      String titleNorm,
      String artistNorm,
      String text,
    })
  >
  _lyricsOf(ExtensionPayload payload) {
    final result =
        <
          String,
          ({
            String title,
            String artist,
            String titleNorm,
            String artistNorm,
            String text,
          })
        >{};
    for (final raw in payload.list('lyrics')) {
      final lyric = _lyricRow(raw);
      if (lyric == null) continue;
      final key = '${lyric.titleNorm}\u0001${lyric.artistNorm}';
      final current = result[key];
      if (current == null || lyric.text.length > current.text.length) {
        result[key] = lyric;
      }
    }
    return result;
  }

  static void _applyTranslations(Database db, ExtensionPayload payload) {
    final existing = <String, String>{};
    for (final row in db.select(
      'SELECT id, name, language, verses_json FROM translations;',
    )) {
      existing[row['id'] as String] = _canonical([
        row['name'],
        row['language'],
        row['verses_json'],
      ]);
    }
    final keep = <String>{};
    final insert = db.prepare(
      'INSERT OR REPLACE INTO translations(id, name, language, verses_json) '
      'VALUES (?, ?, ?, ?);',
    );
    try {
      for (final raw in payload.list('translations')) {
        final translation = _translationRow(raw);
        if (translation == null || !keep.add(translation.id)) continue;
        final digest = _canonical([
          translation.name,
          translation.language,
          translation.versesJson,
        ]);
        if (existing[translation.id] == digest) continue;
        insert.execute([
          translation.id,
          translation.name,
          translation.language,
          translation.versesJson,
        ]);
      }
      for (final id in existing.keys) {
        if (keep.contains(id)) continue;
        db.execute('DELETE FROM translations WHERE id = ?;', [id]);
      }
    } finally {
      insert.close();
    }
  }

  static String _canonical(Iterable<Object?> values) =>
      values.map((value) => value?.toString() ?? '\u0000').join('\u0001');

  static ({
    String id,
    String title,
    String artist,
    String key,
    String ccli,
    String category,
    String sectionsJson,
    String searchText,
  })?
  _songRow(Map<String, dynamic> row) {
    final id = (row['id'] as String? ?? '').trim();
    final title = (row['title'] as String? ?? '').trim();
    if (id.isEmpty || title.isEmpty) return null;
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
    final searchableText = sections
        .map((s) => '${s['name']} ${(s['lines'] as List<String>).join(' ')}')
        .join(' ');
    return (
      id: id,
      title: title,
      artist: (row['artist'] as String? ?? '').toString(),
      key: (row['key'] as String? ?? 'C').toString(),
      ccli: (row['ccli'] as String? ?? '').toString(),
      category: (row['category'] as String? ?? 'Hymn').toString(),
      sectionsJson: json.encode(sections),
      searchText: searchableText,
    );
  }

  static ({
    String title,
    String artist,
    String titleNorm,
    String artistNorm,
    String text,
  })?
  _lyricRow(Map<String, dynamic> row) {
    final rawTitle = (row['title'] as String? ?? '').trim();
    final rawArtist = (row['artist'] as String? ?? '').trim();
    final title = normalize(rawTitle);
    final artist = normalize(rawArtist);
    final text = (row['text'] as String? ?? '').trim();
    if (title.isEmpty || text.isEmpty) return null;
    return (
      title: rawTitle,
      artist: rawArtist,
      titleNorm: title,
      artistNorm: artist,
      text: text,
    );
  }

  static ({String id, String name, String language, String versesJson})?
  _translationRow(Map<String, dynamic> row) {
    final id = (row['id'] as String? ?? '').trim();
    final name = (row['name'] as String? ?? '').trim();
    if (id.isEmpty || name.isEmpty) return null;
    return (
      id: id,
      name: name,
      language: (row['language'] as String? ?? 'en').toString(),
      versesJson: json.encode(row['verses'] as List<dynamic>? ?? const []),
    );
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
        title TEXT NOT NULL DEFAULT '',
        artist TEXT NOT NULL DEFAULT '',
        text TEXT NOT NULL
      );
      CREATE INDEX IF NOT EXISTS lyrics_norm
        ON lyrics(title_norm, artist_norm);
      CREATE VIRTUAL TABLE lyrics_fts USING fts5(
        title, artist, text,
        content='lyrics', content_rowid='rowid',
        tokenize='unicode61 remove_diacritics 2'
      );
      CREATE TRIGGER IF NOT EXISTS lyrics_ai AFTER INSERT ON lyrics BEGIN
        INSERT INTO lyrics_fts(rowid, title, artist, text)
        VALUES (new.rowid, new.title, new.artist, new.text);
      END;
      CREATE TRIGGER IF NOT EXISTS lyrics_ad AFTER DELETE ON lyrics BEGIN
        INSERT INTO lyrics_fts(lyrics_fts, rowid, title, artist, text)
        VALUES ('delete', old.rowid, old.title, old.artist, old.text);
      END;
      CREATE TRIGGER IF NOT EXISTS lyrics_au AFTER UPDATE ON lyrics BEGIN
        INSERT INTO lyrics_fts(lyrics_fts, rowid, title, artist, text)
        VALUES ('delete', old.rowid, old.title, old.artist, old.text);
        INSERT INTO lyrics_fts(rowid, title, artist, text)
        VALUES (new.rowid, new.title, new.artist, new.text);
      END;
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
      INSERT INTO lyrics(title_norm, artist_norm, title, artist, text)
      VALUES (?, ?, ?, ?, ?);
    ''');
    final translationStmt = db.prepare('''
      INSERT INTO translations(id, name, language, verses_json)
      VALUES (?, ?, ?, ?);
    ''');
    try {
      db.execute('BEGIN TRANSACTION;');
      final seenSongs = <String>{};
      final seenTranslations = <String>{};
      for (final raw in payload.list('songs')) {
        final song = _songRow(raw);
        if (song == null || !seenSongs.add(song.id)) continue;
        songStmt.execute([
          song.id,
          song.title,
          song.artist,
          song.key,
          song.ccli,
          song.category,
          song.sectionsJson,
        ]);
        ftsStmt.execute([song.id, song.title, song.artist, song.searchText]);
      }
      for (final lyric in _lyricsOf(payload).values) {
        lyricStmt.execute([
          lyric.titleNorm,
          lyric.artistNorm,
          lyric.title,
          lyric.artist,
          lyric.text,
        ]);
      }
      for (final raw in payload.list('translations')) {
        final translation = _translationRow(raw);
        if (translation == null || !seenTranslations.add(translation.id)) {
          continue;
        }
        translationStmt.execute([
          translation.id,
          translation.name,
          translation.language,
          translation.versesJson,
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

  /// Lyrics entries that have no song row of their own, exposed as songs.
  ///
  /// A lyrics-only entry used to be invisible: [lyricsFor] can only fill text
  /// into a song that already exists, so a publisher could add a whole song
  /// (title, artist, full text) and the operator would never see it. These
  /// rows make each such entry selectable; the text is loaded on demand by
  /// [getSong].
  ///
  /// [exclude] carries the app's own library keys (see [lyricKey]): a lyrics
  /// entry that matches a bundled or saved song is text for that song, not a
  /// second copy of it.
  Future<List<SongItem>> lyricSongSummaries(
    Iterable<InstalledExtension> extensions, {
    required Set<String> exclude,
  }) async {
    final result = <SongItem>[];
    for (final extension in extensions) {
      if (!extension.manifest.provides(ExtensionCapability.lyricsProvider)) {
        continue;
      }
      try {
        if (!await _hasUsableCache(extension.id, requireLyricSchema: true)) {
          continue;
        }
        final db = await _connection(extension.id);
        // Lyrics that back a real song row in this extension are that song's
        // text, not a second entry.
        final backed = <String>{
          for (final row in db.select('SELECT title, artist FROM songs;'))
            lyricKey(
              row['title'] as String? ?? '',
              row['artist'] as String? ?? '',
            ),
        };
        final rows = db.select(
          'SELECT title_norm, artist_norm, title, artist FROM lyrics '
          'ORDER BY title COLLATE NOCASE;',
        );
        for (final row in rows) {
          final titleNorm = row['title_norm'] as String;
          final artistNorm = row['artist_norm'] as String;
          final key = '$titleNorm\u0001$artistNorm';
          if (exclude.contains(key) || backed.contains(key)) continue;
          final title = (row['title'] as String? ?? '').trim();
          if (title.isEmpty) continue;
          result.add(
            SongItem(
              id: '${extension.id}:${lyricSongLocalId(titleNorm, artistNorm)}',
              title: title,
              artist: (row['artist'] as String? ?? '').trim(),
              key: 'C',
              ccli: '',
              category: 'Worship',
              sections: const [],
            ),
          );
        }
      } catch (e) {
        Logger.error(
          'Extension lyric library read failed for ${extension.id}: $e',
        );
      }
    }
    return result;
  }

  /// Full text search over lyric-only entries, so a song that exists only as
  /// lyrics still shows up in search.
  Future<List<SongItem>> searchLyricSongs(
    Iterable<InstalledExtension> extensions,
    String query, {
    required Set<String> exclude,
    int limit = 20,
  }) async {
    final ftsQuery = _ftsQuery(query);
    if (ftsQuery.isEmpty) return const [];
    final result = <SongItem>[];
    for (final extension in extensions) {
      if (!extension.manifest.provides(ExtensionCapability.lyricsProvider)) {
        continue;
      }
      try {
        if (!await _hasUsableCache(extension.id, requireLyricSchema: true)) {
          continue;
        }
        final rows = (await _connection(extension.id)).select(
          'SELECT l.title_norm, l.artist_norm, l.title, l.artist '
          'FROM lyrics_fts JOIN lyrics l ON l.rowid = lyrics_fts.rowid '
          'WHERE lyrics_fts MATCH ? ORDER BY bm25(lyrics_fts) LIMIT ?;',
          [ftsQuery, limit],
        );
        for (final row in rows) {
          final titleNorm = row['title_norm'] as String;
          final artistNorm = row['artist_norm'] as String;
          final key = '$titleNorm\u0001$artistNorm';
          if (exclude.contains(key)) continue;
          final title = (row['title'] as String? ?? '').trim();
          if (title.isEmpty) continue;
          result.add(
            SongItem(
              id: '${extension.id}:${lyricSongLocalId(titleNorm, artistNorm)}',
              title: title,
              artist: (row['artist'] as String? ?? '').trim(),
              key: 'C',
              ccli: '',
              category: 'Worship',
              sections: const [],
            ),
          );
        }
      } catch (e) {
        Logger.error('Extension lyric search failed for ${extension.id}: $e');
      }
    }
    return result;
  }

  /// Text of every lyrics entry that matches [query], including entries that
  /// fill a bundled song rather than stand alone.
  ///
  /// The app's bundled catalog is metadata-only, so its own search cannot see
  /// a lyric phrase like "when peace like a river". This returns the matched
  /// text with its title/artist; the caller maps it back to the song it
  /// already owns. Results are capped and de-duplicated across extensions.
  Future<List<({String title, String artist, String text})>> searchLyricText(
    Iterable<InstalledExtension> extensions,
    String query, {
    int limit = 40,
  }) async {
    final ftsQuery = _ftsQuery(query);
    if (ftsQuery.isEmpty) return const [];
    final result = <({String title, String artist, String text})>[];
    final seen = <String>{};
    for (final extension in extensions) {
      if (!extension.manifest.provides(ExtensionCapability.lyricsProvider)) {
        continue;
      }
      try {
        if (!await _hasUsableCache(extension.id, requireLyricSchema: true)) {
          continue;
        }
        final rows = (await _connection(extension.id)).select(
          'SELECT l.title, l.artist, l.text '
          'FROM lyrics_fts JOIN lyrics l ON l.rowid = lyrics_fts.rowid '
          'WHERE lyrics_fts MATCH ? ORDER BY bm25(lyrics_fts) LIMIT ?;',
          [ftsQuery, limit],
        );
        for (final row in rows) {
          final title = (row['title'] as String? ?? '').trim();
          final artist = (row['artist'] as String? ?? '').trim();
          final text = (row['text'] as String? ?? '').trim();
          if (title.isEmpty || text.isEmpty) continue;
          if (!seen.add(lyricKey(title, artist))) continue;
          result.add((title: title, artist: artist, text: text));
        }
      } catch (e) {
        Logger.error(
          'Extension lyric text search failed for ${extension.id}: $e',
        );
      }
      if (result.length >= limit) break;
    }
    return result.length > limit ? result.sublist(0, limit) : result;
  }

  /// Key shared by the app library and a lyrics entry. The same fold is used
  /// when the cache is built, so comparisons stay exact.
  static String lyricKey(String title, String artist) =>
      '${normalize(title)}\u0001${normalize(artist)}';

  static const String _lyricSongPrefix = 'ly:';

  /// Stable id for a lyric-only song. Base64 keeps the normalized pair safe
  /// inside a song id that the schedule and editor persist.
  static String lyricSongLocalId(String titleNorm, String artistNorm) =>
      '$_lyricSongPrefix${base64Url.encode(utf8.encode('$titleNorm\u0001$artistNorm'))}';

  static ({String title, String artist})? parseLyricSongLocalId(String id) {
    if (!id.startsWith(_lyricSongPrefix)) return null;
    try {
      final decoded = utf8.decode(
        base64Url.decode(id.substring(_lyricSongPrefix.length)),
      );
      final parts = decoded.split('\u0001');
      if (parts.length != 2) return null;
      return (title: parts[0], artist: parts[1]);
    } catch (_) {
      return null;
    }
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
        if (!await _hasUsableCache(extension.id)) continue;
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

  /// FTS query for an extension cache.
  ///
  /// The ranker folds apostrophes out of the query ("I'm" -> "im"), while
  /// SQLite's tokenizer splits the stored title on apostrophes ("i", "m").
  /// Without the second spelling an exact search for "Thank God I'm Free"
  /// or "Can't Help But Praise" never reaches the extension row.
  static String _ftsQuery(String query) {
    final direct = SongSearchRanker.prepareQuery(query).ftsTokens.trim();
    if (!query.contains("'") && !query.contains('\u2019')) return direct;
    final spaced = query.replaceAll(RegExp(r"['\u2019]"), ' ');
    final split = SongSearchRanker.prepareQuery(spaced).ftsTokens.trim();
    if (split.isEmpty) return direct;
    if (direct.isEmpty) return split;
    return '($direct) OR ($split)';
  }

  Future<List<SongItem>> search(
    Iterable<InstalledExtension> extensions,
    String query, {
    int limit = 40,
  }) async {
    final prep = SongSearchRanker.prepareQuery(query);
    var tokens = _ftsQuery(query);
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
        // A cache that is one revision behind still answers from its old
        // rows while the update downloads.
        if (!await _hasUsableCache(extension.id)) continue;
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
      final db = await _connection(extension.id);
      final lyricKeyParts = parseLyricSongLocalId(localId);
      if (lyricKeyParts != null) {
        final rows = db.select(
          'SELECT title, artist, text FROM lyrics '
          'WHERE title_norm = ? AND artist_norm = ? LIMIT 1;',
          [lyricKeyParts.title, lyricKeyParts.artist],
        );
        if (rows.isEmpty) return null;
        final row = rows.first;
        return SongItem(
          id: '${extension.id}:$localId',
          title: (row['title'] as String? ?? '').trim(),
          artist: (row['artist'] as String? ?? '').trim(),
          key: 'C',
          ccli: '',
          category: 'Worship',
          sections: parseLyricsIntoSections(row['text'] as String? ?? ''),
        );
      }
      final rows = db.select(
        'SELECT id, title, artist, key, ccli, category, sections_json '
        'FROM songs WHERE id = ? LIMIT 1;',
        [localId],
      );
      if (rows.isEmpty) return null;
      final row = rows.first;
      final title = row['title'] as String;
      final artist = row['artist'] as String? ?? '';
      var sections = _sections(row['sections_json'] as String? ?? '[]');
      if (sections.isEmpty) {
        // A song row may carry only metadata while its text lives in a
        // matching lyrics entry. Never open a blank lyric view for it.
        final lyricRows = db.select(
          'SELECT text FROM lyrics '
          'WHERE title_norm = ? AND artist_norm = ? LIMIT 1;',
          [normalize(title), normalize(artist)],
        );
        if (lyricRows.isNotEmpty) {
          sections = parseLyricsIntoSections(
            lyricRows.first['text'] as String? ?? '',
          );
        }
      }
      return SongItem(
        id: '${extension.id}:${row['id'] as String}',
        title: title,
        artist: artist,
        key: row['key'] as String? ?? 'C',
        ccli: row['ccli'] as String? ?? '',
        category: row['category'] as String? ?? 'Hymn',
        sections: sections,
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
        if (!await _hasUsableCache(extension.id)) continue;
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
      if (!await _hasUsableCache(extension.id)) return result;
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
        _rememberVerses(key, all);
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
