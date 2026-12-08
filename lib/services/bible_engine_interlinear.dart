import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import 'app_assets.dart';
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
      // Join the lexicon tables here instead of looking each word up later:
      // the transliteration is the part of an original-language word an
      // operator can actually read at projection distance, and it belongs in
      // the same interlinear payload as the Hebrew/Greek lemma.
      final ResultSet rows = _db!.select(
        'SELECT i.position, i.original, i.strongs, i.english, i.definition, '
        'i.parsing, COALESCE(h.transliteration, g.transliteration, \'\') '
        'AS transliteration '
        'FROM interlinear_words i '
        'LEFT JOIN strongs_hebrew h ON i.strongs = h.strongs_id '
        'AND i.strongs LIKE \'H%\' '
        'LEFT JOIN strongs_greek g ON i.strongs = g.strongs_id '
        'AND i.strongs LIKE \'G%\' '
        'WHERE i.book_name = ? AND i.chapter = ? AND i.verse = ? '
        'ORDER BY i.position ASC',
        [bookName, chapter, verse],
      );

      final results = rows
          .map(
            (row) => InterlinearWord(
              position: row['position'] as int,
              original: row['original'] as String,
              transliteration: (row['transliteration'] as String?) ?? '',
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

  // ── Concordance (cross-verse word study) ────────────────────────────────

  /// All unique Strong's numbers appearing in a verse.
  static Future<List<String>> getVerseStrongsNumbers(
    String bookName,
    int chapter,
    int verse,
  ) async {
    await _ensureDb();
    if (_db == null) return const [];

    try {
      final ResultSet rows = _db!.select(
        'SELECT DISTINCT strongs FROM interlinear_words '
        'WHERE book_name = ? AND chapter = ? AND verse = ? '
        'ORDER BY position ASC',
        [bookName, chapter, verse],
      );
      return rows.map((row) => row['strongs'] as String).toList();
    } catch (e) {
      Logger.error(
        'Verse Strong\'s numbers error ($bookName $chapter:$verse): $e',
      );
      return const [];
    }
  }

  /// Number of distinct verses a Strong's word appears in.
  static Future<int> countVersesByStrongs(String strongsId) async {
    await _ensureDb();
    if (_db == null) return 0;

    try {
      final rows = _db!.select(
        'SELECT COUNT(DISTINCT book_name || chapter || verse) AS n '
        'FROM interlinear_words WHERE strongs = ?',
        [strongsId.toUpperCase()],
      );
      return (rows.first['n'] as int?) ?? 0;
    } catch (e) {
      Logger.error('Strong\'s count error ($strongsId): $e');
      return 0;
    }
  }

  /// References (e.g. "Genesis 1:1") where a Strong's word appears, in KJV
  /// canonical book order. The interlinear rows were inserted book-by-book
  /// alphabetically, so canonical order is applied post-query from
  /// [kBibleBooks] (66 names, cheap map lookup per row).
  static Future<List<String>> searchByStrongs(
    String strongsId, {
    int limit = 50,
  }) async {
    await _ensureDb();
    if (_db == null) return const [];

    try {
      final ResultSet rows = _db!.select(
        'SELECT book_name, chapter, verse FROM interlinear_words '
        'WHERE strongs = ? '
        'GROUP BY book_name, chapter, verse',
        [strongsId.toUpperCase()],
      );

      final bookOrder = {for (final book in kBibleBooks) book.name: book.index};
      final refs = rows
          .map(
            (row) => (
              book: row['book_name'] as String,
              chapter: row['chapter'] as int,
              verse: row['verse'] as int,
            ),
          )
          .toList();
      refs.sort((a, b) {
        final byBook = (bookOrder[a.book] ?? 99) - (bookOrder[b.book] ?? 99);
        if (byBook != 0) return byBook;
        final byChapter = a.chapter - b.chapter;
        if (byChapter != 0) return byChapter;
        return a.verse - b.verse;
      });

      return refs
          .take(limit)
          .map((r) => '${r.book} ${r.chapter}:${r.verse}')
          .toList();
    } catch (e) {
      Logger.error('Strong\'s concordance error ($strongsId): $e');
      return const [];
    }
  }

  // ── Definition search (FTS5) ────────────────────────────────────────────

  /// Escapes a raw query into a safe FTS5 MATCH expression: each term becomes
  /// a quoted prefix phrase ("term*"), so user punctuation can never break
  /// the MATCH grammar.
  static String _ftsMatchExpression(String query) {
    final terms = query
        .replaceAll(RegExp(r'["\^(){}:*\s]+'), ' ')
        .trim()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .take(4);
    if (terms.isEmpty) return '""';
    return terms.map((t) => '"$t"*').join(' AND ');
  }

  /// FTS search across Greek/Hebrew lexicon definitions — "which words does
  /// the KJV render as 'love'". Returns matching [StrongsEntry]s.
  static Future<List<StrongsEntry>> searchDefinitions(
    String query, {
    String? language, // 'greek' | 'hebrew' | null (both)
    int limit = 20,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    await _ensureDb();
    if (_db == null) return const [];

    final lang = language?.toLowerCase();
    // The FTS table prefixes mirror the lexicon table names
    // (`strongs_hebrew`/`strongs_greek` → `strongs_hebrew_fts`/…).
    final tables = (lang == 'greek' || lang == 'hebrew')
        ? ['strongs_$lang']
        : const ['strongs_hebrew', 'strongs_greek'];

    final results = <StrongsEntry>[];
    for (final table in tables) {
      try {
        // Greek has no pronunciation column (Hebrew-only), so the select
        // list is built per table.
        final isHebrew = table == 'strongs_hebrew';
        final ResultSet rows = _db!.select(
          'SELECT s.strongs_id, s.lemma, s.transliteration, '
          '${isHebrew ? 's.pronunciation, ' : ''}'
          's.strongs_def, s.kjv_def, s.derivation '
          'FROM ${table}_fts f JOIN $table s ON s.strongs_id = f.strongs_id '
          'WHERE ${table}_fts MATCH ? '
          'ORDER BY rank '
          'LIMIT ?',
          [_ftsMatchExpression(trimmed), limit],
        );
        for (final row in rows) {
          results.add(
            StrongsEntry(
              id: row['strongs_id'] as String,
              lemma: row['lemma'] as String,
              transliteration: (row['transliteration'] as String?) ?? '',
              pronunciation: row['pronunciation'] as String?,
              strongsDef: (row['strongs_def'] as String?) ?? '',
              kjvDef: (row['kjv_def'] as String?) ?? '',
              derivation: (row['derivation'] as String?) ?? '',
            ),
          );
        }
      } catch (e) {
        Logger.error(
          'Strong\'s definition search error ($table, "$query"): $e',
        );
      }
    }
    return results;
  }

  // ── Cleanup ────────────────────────────────────────────────────────────

  static void dispose() {
    _db?.close();
    _db = null;
    _strongsCache.clear();
    _verseCache.clear();
  }
}
