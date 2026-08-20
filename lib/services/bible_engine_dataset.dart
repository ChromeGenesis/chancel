part of 'bible_engine.dart';

/// Owns loading, indexing, and verse/chapter retrieval for the offline
/// translation datasets (KJV, NIV, BSB, … plus the network fallback) using SQLite.
class _BibleDataset {
  static Database? _db;
  static bool _isDbInitializing = false;
  static final Map<String, List<dynamic>> _cachedDatasets = {};
  static final Map<String, List<IndexedVerse>> _indexedByTranslation = {};
  static final Map<String, Map<String, List<int>>> _invertedIndexes = {};
  /// Precomputed root → list-of-word-keys mapping for fast prefix lookups.
  /// Built once during [_ensureIndexed] so [_postingsFor] never scans the
  /// full inverted index for root-prefix fallback.
  static final Map<String, Map<String, List<String>>> _rootPrefixMaps = {};
  static final Map<String, String> _verseTextCache = {};
  static final Map<String, List<VerseItem>> _chapterCache = {};

  // Guards against concurrent loads of the same translation.
  static final Map<String, Future<List<dynamic>?>> _loadingFutures = {};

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

  static const int _kDbVersion = 2;
  static const String _kDbVersionKey = 'bible_db_version';

  static Future<void> _initDatabase() async {
    if (_db != null || _isDbInitializing) return;
    _isDbInitializing = true;
    try {
      final docDir = await getApplicationSupportDirectory();
      final dbFile = File('${docDir.path}/bible_translations.db');
      final prefs = await SharedPreferences.getInstance();
      final currentVersion = prefs.getInt(_kDbVersionKey) ?? 0;

      if (!dbFile.existsSync() || currentVersion < _kDbVersion) {
        final assetByteData = await rootBundle.load(AppAssets.bibleTranslationsDb);
        final bytes = assetByteData.buffer.asUint8List(
          assetByteData.offsetInBytes,
          assetByteData.lengthInBytes,
        );
        await dbFile.writeAsBytes(bytes, flush: true);
        await prefs.setInt(_kDbVersionKey, _kDbVersion);
      }

      _db = sqlite3.open(dbFile.path);
      _db!.execute('PRAGMA journal_mode = WAL;');
      _db!.execute('PRAGMA synchronous = NORMAL;');
      // Warm up FTS5 root pages into OS cache
      _db!.select('SELECT rowid FROM verses_fts LIMIT 1;');
    } catch (e) {
      Logger.error('Failed to open bible_translations.db: $e');
    } finally {
      _isDbInitializing = false;
    }
  }

  static Future<List<dynamic>?> loadBibleDataset([
    String translation = 'KJV',
  ]) async {
    await _initDatabase();
    final code = translation.toUpperCase();
    if (_cachedDatasets.containsKey(code)) return _cachedDatasets[code];

    if (_loadingFutures.containsKey(code)) return _loadingFutures[code]!;

    final future = _loadDatasetInternal(code);
    _loadingFutures[code] = future;
    final result = await future;
    _loadingFutures.remove(code);
    return result;
  }

  static Future<List<dynamic>?> _loadDatasetInternal(String code) async {
    // If SQLite is available, we don't need the legacy 4MB JSON in heap RAM
    if (_db != null) return [];

    final assetPath = AppAssets.bibleTranslationJson(code);
    try {
      final jsonStr = await rootBundle.loadString(assetPath);
      final data = json.decode(jsonStr) as List<dynamic>;
      _cachedDatasets[code] = data;
      return data;
    } catch (e) {
      if (code != 'KJV') return loadBibleDataset('KJV');
      Logger.error('Error loading offline bible dataset ($assetPath): $e');
    }
    return null;
  }

