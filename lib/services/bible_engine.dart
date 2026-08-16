import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:onnxruntime/onnxruntime.dart';
import '../constants/app_assets.dart';
import '../models/models.dart';
import 'bible_models.dart';
import 'bible_speech_parser.dart';

export 'bible_models.dart';
export 'bible_speech_parser.dart';

class BibleEngine {
  static List<BibleBookMeta> get books => kBibleBooks;

  static final Map<String, List<dynamic>> _cachedDatasets = {};
  static final Map<String, List<IndexedVerse>> _indexedByTranslation = {};
  static final Map<String, Map<String, List<int>>> _invertedIndexes = {};
  static final Map<String, String> _verseTextCache = {};
  static final Map<String, List<VerseItem>> _chapterCache = {};
  static Map<String, List<String>>? _topicIndex;

  // Semantic Vector Search Runtime
  static OrtSession? _ortSession;
  static Map<String, int>? _vocab;
  static Float32List? _verseVectorsFloat32;
  static List<String>? _verseRefs;
  static bool _isVectorEngineLoaded = false;
  static bool _isLoadingVectors = false;

  static Future<void> ensureVectorEngineLoaded() async {
    if (_isVectorEngineLoaded || _isLoadingVectors) return;
    _isLoadingVectors = true;
    try {
      // 1. Init ONNX Runtime environment
      OrtEnv.instance.init();

      // 2. Load Model Session
      final rawModel = await rootBundle.load(AppAssets.onnxModel);
      final sessionOptions = OrtSessionOptions();
      _ortSession = OrtSession.fromBuffer(
        rawModel.buffer.asUint8List(),
        sessionOptions,
      );

      // 3. Load Vocab
      final vocabStr = await rootBundle.loadString(AppAssets.onnxVocab);
      final lines = vocabStr.split('\n');
      _vocab = {};
      for (int i = 0; i < lines.length; i++) {
        final line = lines[i].trim();
        if (line.isNotEmpty) _vocab![line] = i;
      }

      // 4. Load Verse Reference Index
      final refsStr = await rootBundle.loadString(AppAssets.bibleRefsJson);
      final List<dynamic> refsRaw = json.decode(refsStr);
      _verseRefs = refsRaw.map((e) => e.toString()).toList();

      // 5. Load Binary Vectors (float16 to float32 expansion)
      final vectorBytes = await rootBundle.load(AppAssets.bibleVectorsBin);
      final byteData = vectorBytes.buffer.asByteData(vectorBytes.offsetInBytes, vectorBytes.lengthInBytes);
      final totalElements = vectorBytes.lengthInBytes ~/ 2;
      final f32 = Float32List(totalElements);

      for (int i = 0; i < totalElements; i++) {
        final uint16 = byteData.getUint16(i * 2, Endian.little);
        f32[i] = _halfToFloat(uint16);
      }
      _verseVectorsFloat32 = f32;
      _isVectorEngineLoaded = true;
    } catch (e) {
      debugPrint('Vector Engine loading info/fallback: $e');
    } finally {
      _isLoadingVectors = false;
    }
  }

  /// Converts IEEE 754 half-precision float (16-bit) to 32-bit float
  static double _halfToFloat(int h) {
    final s = (h >> 15) & 0x0001;
    final e = (h >> 10) & 0x001f;
    final f = h & 0x03ff;

    if (e == 0) {
      if (f == 0) {
        return s == 1 ? -0.0 : 0.0;
      }
      return (s == 1 ? -1.0 : 1.0) * math.pow(2, -14) * (f / 1024.0);
    } else if (e == 31) {
      return f == 0
          ? (s == 1 ? double.negativeInfinity : double.infinity)
          : double.nan;
    }
    return (s == 1 ? -1.0 : 1.0) * math.pow(2, e - 15) * (1.0 + f / 1024.0);
  }

