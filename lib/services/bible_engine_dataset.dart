part of 'bible_engine.dart';

/// Bump whenever assets/data/bible_translations.db is regenerated so existing
/// installs re-copy the bundled database. Without a bump, launches keep the
/// existing local copy — which is what keeps startup fast (no ~98 MB asset
/// decompression on every launch).
const int _kBibleTranslationsDbVersion = 2;

/// Owns loading, indexing, and verse/chapter retrieval for the offline
/// translation datasets (KJV, NIV, BSB, … plus the network fallback) using SQLite.
class _BibleDataset {
  static Database? _db;
  static String? _dbPath;
  static bool _isDbInitializing = false;
  static final Map<String, List<IndexedVerse>> _indexedByTranslation = {};
  static final Map<String, Map<String, List<int>>> _invertedIndexes = {};

  /// Precomputed root → list-of-word-keys mapping for fast prefix lookups.
  /// Built once during [_ensureIndexed] so [_postingsFor] never scans the
  /// full inverted index for root-prefix fallback.
  static final Map<String, Map<String, List<String>>> _rootPrefixMaps = {};
  static final Map<String, String> _verseTextCache = {};
  static final Map<String, List<VerseItem>> _chapterCache = {};

  /// Search indexes are large (~31k verses + ~620k postings per translation).
  /// Keep the active one plus KJV (speech detection) and evict the rest, or a
  /// session that visits several translations retains tens of MB each.
  static const int _maxIndexedTranslations = 2;
  static final List<String> _indexOrder = [];

  static void _rememberIndex(String code) {
    _indexOrder.remove(code);
    _indexOrder.add(code);
    while (_indexOrder.length > _maxIndexedTranslations) {
      // Never evict KJV: speech detection relies on it and rebuilding it
      // mid-service is the exact 1–2.5 s stall the prewarm exists to avoid.
      final evictAt = _indexOrder.indexWhere((c) => c != 'KJV' && c != code);
      if (evictAt == -1) return;
      final evicted = _indexOrder.removeAt(evictAt);
      _indexedByTranslation.remove(evicted);
      _invertedIndexes.remove(evicted);
      _rootPrefixMaps.remove(evicted);
    }
  }

  static void clearTranslationCaches() {
    _verseTextCache.clear();
    _chapterCache.clear();
    _indexedByTranslation.clear();
    _invertedIndexes.clear();
    _rootPrefixMaps.clear();
    _indexOrder.clear();
    _BibleSearch.clearSearchCache();
  }

  // Caches stay bounded
  static const int _maxVerseTextCacheEntries = 800;
  static const int _maxChapterCacheEntries = 120;

  static void _trimCache<K, V>(Map<K, V> cache, int maxEntries) {
    if (cache.length <= maxEntries) return;
    final overflow = cache.length - maxEntries;
    final keys = cache.keys.take(overflow).toList();
    for (final k in keys) {
      cache.remove(k);
    }
  }

  static Future<void> _initDatabase() async {
    if (_db != null || _isDbInitializing) return;
    _isDbInitializing = true;
    try {
      final docDir = await getApplicationSupportDirectory();
      final dbFile = File('${docDir.path}/bible_translations.db');
      final stampFile = File('${dbFile.path}.stamp');

      // Fast path: a stamp written by a previous launch proves the local copy
      // came from the current asset version, so the ~98 MB bundled asset is
      // never loaded or compared on warm launches.
      bool needsCopy = AssetDbBootstrap.needsCopy(
        dbFile,
        stampFile,
        _kBibleTranslationsDbVersion,
      );

      if (needsCopy) {
        await AssetDbBootstrap.copyAsset(AppAssets.bibleTranslationsDb, dbFile);
      }

      try {
        _db = sqlite3.open(dbFile.path);
        _dbPath = dbFile.path;
        _db!.execute('PRAGMA journal_mode = WAL;');
        _db!.execute('PRAGMA synchronous = NORMAL;');
        // Warm up FTS5 root pages into OS cache
        _db!.select('SELECT rowid FROM verses_fts LIMIT 1;');
        if (needsCopy)
          AssetDbBootstrap.writeStamp(stampFile, _kBibleTranslationsDbVersion);
      } catch (openErr) {
        Logger.error('Corrupted bible database detected, restoring: $openErr');
        await AssetDbBootstrap.copyAsset(AppAssets.bibleTranslationsDb, dbFile);
        _db = sqlite3.open(dbFile.path);
        _dbPath = dbFile.path;
        _db!.execute('PRAGMA journal_mode = WAL;');
        _db!.execute('PRAGMA synchronous = NORMAL;');
        AssetDbBootstrap.writeStamp(stampFile, _kBibleTranslationsDbVersion);
      }

      // Initialize persistent background search worker isolate
      unawaited(_BibleSearchWorker.init(dbFile.path));
    } catch (e) {
      Logger.error('Failed to open bible_translations.db: $e');
    } finally {
      _isDbInitializing = false;
    }
  }

