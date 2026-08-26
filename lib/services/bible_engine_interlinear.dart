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

  // ── In-memory caches ───────────────────────────────────────────────────
  static final Map<String, StrongsEntry> _strongsCache = {};
  static final Map<String, List<InterlinearWord>> _verseCache = {};
  static const int _maxVerseCache = 250;

  // ── Database lifecycle (mirrors _BibleDataset._initDatabase) ────────────

  static Future<void> _ensureDb() async {
    if (_db != null || _isDbInitializing) return;
    _isDbInitializing = true;
    try {
      final docDir = await getApplicationSupportDirectory();
      final dbFile = File('${docDir.path}/bible_strongs.db');
      final assetByteData = await rootBundle.load(AppAssets.bibleStrongsDb);
      final bytes = assetByteData.buffer.asUint8List(
        assetByteData.offsetInBytes,
        assetByteData.lengthInBytes,
      );

      if (!dbFile.existsSync() || dbFile.lengthSync() != bytes.lengthInBytes) {
        await dbFile.writeAsBytes(bytes, flush: true);
      }

      try {
        _db = sqlite3.open(dbFile.path);
        _db!.execute('PRAGMA journal_mode = WAL;');
        _db!.execute('PRAGMA synchronous = NORMAL;');
      } catch (openErr) {
        Logger.error(
          'Corrupted bible_strongs.db detected, restoring: $openErr',
        );
        await dbFile.writeAsBytes(bytes, flush: true);
        _db = sqlite3.open(dbFile.path);
        _db!.execute('PRAGMA journal_mode = WAL;');
        _db!.execute('PRAGMA synchronous = NORMAL;');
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
      Logger.error(
        'Interlinear query error ($bookName $chapter:$verse): $e',
      );
      return const [];
    }
  }

  /// Returns all unique Strong's numbers appearing in a verse.
  static Future<List<String>> getVerseStrongsNumbers(
    String bookName,
    int chapter,
    int verse,
  ) async {
    final words = await getVerseInterlinear(bookName, chapter, verse);
    return words.map((w) => w.strongs).toSet().toList();
  }

  // ── Strong's Lexicon Lookup ────────────────────────────────────────────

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
      return entry;
    } catch (e) {
      Logger.error('Strong\'s lookup error ($strongsId): $e');
      return null;
    }
  }

  // ── Cross-Verse Search by Strong's Number ──────────────────────────────

  /// Finds all verses where a given Strong's word appears.
  static Future<List<({String reference, String text})>> searchByStrongs(
    String strongsId, {
    int limit = 50,
  }) async {
    await _ensureDb();
    if (_db == null) return const [];

    try {
      final id = strongsId.toUpperCase();
      final ResultSet rows = _db!.select(
        'SELECT DISTINCT book_name, chapter, verse '
        'FROM interlinear_words '
        'WHERE strongs = ? '
        'ORDER BY book_name, chapter, verse '
        'LIMIT ?',
        [id, limit],
      );

      // Load the text for each verse from the translations DB.
      // We reuse the existing BibleEngine for this, but to avoid circular
      // imports we just store reference strings — the caller can fetch text.
      return rows
          .map(
            (row) => (
              reference:
                  '${row['book_name']} ${row['chapter']}:${row['verse']}',
              text: '', // caller loads text via BibleEngine if needed
            ),
          )
          .toList();
    } catch (e) {
      Logger.error('Strong\'s search error ($strongsId): $e');
      return const [];
    }
  }

  // ── FTS Definition Search ──────────────────────────────────────────────

  /// Searches across Strong's definitions using FTS5.
  ///
  /// Set [language] to `'hebrew'` or `'greek'` to restrict results,
  /// or leave null to search both.
  static Future<List<StrongsEntry>> searchDefinitions(
    String query, {
    String? language,
    int limit = 20,
  }) async {
    await _ensureDb();
    if (_db == null) return const [];

    try {
      final results = <StrongsEntry>[];

      // Search Greek FTS
      if (language == null || language == 'greek') {
        final ResultSet greekRows = _db!.select(
          'SELECT fts.strongs_id '
          'FROM strongs_greek_fts fts '
          'WHERE strongs_greek_fts MATCH ? '
          'ORDER BY rank '
          'LIMIT ?',
          [query, limit],
        );
        for (final row in greekRows) {
          final entry = await lookupStrongs(row['strongs_id'] as String);
          if (entry != null) results.add(entry);
        }
      }

      // Search Hebrew FTS
      if (language == null || language == 'hebrew') {
        final remaining = limit - results.length;
        if (remaining > 0) {
          final ResultSet hebrewRows = _db!.select(
            'SELECT fts.strongs_id '
            'FROM strongs_hebrew_fts fts '
            'WHERE strongs_hebrew_fts MATCH ? '
            'ORDER BY rank '
            'LIMIT ?',
            [query, remaining],
          );
          for (final row in hebrewRows) {
            final entry = await lookupStrongs(row['strongs_id'] as String);
            if (entry != null) results.add(entry);
          }
        }
      }

      return results;
    } catch (e) {
      Logger.error('Definition search error ($query): $e');
      return const [];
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