  /// Runs on-device embedding inference for a query and returns top matching
  /// verse references together with their cosine similarity scores.
  static Future<List<({String reference, double score})>> searchSemanticVectors(
    String query, {
    int topK = 5,
    double minScore = 0.45,
  }) async {
    await ensureVectorEngineLoaded();
    if (!_isVectorEngineLoaded || _ortSession == null || _vocab == null || _verseVectorsFloat32 == null || _verseRefs == null) {
      return [];
    }

    try {
      // 1. Tokenize query
      const maxLen = 64;
      final clean = query.toLowerCase().replaceAll(RegExp(r'[\p{P}]+', unicode: true), ' ').trim();
      final words = clean.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      final tokens = ['[CLS]'];
      for (final w in words) {
        tokens.add(_vocab!.containsKey(w) ? w : '[UNK]');
      }
      tokens.add('[SEP]');

      final inputIds = Int64List(maxLen);
      final attentionMask = Int64List(maxLen);
      final tokenTypeIds = Int64List(maxLen);

      for (int i = 0; i < maxLen; i++) {
        if (i < tokens.length) {
          inputIds[i] = _vocab![tokens[i]] ?? 100;
          attentionMask[i] = 1;
        } else {
          inputIds[i] = 0;
          attentionMask[i] = 0;
        }
        tokenTypeIds[i] = 0;
      }

      // 2. Execute ONNX inference
      final inputOrt = OrtValueTensor.createTensorWithDataList(inputIds, [1, maxLen]);
      final maskOrt = OrtValueTensor.createTensorWithDataList(attentionMask, [1, maxLen]);
      final typeOrt = OrtValueTensor.createTensorWithDataList(tokenTypeIds, [1, maxLen]);
      final runOptions = OrtRunOptions();

      final outputs = _ortSession!.run(runOptions, {
        'input_ids': inputOrt,
        'attention_mask': maskOrt,
        'token_type_ids': typeOrt,
      });

      inputOrt.release();
      maskOrt.release();
      typeOrt.release();
      runOptions.release();

      if (outputs.isEmpty) return [];

      final tensor = outputs[0]?.value as List<dynamic>?;
      if (tensor == null) return [];

      // 3. Mean Pooling over non-padded tokens
      const dim = 384;
      final qVec = Float32List(dim);
      int validTokenCount = 0;

      for (int t = 0; t < maxLen && t < tokens.length; t++) {
        validTokenCount++;
        final tokenEmbeds = tensor[0][t] as List<dynamic>;
        for (int d = 0; d < dim; d++) {
          qVec[d] += (tokenEmbeds[d] as num).toDouble();
        }
      }

      if (validTokenCount > 0) {
        for (int d = 0; d < dim; d++) {
          qVec[d] /= validTokenCount;
        }
      }

      // L2 Normalize
      double normSq = 0.0;
      for (int d = 0; d < dim; d++) {
        normSq += qVec[d] * qVec[d];
      }
      final norm = math.sqrt(normSq);
      if (norm > 0) {
        for (int d = 0; d < dim; d++) {
          qVec[d] /= norm;
        }
      }

      // 4. Dot Product Against Precomputed 31,102 Verses
      final totalVerses = _verseRefs!.length;
      final scores = <({int index, double score})>[];

      for (int i = 0; i < totalVerses; i++) {
        final offset = i * dim;
        double dot = 0.0;
        for (int d = 0; d < dim; d++) {
          dot += _verseVectorsFloat32![offset + d] * qVec[d];
        }
        if (dot >= minScore) {
          scores.add((index: i, score: dot));
        }
      }

      scores.sort((a, b) => b.score.compareTo(a.score));
      return scores
          .take(topK)
          .map((s) => (reference: _verseRefs![s.index], score: s.score))
          .toList();
    } catch (e) {
      debugPrint('Semantic vector search runtime error: $e');
      return [];
    }
  }

  static Future<void> _ensureTopicsLoaded() async {
    if (_topicIndex != null) return;
    try {
      final jsonStr = await rootBundle.loadString(AppAssets.bibleTopicsJson);
      final Map<String, dynamic> raw = json.decode(jsonStr);
      _topicIndex = raw.map((k, v) => MapEntry(k.toLowerCase(), List<String>.from(v as List)));
    } catch (e) {
      _topicIndex = {};
    }
  }

  static List<String> _findTopicVerses(String query) {
    if (_topicIndex == null || _topicIndex!.isEmpty) return [];
    final clean = query.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    final List<String> results = [];

    // Exact topic match
    if (_topicIndex!.containsKey(clean)) {
      results.addAll(_topicIndex![clean]!);
    } else {
      // Partial topic match (e.g. "walked on water" matches "walk on water")
      final queryWords = clean.split(' ').where((w) => !_kStopWords.contains(w) && w.length > 2).toList();
      for (final entry in _topicIndex!.entries) {
        final topicWords = entry.key.split(' ');
        if (queryWords.isNotEmpty && queryWords.every((qw) => topicWords.any((tw) => tw.startsWith(qw) || qw.startsWith(tw)))) {
          results.addAll(entry.value);
        }
      }
    }
    return results;
  }