  static Future<void> loadBibleDataset([String translation = 'KJV']) async {
    await _initDatabase();
  }

  /// Pre-builds the inverted index for [code] in a background isolate so the
  /// first spoken-content detection or ranked search doesn't pay the
  /// ~31k-verse index build on the UI isolate mid-service. Called from
  /// [BibleEngine.preWarmTranslations] while the app is still initializing.
  static Future<void> preWarmIndex(String code) async {
    if (_indexedByTranslation.containsKey(code)) return;
    final dbPath = _dbPath;
    if (dbPath == null) return;
    try {
      final result = await Isolate.run(
        () => _buildIndexInIsolate(dbPath, code),
      );
      if (!_indexedByTranslation.containsKey(code)) {
        _indexedByTranslation[code] = result.$1;
        _invertedIndexes[code] = result.$2;
        _rootPrefixMaps[code] = result.$3;
      }
      _rememberIndex(code);
    } catch (e) {
      Logger.error('Background index build failed ($code): $e');
    }
  }

  /// Builds the [code] inverted index off the UI isolate. Opens its own
  /// read-only connection to [dbPath]; returns (verses, inverted index,
  /// root-prefix map).
  static (List<IndexedVerse>, Map<String, List<int>>, Map<String, List<String>>)
  _buildIndexInIsolate(String dbPath, String code) {
    final db = sqlite3.open(dbPath);
    try {
      final ResultSet rows = db.select(
        'SELECT v.id, v.book_name, v.book_index, v.chapter, v.verse, tv.text '
        'FROM verses v '
        'JOIN translation_verses tv ON tv.verse_id = v.id AND tv.translation = ? '
        'ORDER BY v.id ASC',
        [code],
      );
      final List<IndexedVerse> list = [];
      final Map<String, List<int>> inverted = {};

      for (final row in rows) {
        final bookName = row['book_name'] as String;
        final bookIdx = row['book_index'] as int;
        final ch = row['chapter'] as int;
        final v = row['verse'] as int;
        final raw = row['text'] as String;
        final clean = BibleEngine.cleanVerseText(raw);
        final idx = list.length;
        final iv = IndexedVerse(
          reference: '$bookName $ch:$v',
          book: bookName,
          bookIndex: bookIdx,
          chapter: ch,
          verse: v,
          text: clean,
          lowerText: clean.toLowerCase(),
        );
        list.add(iv);
        // Tokenize into a local: the set feeds the posting lists and is then
        // dropped instead of being retained on every IndexedVerse.
        for (final word in IndexedVerse.tokenize(iv.lowerText)) {
          (inverted[word] ??= []).add(idx);
        }
      }
      return (list, inverted, _buildRootPrefixMap(inverted));
    } finally {
      db.close();
    }
  }

  /// Lazily builds or loads the full-text search index for a translation.
  ///
  /// The build ALWAYS runs in a background isolate via [preWarmIndex] — when
  /// the prewarm hadn't finished (or failed) this used to fall back to
  /// building all ~31k verses + ~620k postings synchronously on the calling
  /// (UI) isolate, freezing the app 0.5–2 s. Awaiting the isolate result
  /// keeps the worst case off the UI thread; returns [] if the build fails.
  static Future<List<IndexedVerse>> _ensureIndexed(String code) async {
    final existing = _indexedByTranslation[code];
    if (existing != null) return existing;

    await preWarmIndex(code);
    return _indexedByTranslation[code] ?? const [];
  }