  /// Lazily builds or loads full-text search index for a translation.
  static List<IndexedVerse> _ensureIndexed(String code) {
    if (_indexedByTranslation.containsKey(code)) {
      return _indexedByTranslation[code]!;
    }

    if (_db != null) {
      try {
        final ResultSet rows = _db!.select(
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
          for (final word in iv.words) {
            (inverted[word] ??= []).add(idx);
          }
        }
        _indexedByTranslation[code] = list;
        _invertedIndexes[code] = inverted;
        _rootPrefixMaps[code] = _buildRootPrefixMap(inverted);
        return list;
      } catch (e) {
        Logger.error('Error indexing translation from SQLite ($code): $e');
      }
    }

    final data = _cachedDatasets[code];
    if (data == null) return [];

    final List<IndexedVerse> list = [];
    final Map<String, List<int>> inverted = {};

    for (final book in BibleEngine.books) {
      if (book.index >= data.length) continue;
      final bookData = data[book.index];
      final chapters = bookData['chapters'] as List<dynamic>?;
      if (chapters == null) continue;

      for (int cIdx = 0; cIdx < chapters.length; cIdx++) {
        final chapterVerses = chapters[cIdx] as List<dynamic>?;
        if (chapterVerses == null) continue;

        for (int vIdx = 0; vIdx < chapterVerses.length; vIdx++) {
          final raw = chapterVerses[vIdx].toString();
          final clean = BibleEngine.cleanVerseText(raw);
          final idx = list.length;
          final iv = IndexedVerse(
            reference: '${book.name} ${cIdx + 1}:${vIdx + 1}',
            book: book.name,
            bookIndex: book.index,
            chapter: cIdx + 1,
            verse: vIdx + 1,
            text: clean,
            lowerText: clean.toLowerCase(),
          );
          list.add(iv);

          // Build inverted index: each word → list of verse indices
          for (final word in iv.words) {
            (inverted[word] ??= []).add(idx);
          }
        }
      }
    }
    _indexedByTranslation[code] = list;
    _invertedIndexes[code] = inverted;
    _rootPrefixMaps[code] = _buildRootPrefixMap(inverted);
    return list;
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

    // 2. Check offline legacy datasets if DB not ready
    final bible = await loadBibleDataset(code);
    if (bible != null && bookMeta.index < bible.length) {
      final bookData = bible[bookMeta.index];
      final chapters = bookData['chapters'] as List<dynamic>?;
      if (chapters != null && parsed.chapter - 1 < chapters.length) {
        final chapterVerses = chapters[parsed.chapter - 1] as List<dynamic>?;
        if (chapterVerses != null) {
          final vStart = parsed.verseStart - 1;
          final vEnd = parsed.verseEnd != null ? parsed.verseEnd! - 1 : vStart;
          final List<String> verses = [];

          for (int i = vStart; i <= vEnd && i < chapterVerses.length; i++) {
            final raw = chapterVerses[i].toString();
            final clean = BibleEngine.cleanVerseText(raw);
            verses.add(parsed.verseEnd != null ? '${i + 1}. $clean' : clean);
          }

          if (verses.isNotEmpty) {
            final result = verses.join(' ');
            _verseTextCache[cacheKey] = result;
            _trimCache(_verseTextCache, _maxVerseTextCacheEntries);
            return result;
          }
        }
      } else if (chapters != null && parsed.chapter - 1 >= chapters.length) {
        return reference;
      }
    }

    // 3. Fallback network API for other translations
    try {
      final encoded = Uri.encodeComponent(reference);
      final trans = code.toLowerCase();
      final res = await http.get(
        Uri.parse('https://bible-api.com/$encoded?translation=$trans'),
      );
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

    // 1. Direct SQLite Lookup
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
        Logger.error('SQLite getChapterVerses error ($code, $bookName $chapterNum): $e');
      }
    }

    // 2. Legacy offline fallback
    final bible = await loadBibleDataset(code);
    if (bible != null && bookMeta.index < bible.length) {
      final bookData = bible[bookMeta.index];
      final chapters = bookData['chapters'] as List<dynamic>?;
      if (chapters != null && chapterNum - 1 < chapters.length) {
        final chapterVerses = chapters[chapterNum - 1] as List<dynamic>?;
        if (chapterVerses != null) {
          final res = List.generate(chapterVerses.length, (idx) {
            final raw = chapterVerses[idx].toString();
            return VerseItem(
              reference: '${bookMeta.name} $chapterNum:${idx + 1}',
              book: bookMeta.name,
              chapter: chapterNum,
              verse: idx + 1,
              text: BibleEngine.cleanVerseText(raw),
              translation: code,
            );
          });
          _chapterCache[cacheKey] = res;
          _trimCache(_chapterCache, _maxChapterCacheEntries);
          return res;
        }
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
    final nextVerseNum = parsed.verseStart + 1;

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