  static const List<String> offlineTranslations = [
    'NLT',
    'NIV',
    'KJV',
    'NKJV',
    'AMP',
    'MSG',
    'BSB',
    'ASV',
  ];

  static BibleBookMeta? findBook(String? nameOrAlias) =>
      BibleSpeechParser.findBook(nameOrAlias);
  static ParsedReference? parseReferenceString(String? refStr) =>
      BibleSpeechParser.parseReferenceString(refStr);
  static List<DetectedCitation> detectBibleReferences(
    String? rawText, {
    BibleTestamentFilter testament = BibleTestamentFilter.all,
  }) => BibleSpeechParser.detectBibleReferences(rawText, testament: testament);
  static List<DetectedCitation> detectBibleReferencesFromWindow(
    List<String> recentSegments, {
    BibleTestamentFilter testament = BibleTestamentFilter.all,
  }) => BibleSpeechParser.detectBibleReferencesFromWindow(
    recentSegments,
    testament: testament,
  );
  static String normalizeSpokenWords(String text) =>
      BibleSpeechParser.normalizeSpokenWords(text);

  /// Pre-warms only the active [priority] translation and KJV (for speech matching).
  /// Other translations are loaded on-demand in <15ms with zero CPU spike.
  static void preWarmTranslations({String priority = 'KJV'}) {
    final code = priority.toUpperCase();
    loadBibleDataset(code);
    if (code != 'KJV') {
      loadBibleDataset('KJV');
    }
  }

  // Guards against concurrent loads of the same translation.
  static final Map<String, Future<List<dynamic>?>> _loadingFutures = {};

  static Future<List<dynamic>?> loadBibleDataset([
    String translation = 'KJV',
  ]) async {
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
    final assetPath = AppAssets.bibleTranslationJson(code);
    try {
      final jsonStr = await rootBundle.loadString(assetPath);
      final data = json.decode(jsonStr) as List<dynamic>;
      _cachedDatasets[code] = data;
      return data;
    } catch (e) {
      if (code != 'KJV') return loadBibleDataset('KJV');
      debugPrint('Error loading offline bible dataset ($assetPath): $e');
    }
    return null;
  }