  /// Returns the set of verse indices containing a given word or its common biblical stems.
  static List<int> _postingsFor(String code, String word) {
    final inverted = _invertedIndexes[code];
    if (inverted == null) return const [];

    final Set<int> merged = {};
    void addKey(String key) {
      final list = inverted[key];
      if (list != null) merged.addAll(list);
    }

    // Direct match
    addKey(word);

    // Stemming & morphological expansion
    for (final stem in _expandBiblicalStems(word)) {
      addKey(stem);
    }

    // Root-prefix fallback: the index stores inflected forms, so map the
    // query word's root onto every form sharing it — "persecute" →
    // persecuted/persecutest/persecuteth/persecuting, "christians" →
    // christian. (Only relevant when the exact form isn't in the index.)
    final root = _stripInflections(word);
    if (root.length >= 4) {
      final prefixMap = _rootPrefixMaps[code];
      if (prefixMap != null) {
        // O(1) lookup: find all index words that share the same stripped root
        final matchingKeys = prefixMap[root];
        if (matchingKeys != null) {
          for (final key in matchingKeys) {
            addKey(key);
          }
        }
      } else {
        // Fallback: scan if prefix map not built yet
        for (final key in inverted.keys) {
          if (_stripInflections(key).startsWith(root)) {
            addKey(key);
          }
        }
      }
    }
    return merged.toList();
  }

  /// Strips one common English/biblical inflection suffix from [w] to find
  /// its root ("persecuting"/"persecuted"/"persecutest" → "persecut").
  static String _stripInflections(String w) {
    const suffixes = ['ing', 'ed', 'eth', 'est', 'ies', 'es', 's', 'e', 'y'];
    for (final suffix in suffixes) {
      if (w.length > suffix.length + 2 && w.endsWith(suffix)) {
        return w.substring(0, w.length - suffix.length);
      }
    }
    return w;
  }

  /// Builds a root → word-keys map from the inverted index for O(1) prefix
  /// lookups. Each index word is stripped to its root and bucketed.
  static Map<String, List<String>> _buildRootPrefixMap(
    Map<String, List<int>> inverted,
  ) {
    final map = <String, List<String>>{};
    for (final key in inverted.keys) {
      final root = _stripInflections(key);
      (map[root] ??= []).add(key);
    }
    return map;
  }

  static List<String> _expandBiblicalStems(String word) {
    final stems = <String>{};
    final w = word.toLowerCase();

    // Morphological rules
    if (w.endsWith('ed')) {
      stems.add(w.substring(0, w.length - 2)); // cried -> cri (root cry)
      stems.add('${w.substring(0, w.length - 2)}e'); // loved -> love
      if (w.endsWith('ied')) {
        stems.add('${w.substring(0, w.length - 3)}y'); // cried -> cry
      }
    }
    if (w.endsWith('ing')) {
      stems.add(w.substring(0, w.length - 3)); // walking -> walk
      stems.add('${w.substring(0, w.length - 3)}e'); // making -> make
    }
    if (w.endsWith('eth') || w.endsWith('est')) {
      stems.add(
        w.substring(0, w.length - 3),
      ); // weepeth -> weep, walketh -> walk
    }
    if (w.endsWith('s') && !w.endsWith('ss')) {
      stems.add(w.substring(0, w.length - 1)); // tears -> tear, cries -> cry
      if (w.endsWith('ies')) {
        stems.add('${w.substring(0, w.length - 3)}y'); // cries -> cry
      }
    }
    if (w.endsWith('y')) {
      stems.add('${w.substring(0, w.length - 1)}ied'); // cry -> cried
      stems.add('${w.substring(0, w.length - 1)}ies'); // cry -> cries
      stems.add('${w.substring(0, w.length - 1)}ing'); // cry -> crying
    }

    // Common Biblical synonym roots
    if (w == 'cried' ||
        w == 'cry' ||
        w == 'crying' ||
        w == 'weep' ||
        w == 'wept' ||
        w == 'weeping' ||
        w == 'tears') {
      stems.addAll([
        'wept',
        'weep',
        'weepeth',
        'weeping',
        'cried',
        'cry',
        'tears',
        'bitterness',
        'sorrowful',
      ]);
    }
    if (w == 'walked' || w == 'walk' || w == 'walking' || w == 'walketh') {
      stems.addAll(['walk', 'walked', 'walking', 'walketh']);
    }
    if (w == 'loved' || w == 'love' || w == 'loving' || w == 'loveth') {
      stems.addAll(['love', 'loved', 'loveth', 'charity']);
    }
    if (w == 'afraid' || w == 'fear' || w == 'scared' || w == 'terrified') {
      stems.addAll(['fear', 'afraid', 'feareth', 'dread']);
    }
    // Divine titles & names interchangeability
    if (w == 'god' ||
        w == 'lord' ||
        w == 'gods' ||
        w == 'jehovah' ||
        w == 'yahweh' ||
        w == 'almighty') {
      stems.addAll(['god', 'lord', 'jehovah', 'almighty', 'godhead']);
    }
    if (w == 'jesus' ||
        w == 'christ' ||
        w == 'messiah' ||
        w == 'savior' ||
        w == 'saviour') {
      stems.addAll(['jesus', 'christ', 'messiah', 'savior', 'saviour', 'lord']);
    }
    if (w == 'holy' || w == 'spirit' || w == 'ghost') {
      stems.addAll(['holy', 'spirit', 'ghost']);
    }

    return stems.toList();
  }

