import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../constants/app_assets.dart';
import '../models/models.dart';
import 'logger.dart';

/// Word-by-word interlinear Bible study service backed by `bible_strongs.db`.
///
/// Provides three categories of queries:
/// - Verse interlinear (word-by-word Hebrew/Greek breakdown)
/// - Strong's lexicon lookup (full concordance entry)
/// - Definition search (FTS5 across all Strong's entries)
class BibleInterlinear {
  BibleInterlinear._();

  static Database? _db;
  static bool _isDbInitializing = false;

  /// Bumped when `assets/data/bible_strongs.db` changes. Written to a
  /// side-car stamp file after a successful copy so warm launches never
  /// load the ~83 MB bundled asset again.
  static const int _kBibleStrongsDbVersion = 1;

  // ── In-memory caches ───────────────────────────────────────────────────
  static final Map<String, StrongsEntry> _strongsCache = {};
  static final Map<String, List<InterlinearWord>> _verseCache = {};
  static const int _maxVerseCache = 250;

  /// Insertion-order eviction (like [_maxVerseCache]): a full kjv_def lexicon
  /// entry is large, so an unbounded Strong's cache retained every entry for
  /// the whole session.
  static const int _maxStrongsCache = 250;

  // ── Database lifecycle (mirrors _BibleDataset._initDatabase) ────────────

  static Future<void> _ensureDb() async {
    if (_db != null || _isDbInitializing) return;
    _isDbInitializing = true;
    try {
      final docDir = await getApplicationSupportDirectory();
      final dbFile = File('${docDir.path}/bible_strongs.db');
      final stampFile = File('${dbFile.path}.stamp');

      // Fast path: a stamp written by a previous launch proves the local copy
      // came from the current asset version, so the ~83 MB bundled asset is
      // never loaded on warm launches (it used to be loaded on every first
      // Strong's use just to compare file sizes).
      bool needsCopy = !dbFile.existsSync();
      if (!needsCopy) {
        try {
          needsCopy =
              int.parse(stampFile.readAsStringSync().trim()) !=
              _kBibleStrongsDbVersion;
        } catch (_) {
          needsCopy = true;
        }
      }

      if (needsCopy) {
        final assetByteData = await rootBundle.load(AppAssets.bibleStrongsDb);
        final bytes = assetByteData.buffer.asUint8List(
          assetByteData.offsetInBytes,
          assetByteData.lengthInBytes,
        );
        await dbFile.writeAsBytes(bytes, flush: true);
      }

      void writeStamp() {
        try {
          stampFile.writeAsStringSync('$_kBibleStrongsDbVersion', flush: true);
        } catch (_) {}
      }

      try {
        _db = sqlite3.open(dbFile.path);
        _db!.execute('PRAGMA journal_mode = WAL;');
        _db!.execute('PRAGMA synchronous = NORMAL;');
        if (needsCopy) writeStamp();
      } catch (openErr) {
        Logger.error(
          'Corrupted bible_strongs.db detected, restoring: $openErr',
        );
        final assetByteData = await rootBundle.load(AppAssets.bibleStrongsDb);
        final bytes = assetByteData.buffer.asUint8List(
          assetByteData.offsetInBytes,
          assetByteData.lengthInBytes,
        );
        await dbFile.writeAsBytes(bytes, flush: true);
        _db = sqlite3.open(dbFile.path);
        _db!.execute('PRAGMA journal_mode = WAL;');
        _db!.execute('PRAGMA synchronous = NORMAL;');
        writeStamp();
      }
    } catch (e) {
      Logger.error('Failed to open bible_strongs.db: $e');
    } finally {
      _isDbInitializing = false;
    }
  }

  // ── Verse Interlinear ──────────────────────────────────────────────────

  /// Returns word-by-word interlinear data for a single verse.
  static Future<List<InterlinearWord>> getVerseInterlinear(
    String bookName,
    int chapter,
    int verse,
  ) async {
    final cacheKey = '$bookName|$chapter|$verse';
    if (_verseCache.containsKey(cacheKey)) {
      return _verseCache[cacheKey]!;
    }

    await _ensureDb();
    if (_db == null) return const [];

    try {
      final ResultSet rows = _db!.select(
        'SELECT position, original, strongs, english, definition, parsing '
        'FROM interlinear_words '
        'WHERE book_name = ? AND chapter = ? AND verse = ? '
        'ORDER BY position ASC',
        [bookName, chapter, verse],
      );

      final results = rows
          .map(
            (row) => InterlinearWord(
              position: row['position'] as int,
              original: row['original'] as String,
              strongs: row['strongs'] as String,
              english: row['english'] as String,
              definition: (row['definition'] as String?) ?? '',
              parsing: (row['parsing'] as String?) ?? '',
            ),
          )
          .toList();

      _verseCache[cacheKey] = results;
      if (_verseCache.length > _maxVerseCache) {
        final oldest = _verseCache.keys.first;
        _verseCache.remove(oldest);
      }
      return results;
    } catch (e) {
      Logger.error('Interlinear query error ($bookName $chapter:$verse): $e');
      return const [];
    }
  }

  /// Looks up a full Strong's lexicon entry by ID (e.g. "G2316", "H430").
  static Future<StrongsEntry?> lookupStrongs(String strongsId) async {
    final cacheKey = strongsId.toUpperCase();
    if (_strongsCache.containsKey(cacheKey)) {
      return _strongsCache[cacheKey];
    }

    await _ensureDb();
    if (_db == null) return null;

    try {
      final id = cacheKey;
      final isHebrew = id.startsWith('H');
      final table = isHebrew ? 'strongs_hebrew' : 'strongs_greek';

      final ResultSet rows = _db!.select(
        'SELECT * FROM $table WHERE strongs_id = ?',
        [id],
      );

      if (rows.isEmpty) return null;

      final row = rows.first;
      final entry = StrongsEntry(
        id: row['strongs_id'] as String,
        lemma: row['lemma'] as String,
        transliteration: (row['transliteration'] as String?) ?? '',
        pronunciation: row['pronunciation'] as String?,
        strongsDef: (row['strongs_def'] as String?) ?? '',
        kjvDef: (row['kjv_def'] as String?) ?? '',
        derivation: (row['derivation'] as String?) ?? '',
      );

      _strongsCache[cacheKey] = entry;
      if (_strongsCache.length > _maxStrongsCache) {
        final oldest = _strongsCache.keys.first;
        _strongsCache.remove(oldest);
      }
      return entry;
    } catch (e) {
      Logger.error('Strong\'s lookup error ($strongsId): $e');
      return null;
    }
  }

  // ── Cleanup ────────────────────────────────────────────────────────────

  static void dispose() {
    _db?.close();
    _db = null;
    _strongsCache.clear();
    _verseCache.clear();
  }
}
