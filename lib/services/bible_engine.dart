import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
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
  static List<DetectedCitation> detectBibleReferences(String? rawText) =>
      BibleSpeechParser.detectBibleReferences(rawText);
  static List<DetectedCitation> detectBibleReferencesFromWindow(
    List<String> recentSegments,
  ) => BibleSpeechParser.detectBibleReferencesFromWindow(recentSegments);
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
    final assetPath = 'assets/bible-${code.toLowerCase()}.json';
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

  /// Returns the set of verse indices containing a given word via the inverted index.
  /// Falls back to empty list if word not found.
  static List<int> _postingsFor(String code, String word) {
    return _invertedIndexes[code]?[word] ?? const [];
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
    int minKeywords = 2,
    int minPhraseLength = 8,
  }) async {
    if (recentSegments.isEmpty) return [];

    final code = translation.toUpperCase();
    await loadBibleDataset(code);
    final indexedVerses = _ensureIndexed(code);
    if (indexedVerses.isEmpty) return [];

    // Build candidate phrases: singles, adjacent pairs, triplets.
    final candidatePhrases = <String>{};
    final n = recentSegments.length;
    for (int i = 0; i < n; i++) {
      candidatePhrases.add(recentSegments[i]);
      if (i + 1 < n) {
        candidatePhrases.add('${recentSegments[i]} ${recentSegments[i + 1]}');
      }
      if (i + 2 < n) {
        candidatePhrases.add(
          '${recentSegments[i]} ${recentSegments[i + 1]} ${recentSegments[i + 2]}',
        );
      }
    }

    final now = DateTime.now();
    final timeStr = now.toLocal().toString().substring(11, 19);

    // Map reference -> best scored citation
    final Map<String, ({DetectedCitation citation, double score})> candidateMatches = {};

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

        if (score > 200.0) {
          final existing = candidateMatches[iv.reference];
          if (existing == null || score > existing.score) {
            candidateMatches[iv.reference] = (
              citation: DetectedCitation(
                id: '${iv.reference}_${now.millisecondsSinceEpoch}',
                reference: iv.reference,
                text: iv.text,
                time: timeStr,
                matchedText: phrase,
              ),
              score: score,
            );
          }
        }
      }
    }

    // Sort citations descending by score
    final sortedList = candidateMatches.values.toList()
      ..sort((a, b) => b.score.compareTo(a.score));

    return sortedList.take(5).map((e) => e.citation).toList();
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

    // 2. Full-text search with ranking across offline verses
    await loadBibleDataset(code);
    final indexedVerses = _ensureIndexed(code);
    if (indexedVerses.isEmpty) return [];

    final normalizedQuery = trimmed.toLowerCase();
    final keywords = normalizedQuery
        .split(RegExp(r'[\s\p{P}]+', unicode: true))
        .where((w) => w.isNotEmpty)
        .toList();

    if (keywords.isEmpty) return [];

    // Use inverted index to narrow candidates.
    final candidateIndices = _intersectPostings(code, keywords, indexedVerses.length);
    if (candidateIndices.isEmpty) return [];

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

      int matchedKeywordCount = 0;
      for (int i = 0; i < keywords.length; i++) {
        if (iv.lowerText.contains(keywords[i])) {
          matchedKeywordCount++;
        }
      }

      // Filter out non-matching verses
      if (keywords.length <= 3) {
        if (matchedKeywordCount < keywords.length) continue;
      } else {
        final minRequired = (keywords.length * 0.7).ceil();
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

    return scoredList.take(limit).map((s) {
      return VerseItem(
        reference: s.verse.reference,
        book: s.verse.book,
        chapter: s.verse.chapter,
        verse: s.verse.verse,
        text: s.verse.text,
        translation: code,
      );
    }).toList();
  }
}