  static Future<String> getVerseText(
    String reference, {
    String translation = 'KJV',
  }) async {
    final code = translation.toUpperCase();
    final cacheKey = '${reference}_$code';
    if (_verseTextCache.containsKey(cacheKey)) {
      return _verseTextCache[cacheKey]!;
    }

    final parsed = BibleEngine.parseReferenceString(reference);
    if (parsed == null) return reference;

    final bookMeta = parsed.bookMeta;

    // 1. Direct SQLite Lookup
    await _initDatabase();
    if (_db != null) {
      try {
        final vStart = parsed.verseStart;
        final vEnd = parsed.verseEnd ?? vStart;

        final ResultSet rows = _db!.select(
          'SELECT v.verse, tv.text '
          'FROM verses v '
          'JOIN translation_verses tv ON tv.verse_id = v.id AND tv.translation = ? '
          'WHERE (v.book_name = ? OR v.book_index = ?) AND v.chapter = ? AND v.verse >= ? AND v.verse <= ? '
          'ORDER BY v.verse ASC',
          [code, bookMeta.name, bookMeta.index, parsed.chapter, vStart, vEnd],
        );

        if (rows.isNotEmpty) {
          final List<String> verses = [];
          for (final row in rows) {
            final vNum = row['verse'] as int;
            final clean = BibleEngine.cleanVerseText(row['text'] as String);
            verses.add(parsed.verseEnd != null ? '$vNum. $clean' : clean);
          }
          final result = verses.join(' ');
          _verseTextCache[cacheKey] = result;
          _trimCache(_verseTextCache, _maxVerseTextCacheEntries);
          return result;
        }
      } catch (e) {
        Logger.error('SQLite getVerseText error ($code, $reference): $e');
      }
    }

    // 2. Extension translations, cached on disk and loaded on demand.
    if (ExtensionService.instance.hasTranslation(code)) {
      final extensionVerses = await ExtensionService.instance
          .versesForReference(
            code,
            book: bookMeta.index,
            chapter: parsed.chapter,
            verseStart: parsed.verseStart,
            verseEnd: parsed.verseEnd,
          );
      if (extensionVerses.isNotEmpty) {
        final result = extensionVerses
            .map(
              (v) => parsed.verseEnd != null
                  ? '${v.verse}. ${BibleEngine.cleanVerseText(v.text)}'
                  : BibleEngine.cleanVerseText(v.text),
            )
            .join(' ');
        _verseTextCache[cacheKey] = result;
        _trimCache(_verseTextCache, _maxVerseTextCacheEntries);
        return result;
      }
    }

    // 3. Fallback network API for other translations
    try {
      final encoded = Uri.encodeComponent(parsed.reference);
      final trans = Uri.encodeComponent(code.toLowerCase());
      final res = await http
          .get(Uri.parse('https://bible-api.com/$encoded?translation=$trans'))
          .timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        final jsonMap = json.decode(res.body);
        if (jsonMap['text'] != null) {
          final clean = BibleEngine.cleanVerseText(
            jsonMap['text'].toString().replaceAll('\n', ' '),
          );
          _verseTextCache[cacheKey] = clean;
          _trimCache(_verseTextCache, _maxVerseTextCacheEntries);
          return clean;
        }
      }
    } catch (e) {
      Logger.error('Bible API error: $e');
    }