  /// Lazily builds full-text search index for a translation only when needed.
  static List<IndexedVerse> _ensureIndexed(String code) {
    if (_indexedByTranslation.containsKey(code)) {
      return _indexedByTranslation[code]!;
    }
    final data = _cachedDatasets[code];
    if (data == null) return [];

    final List<IndexedVerse> list = [];
    final Map<String, List<int>> inverted = {};

    for (final book in books) {
      if (book.index >= data.length) continue;
      final bookData = data[book.index];
      final chapters = bookData['chapters'] as List<dynamic>?;
      if (chapters == null) continue;

      for (int cIdx = 0; cIdx < chapters.length; cIdx++) {
        final chapterVerses = chapters[cIdx] as List<dynamic>?;
        if (chapterVerses == null) continue;

        for (int vIdx = 0; vIdx < chapterVerses.length; vIdx++) {
          final raw = chapterVerses[vIdx].toString();
          final clean = cleanVerseText(raw);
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
    return list;
  }

  /// Returns the set of verse indices containing a given word or its common biblical stems.
  static List<int> _postingsFor(String code, String word) {
    final inverted = _invertedIndexes[code];
    if (inverted == null) return const [];
    
    // Direct match
    final direct = inverted[word];
    if (direct != null && direct.isNotEmpty) return direct;

    // Stemming & morphological expansion
    final candidates = _expandBiblicalStems(word);
    final Set<int> merged = {};
    for (final stem in candidates) {
      final list = inverted[stem];
      if (list != null) {
        merged.addAll(list);
      }
    }
    return merged.toList();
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
      stems.add(w.substring(0, w.length - 3)); // weepeth -> weep, walketh -> walk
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
    if (w == 'cried' || w == 'cry' || w == 'crying' || w == 'weep' || w == 'wept' || w == 'weeping' || w == 'tears') {
      stems.addAll(['wept', 'weep', 'weepeth', 'weeping', 'cried', 'cry', 'tears', 'bitterness', 'sorrowful']);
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
    if (w == 'heal' || w == 'healed' || w == 'healing' || w == 'cure' || w == 'cured') {
      stems.addAll(['heal', 'healed', 'healeth', 'whole', 'cured']);
    }

    return stems.toList();
  }

  static String cleanVerseText(String? raw) {
    if (raw == null) return '';
    return raw
        .replaceAll(RegExp(r'\{[^{}]*:[^{}]*\}'), '')
        .replaceAll(
          RegExp(
            r'\{\s*(?:Heb|Gr|that is|or|i\.e\.|meaning)\b[^{}]*\}',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAllMapped(RegExp(r'\{([^{}]+)\}'), (m) => m.group(1) ?? '')
        .replaceAll(RegExp(r'[{}]'), '')
        .replaceAll(RegExp(r'\s+([.,;:!?])'), r'\1')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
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

    final parsed = parseReferenceString(reference);
    if (parsed == null) return reference;

    final bookMeta = parsed.bookMeta;

    // 1. Check offline datasets (KJV, NIV, BSB, ASV, etc.)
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
            final clean = cleanVerseText(raw);
            verses.add(parsed.verseEnd != null ? '${i + 1}. $clean' : clean);
          }

          if (verses.isNotEmpty) {
            final result = verses.join(' ');
            _verseTextCache[cacheKey] = result;
            return result;
          }
        }
      }
    }

    // 2. Fallback network API for other translations
    try {
      final encoded = Uri.encodeComponent(reference);
      final trans = code.toLowerCase();
      final res = await http.get(
        Uri.parse('https://bible-api.com/$encoded?translation=$trans'),
      );
      if (res.statusCode == 200) {
        final jsonMap = json.decode(res.body);
        if (jsonMap['text'] != null) {
          final clean = cleanVerseText(
            jsonMap['text'].toString().replaceAll('\n', ' '),
          );
          _verseTextCache[cacheKey] = clean;
          return clean;
        }
      }
    } catch (e) {
      debugPrint('Bible API error: $e');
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

    final bookMeta = findBook(bookName);
    if (bookMeta == null) return [];

    final bible = await loadBibleDataset(code);
    if (_chapterCache.containsKey(cacheKey)) {
      return _chapterCache[cacheKey]!;
    }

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
              text: cleanVerseText(raw),
              translation: code,
            );
          });
          _chapterCache[cacheKey] = res;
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
    final parsed = parseReferenceString(currentRef);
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
    final parsed = parseReferenceString(currentRef);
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

  // Words too common to meaningfully narrow a verse search.
  static const _kStopWords = {
    'a', 'an', 'the', 'and', 'or', 'but', 'of', 'in', 'on', 'at', 'to',
    'for', 'with', 'is', 'it', 'he', 'she', 'his', 'her', 'its', 'be',
    'was', 'are', 'were', 'have', 'has', 'had', 'not', 'that', 'this',
    'as', 'by', 'from', 'so', 'do', 'did', 'you', 'me', 'my', 'we',
    'our', 'us', 'they', 'them', 'their', 'i', 'am', 'up', 'out',
    'all', 'will', 'shall', 'may', 'can', 'no', 'if', 'then', 'who',
    'what', 'which', 'how', 'when', 'there', 'said', 'unto', 'ye', 'thy',
    'thee', 'thou', 'upon',
  };

  /// Searches verse *content* against the spoken [recentSegments].
  ///
  /// Uses the inverted index for O(postings) candidate narrowing instead of
  /// scanning all ~31k verses. Only the small candidate set gets scored.
  static Future<List<DetectedCitation>> detectBibleReferencesFromContent(
    List<String> recentSegments, {
    String translation = 'KJV',
    BibleTestamentFilter testament = BibleTestamentFilter.all,
    int minKeywords = 2,
    int minPhraseLength = 8,
  }) async {
    if (recentSegments.isEmpty) return [];

    final code = translation.toUpperCase();
    await loadBibleDataset(code);
    final indexedVerses = _ensureIndexed(code);
    if (indexedVerses.isEmpty) return [];

    // ── Current utterance unit (never the whole rolling window) ──────────
    // Deepgram splits at silence boundaries, not sentence boundaries, so a
    // single quote/reference can arrive across 2–3 consecutive lines. We only
    // pull in the immediately preceding line(s) when the latest line looks
    // like a continuation; a self-contained line is its own unit and is never
    // blended with older talk from a different topic/conversation.
    final unit = _buildUtteranceUnit(recentSegments);

    // Candidate phrases, run through the deterministic misrecognition
    // corrections so every tier — semantic, topic, keyword — searches on the
    // intended words, not the misheard ones. (Previously these corrections
    // only reached the keyword tier.)
    final candidatePhrases = <String>[];
    void addPhrase(String raw) {
      final corrected = BibleSpeechParser.correctMisrecognitions(raw.trim());
      if (corrected.isNotEmpty && !candidatePhrases.contains(corrected)) {
        candidatePhrases.add(corrected);
      }
    }

    addPhrase(unit.last); // latest line alone
    if (unit.length >= 2) {
      // Adjacent pair, then the full merged continuation.
      addPhrase('${unit[unit.length - 2]} ${unit.last}');
      addPhrase(unit.join(' '));
    }

    final now = DateTime.now();
    final timeStr = now.toLocal().toString().substring(11, 19);

    // Map reference -> best scored citation
    final Map<String, ({DetectedCitation citation, double score})> candidateMatches = {};

    void addMatch(String ref, String phrase, double score) {
      final parsed = parseReferenceString(ref);
      if (parsed == null || !testament.matchesBookIndex(parsed.bookMeta.index)) {
        return;
      }
      final existing = candidateMatches[ref];
      if (existing == null || score > existing.score) {
        candidateMatches[ref] = (
          citation: DetectedCitation(
            id: '${ref}_${now.millisecondsSinceEpoch}',
            reference: ref,
            text: '',
            time: timeStr,
            matchedText: phrase,
          ),
          score: score,
        );
      }
    }

    // ── TIER 1: Semantic ONNX vector search ──────────────────────────────
    // Consulted first and given highest precedence. Scores are scaled by the
    // model's own cosine similarity (5000 + 5000·cosine ⇒ always ≥ 5000), so
    // they outrank every topic/keyword hit. If a merged continuation phrase
    // is diluted by unrelated context, its cosine drops and the cleaner
    // latest-line phrase naturally wins — ONNX itself arbitrates whether the
    // line merge was real.
    for (final rawPhrase in candidatePhrases) {
      final phrase = rawPhrase.trim();
      if (phrase.length < minPhraseLength) continue;
      final vectorMatches =
          await searchSemanticVectors(phrase, topK: 5, minScore: 0.52);
      for (final m in vectorMatches) {
        addMatch(m.reference, phrase, 5000.0 + 5000.0 * m.score);
      }
    }

    // ── TIER 2: Topic / life-concept lookup ──────────────────────────────
    // Curated concept→verse map; fills gaps semantic didn't surface.
    await _ensureTopicsLoaded();
    for (final rawPhrase in candidatePhrases) {
      final phrase = rawPhrase.trim();
      if (phrase.length < minPhraseLength) continue;
      for (final tRef in _findTopicVerses(phrase)) {
        addMatch(tRef, phrase, 4000.0);
      }
    }

    // ── TIER 3: Keyword full-text search ─────────────────────────────────
    // Runs only on the current unit (never on older, self-contained lines)
    // and only adds references semantic/topic did not already surface. Its
    // score is capped below the topic tier so an exact-phrase keyword hit can
    // never outrank the current utterance's semantic match.
    for (final rawPhrase in candidatePhrases) {
      final phrase = rawPhrase.trim();
      if (phrase.length < minPhraseLength) continue;

      final normalizedPhrase = normalizeSpokenWords(phrase);
      final words = normalizedPhrase
          .split(RegExp(r'[\s\p{P}]+', unicode: true))
          .where((w) => w.isNotEmpty)
          .toList();

      final significantKeywords = words
          .where((w) => w.length > 2 && !_kStopWords.contains(w))
          .toList();

      if (significantKeywords.length < minKeywords) continue;

      // Use inverted index: intersect posting lists to find candidate verses.
      final candidateIndices = _intersectPostings(code, significantKeywords, indexedVerses.length);
      if (candidateIndices.isEmpty) continue;

      RegExp? exactPhraseRegex;
      try {
        exactPhraseRegex = RegExp(
          r'\b' + RegExp.escape(normalizedPhrase) + r'\b',
          caseSensitive: false,
        );
      } catch (_) {
        exactPhraseRegex = null;
      }

      for (final idx in candidateIndices) {
        final iv = indexedVerses[idx];
        if (!testament.matchesBookIndex(iv.bookIndex)) continue;

        // Count how many significant keywords exist in verse
        int matchedSigKeywords = 0;
        for (final kw in significantKeywords) {
          if (iv.lowerText.contains(kw)) {
            matchedSigKeywords++;
          }
        }

        // Must match at least 75% of significant keywords (or all if <= 3 keywords)
        final minRequired = significantKeywords.length <= 3
            ? significantKeywords.length
            : (significantKeywords.length * 0.75).ceil();

        if (matchedSigKeywords < minRequired) continue;

        double score = 0.0;

        // 1. Exact Full Spoken Phrase Match
        if (iv.lowerText.contains(normalizedPhrase)) {
          score += 1500.0;
          if (exactPhraseRegex != null && exactPhraseRegex.hasMatch(iv.text)) {
            score += 500.0;
          }
        }

        // 2. Keyword coverage
        score += (matchedSigKeywords / significantKeywords.length) * 400.0;

        // 3. Whole-word token matches
        int wholeWords = 0;
        for (final kw in significantKeywords) {
          if (iv.words.contains(kw)) wholeWords++;
        }
        score += wholeWords * 80.0;

        // 4. Sequential Word Order & In-Sequence Matches
        if (words.length > 1) {
          int lastPos = 0;
          int firstPos = -1;
          int inSequenceCount = 0;

          for (final w in words) {
            final pos = iv.lowerText.indexOf(w, lastPos);
            if (pos != -1) {
              if (firstPos == -1) firstPos = pos;
              lastPos = pos + w.length;
              inSequenceCount++;
            }
          }

          score += inSequenceCount * 120.0;

          if (inSequenceCount >= 2 && lastPos > firstPos) {
            final span = lastPos - firstPos;
            if (span > 0) {
              final proximity = (normalizedPhrase.length / span).clamp(0.0, 1.0);
              score += 200.0 * proximity;
            }
          }
        }

        // 5. Verse brevity / density bonus
        if (iv.lowerText.isNotEmpty) {
          final density = (normalizedPhrase.length / iv.lowerText.length).clamp(0.0, 1.0);
          score += density * 100.0;
        }

        // Keyword tier is capped below topic (4000) and semantic (5000+).
        if (score > 200.0) {
          addMatch(iv.reference, phrase, score.clamp(0.0, 3999.0));
        }
      }
    }

    // Sort citations descending by score
    final sortedList = candidateMatches.values.toList()
      ..sort((a, b) => b.score.compareTo(a.score));

    return sortedList.take(5).map((e) => e.citation).toList();
  }

  /// Builds the current utterance unit from the rolling window of transcript
  /// segments (oldest first).
  ///
  /// Deepgram emits a final result at every silence boundary, so a single
  /// sentence or reference can be split across 2–3 consecutive lines. We
  /// extend backwards from the latest segment only while the boundary looks
  /// like a genuine split (the latest line is a fragment). A self-contained
  /// line is its own unit and is never blended with older talk, so unrelated
  /// conversation can't leak into the search and corrupt citations.
  static List<String> _buildUtteranceUnit(List<String> recentSegments) {
    final segments =
        recentSegments.where((s) => s.trim().isNotEmpty).toList();
    if (segments.isEmpty) return [];

    final unit = <String>[segments.last];

    // Latest line is self-contained → it is its own unit. No blending.
    if (!BibleSpeechParser.isSpokenFragment(segments.last)) return unit;

    // Latest line is a fragment → pull in the immediately preceding line(s)
    // it may continue (at most 2 extra). Stop walking back once we hit a
    // self-contained line, so unrelated older talk stays out of the unit.
    for (int i = segments.length - 2; i >= 0 && unit.length < 3; i--) {
      unit.insert(0, segments[i]);
      if (!BibleSpeechParser.isSpokenFragment(segments[i])) break;
    }
    return unit;
  }

  /// Intersects posting lists for [keywords] using the inverted index.
  /// Starts with the shortest posting list (rarest word) and intersects
  /// progressively. Returns the set of verse indices containing all keywords
  /// (for strict match) or at least 75% of them (for fuzzy match).
  static Set<int> _intersectPostings(
    String code,
    List<String> keywords,
    int totalVerses,
  ) {
    if (keywords.isEmpty) return {};

    // Sort keywords by posting list size (rarest first) for fastest pruning.
    final sorted = keywords.toList()
      ..sort((a, b) {
        final la = _postingsFor(code, a).length;
        final lb = _postingsFor(code, b).length;
        return la.compareTo(lb);
      });

    // Start with the rarest keyword's postings.
    final rarest = _postingsFor(code, sorted.first);
    if (rarest.isEmpty) {
      // If rarest word has zero hits, try fuzzy: collect union of all others
      if (keywords.length <= 3) return {};
      final minRequired = (keywords.length * 0.75).ceil();
      final counts = <int, int>{};
      for (final kw in sorted) {
        for (final idx in _postingsFor(code, kw)) {
          counts[idx] = (counts[idx] ?? 0) + 1;
        }
      }
      return counts.entries
          .where((e) => e.value >= minRequired)
          .map((e) => e.key)
          .toSet();
    }

    if (keywords.length <= 3) {
      // Strict: all keywords must match — intersect posting lists.
      Set<int> result = rarest.toSet();
      for (int i = 1; i < sorted.length; i++) {
        final postings = _postingsFor(code, sorted[i]).toSet();
        result = result.intersection(postings);
        if (result.isEmpty) return {};
      }
      return result;
    } else {
      // Fuzzy: count keyword hits per verse, keep those with >= 75%.
      final minRequired = (keywords.length * 0.75).ceil();
      final counts = <int, int>{};
      for (final kw in sorted) {
        for (final idx in _postingsFor(code, kw)) {
          counts[idx] = (counts[idx] ?? 0) + 1;
        }
      }
      return counts.entries
          .where((e) => e.value >= minRequired)
          .map((e) => e.key)
          .toSet();
    }
  }

  /// Full-text search with relevance ranking, exact-phrase prioritization, and testament filtering.
  /// Uses the inverted index for O(postings) candidate narrowing.
  static Future<List<VerseItem>> searchBible(
    String query, {
    String translation = 'KJV',
    BibleTestamentFilter testament = BibleTestamentFilter.all,
    int limit = 50,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];
    final code = translation.toUpperCase();

    // 1. Direct reference lookup (instant)
    final parsed = parseReferenceString(trimmed);
    if (parsed != null) {
      if (testament.matchesBookIndex(parsed.bookMeta.index)) {
        final text = await getVerseText(parsed.reference, translation: code);
        return [
          VerseItem(
            reference: parsed.reference,
            book: parsed.book,
            chapter: parsed.chapter,
            verse: parsed.verseStart,
            text: text,
            translation: code,
          ),
        ];
      } else {
        return [];
      }
    }

    // 2. Topic / Story Concept Lookup & Semantic Vector Search (Instant AI Concept Match)
    await _ensureTopicsLoaded();
    final topicVerses = _findTopicVerses(trimmed);
    final List<VerseItem> semanticResults = [];
    final Set<String> seenRefs = {};

    for (final ref in topicVerses) {
      final p = parseReferenceString(ref);
      if (p != null && testament.matchesBookIndex(p.bookMeta.index)) {
        final text = await getVerseText(ref, translation: code);
        semanticResults.add(
          VerseItem(
            reference: ref,
            book: p.book,
            chapter: p.chapter,
            verse: p.verseStart,
            text: text,
            translation: code,
          ),
        );
        seenRefs.add(ref);
      }
    }

    // Run on-device ONNX Vector search for concepts/paraphrases
    if (trimmed.length >= 4) {
      final vectorMatches = await searchSemanticVectors(trimmed, topK: 10, minScore: 0.48);
      for (final m in vectorMatches) {
        final ref = m.reference;
        if (!seenRefs.contains(ref)) {
          final p = parseReferenceString(ref);
          if (p != null && testament.matchesBookIndex(p.bookMeta.index)) {
            final text = await getVerseText(ref, translation: code);
            semanticResults.add(
              VerseItem(
                reference: ref,
                book: p.book,
                chapter: p.chapter,
                verse: p.verseStart,
                text: text,
                translation: code,
              ),
            );
            seenRefs.add(ref);
          }
        }
      }
    }

    // 3. Full-text search with ranking across offline verses
    await loadBibleDataset(code);
    final indexedVerses = _ensureIndexed(code);
    if (indexedVerses.isEmpty) return semanticResults;

    final normalizedQuery = trimmed.toLowerCase();
    final allWords = normalizedQuery
        .split(RegExp(r'[\s\p{P}]+', unicode: true))
        .where((w) => w.isNotEmpty)
        .toList();

    if (allWords.isEmpty) return semanticResults;

    // Filter out filler words for searching postings so "walked on water" matches "walked on THE water"
    final searchKeywords = allWords
        .where((w) => w.length > 2 && !_kStopWords.contains(w))
        .toList();
    final keywords = searchKeywords.isNotEmpty ? searchKeywords : allWords;

    // Use inverted index to narrow candidates.
    final candidateIndices = _intersectPostings(code, keywords, indexedVerses.length);
    if (candidateIndices.isEmpty) return semanticResults;

    final exactPhrase = normalizedQuery.replaceAll(RegExp(r'\s+'), ' ').trim();
    RegExp? exactPhraseRegex;
    try {
      exactPhraseRegex = RegExp(
        r'\b' + RegExp.escape(exactPhrase) + r'\b',
        caseSensitive: false,
      );
    } catch (_) {
      exactPhraseRegex = null;
    }

    final List<({IndexedVerse verse, double score})> scoredList = [];

    for (final idx in candidateIndices) {
      final iv = indexedVerses[idx];
      if (!testament.matchesBookIndex(iv.bookIndex)) continue;
      if (seenRefs.contains(iv.reference)) continue;

      int matchedKeywordCount = 0;
      for (int i = 0; i < keywords.length; i++) {
        final kw = keywords[i];
        if (iv.lowerText.contains(kw)) {
          matchedKeywordCount++;
        } else {
          // Check stem expansions
          final stems = _expandBiblicalStems(kw);
          if (stems.any((st) => iv.lowerText.contains(st))) {
            matchedKeywordCount++;
          }
        }
      }

      // Filter out non-matching verses
      if (keywords.length <= 3) {
        if (matchedKeywordCount < keywords.length) continue;
      } else {
        final minRequired = (keywords.length * 0.65).ceil();
        if (matchedKeywordCount < minRequired) continue;
      }

      double score = 0.0;

      // 1. Exact phrase match bonus (Top priority)
      if (exactPhrase.isNotEmpty && iv.lowerText.contains(exactPhrase)) {
        score += 1000.0;
        if (exactPhraseRegex != null && exactPhraseRegex.hasMatch(iv.text)) {
          score += 500.0;
        }
      }

      // 2. Keyword completeness score
      if (matchedKeywordCount == keywords.length) {
        score += 300.0;
      } else {
        score += (matchedKeywordCount / keywords.length) * 150.0;
      }

      // 3. Whole-word token matches
      int wholeWords = 0;
      for (final kw in keywords) {
        if (iv.words.contains(kw)) {
          wholeWords++;
        }
      }
      score += wholeWords * 60.0;

      // 4. Sequential word order and proximity bonus
      if (keywords.length > 1) {
        int lastPos = 0;
        int firstPos = -1;
        bool inOrder = true;
        for (final kw in keywords) {
          final pos = iv.lowerText.indexOf(kw, lastPos);
          if (pos == -1) {
            inOrder = false;
            break;
          }
          if (firstPos == -1) firstPos = pos;
          lastPos = pos + kw.length;
        }

        if (inOrder && lastPos > firstPos) {
          score += 150.0;
          final span = lastPos - firstPos;
          if (span > 0) {
            final proximityRatio = (exactPhrase.length / span).clamp(0.0, 1.0);
            score += 120.0 * proximityRatio;
          }
        }
      }

      // 5. Verse density bonus (fewer filler characters relative to query)
      if (iv.lowerText.isNotEmpty) {
        final density = (exactPhrase.length / iv.lowerText.length).clamp(0.0, 1.0);
        score += density * 50.0;
      }

      if (score > 0) {
        scoredList.add((verse: iv, score: score));
      }
    }

    // Sort descending by score, tie-breaking by canonical order
    scoredList.sort((a, b) {
      final cmp = b.score.compareTo(a.score);
      if (cmp != 0) return cmp;
      if (a.verse.bookIndex != b.verse.bookIndex) {
        return a.verse.bookIndex.compareTo(b.verse.bookIndex);
      }
      if (a.verse.chapter != b.verse.chapter) {
        return a.verse.chapter.compareTo(b.verse.chapter);
      }
      return a.verse.verse.compareTo(b.verse.verse);
    });

    final keywordItems = scoredList.take(limit).map((s) {
      return VerseItem(
        reference: s.verse.reference,
        book: s.verse.book,
        chapter: s.verse.chapter,
        verse: s.verse.verse,
        text: s.verse.text,
        translation: code,
      );
    }).toList();

    return [...semanticResults, ...keywordItems];
  }
}