    return reference;
  }

  static Future<List<VerseItem>> getChapterVerses(
    String bookName,
    int chapterNum, {
    String translation = 'KJV',
  }) async {
    final code = translation.toUpperCase();
    final cacheKey = '${bookName}_${chapterNum}_$code';
    if (_chapterCache.containsKey(cacheKey)) {
      return _chapterCache[cacheKey]!;
    }

    final bookMeta = BibleEngine.findBook(bookName);
    if (bookMeta == null) return [];

    // Direct SQLite Lookup
    await _initDatabase();
    if (_db != null) {
      try {
        final ResultSet rows = _db!.select(
          'SELECT v.verse, tv.text '
          'FROM verses v '
          'JOIN translation_verses tv ON tv.verse_id = v.id AND tv.translation = ? '
          'WHERE (v.book_name = ? OR v.book_index = ?) AND v.chapter = ? '
          'ORDER BY v.verse ASC',
          [code, bookMeta.name, bookMeta.index, chapterNum],
        );

        if (rows.isNotEmpty) {
          final res = rows.map((row) {
            final vNum = row['verse'] as int;
            final raw = row['text'] as String;
            return VerseItem(
              reference: '${bookMeta.name} $chapterNum:$vNum',
              book: bookMeta.name,
              chapter: chapterNum,
              verse: vNum,
              text: BibleEngine.cleanVerseText(raw),
              translation: code,
            );
          }).toList();

          _chapterCache[cacheKey] = res;
          _trimCache(_chapterCache, _maxChapterCacheEntries);
          return res;
        }
      } catch (e) {
        Logger.error(
          'SQLite getChapterVerses error ($code, $bookName $chapterNum): $e',
        );
      }
    }

    if (ExtensionService.instance.hasTranslation(code)) {
      final extensionVerses = await ExtensionService.instance
          .versesForReference(code, book: bookMeta.index, chapter: chapterNum);
      final res = extensionVerses
          .map(
            (v) => VerseItem(
              reference: '${bookMeta.name} $chapterNum:${v.verse}',
              book: bookMeta.name,
              chapter: chapterNum,
              verse: v.verse,
              text: BibleEngine.cleanVerseText(v.text),
              translation: code,
            ),
          )
          .toList();
      if (res.isNotEmpty) {
        _chapterCache[cacheKey] = res;
        _trimCache(_chapterCache, _maxChapterCacheEntries);
        return res;
      }
    }
    return [];
  }

  static Future<VerseItem?> getNextVerse(
    String currentRef, {
    String translation = 'KJV',
  }) async {
    final parsed = BibleEngine.parseReferenceString(currentRef);
    if (parsed == null) return null;

    final chapterVerses = await getChapterVerses(
      parsed.book,
      parsed.chapter,
      translation: translation,
    );
    final nextVerseNum = (parsed.verseEnd ?? parsed.verseStart) + 1;

    if (nextVerseNum <= chapterVerses.length) {
      return chapterVerses[nextVerseNum - 1];
    } else if (parsed.chapter < parsed.bookMeta.chapters) {
      final nextChVerses = await getChapterVerses(
        parsed.book,
        parsed.chapter + 1,
        translation: translation,
      );
      if (nextChVerses.isNotEmpty) {
        return nextChVerses.first;
      }
    }
    return null;
  }

  static Future<VerseItem?> getPrevVerse(
    String currentRef, {
    String translation = 'KJV',
  }) async {
    final parsed = BibleEngine.parseReferenceString(currentRef);
    if (parsed == null) return null;

    if (parsed.verseStart > 1) {
      final chapterVerses = await getChapterVerses(
        parsed.book,
        parsed.chapter,
        translation: translation,
      );
      final prevVerseNum = parsed.verseStart - 1;
      if (prevVerseNum - 1 < chapterVerses.length) {
        return chapterVerses[prevVerseNum - 1];
      }
    } else if (parsed.chapter > 1) {
      final prevChVerses = await getChapterVerses(
        parsed.book,
        parsed.chapter - 1,
        translation: translation,
      );
      if (prevChVerses.isNotEmpty) {
        return prevChVerses.last;
      }
    }
    return null;
  }
}
