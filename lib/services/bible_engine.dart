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
          list.add(
            IndexedVerse(
              reference: '${book.name} ${cIdx + 1}:${vIdx + 1}',
              book: book.name,
              chapter: cIdx + 1,
              verse: vIdx + 1,
              text: clean,
              lowerText: clean.toLowerCase(),
            ),
          );
        }
      }
    }
    _indexedByTranslation[code] = list;
    return list;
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
  /// Rather than joining the entire window (which pulls in unrelated words from
  /// earlier segments), we try individual segments, adjacent pairs, and
  /// triplets separately — mirroring the sliding-window strategy used by
  /// [detectBibleReferencesFromWindow] for reference-name detection.
  ///
  /// A candidate phrase must yield at least [minKeywords] meaningful
  /// (non-stop-word) keywords and be at least [minPhraseLength] chars long.
  static Future<List<DetectedCitation>> detectBibleReferencesFromContent(
    List<String> recentSegments, {
    String translation = 'KJV',
    int minKeywords = 3,
    int minPhraseLength = 10,
  }) async {
    if (recentSegments.isEmpty) return [];

    final code = translation.toUpperCase();
    await loadBibleDataset(code);
    final indexedVerses = _ensureIndexed(code);
    if (indexedVerses.isEmpty) return [];

    // Build candidate phrases: singles, adjacent pairs, triplets.
    final candidates = <String>{};
    final n = recentSegments.length;
    for (int i = 0; i < n; i++) {
      candidates.add(recentSegments[i]);
      if (i + 1 < n) candidates.add('${recentSegments[i]} ${recentSegments[i + 1]}');
      if (i + 2 < n) {
        candidates.add(
          '${recentSegments[i]} ${recentSegments[i + 1]} ${recentSegments[i + 2]}',
        );
      }
    }

    final Set<String> seen = {};
    final List<DetectedCitation> results = [];
    final now = DateTime.now();
    final timeStr = now.toLocal().toString().substring(11, 19);

    for (final phrase in candidates) {
      if (phrase.trim().length < minPhraseLength) continue;

      final keywords = phrase
          .toLowerCase()
          .split(RegExp(r'[\s\W]+'))
          .where((w) => w.length > 2 && !_kStopWords.contains(w))
          .toSet()
          .toList();

      if (keywords.length < minKeywords) continue;

      for (final iv in indexedVerses) {
        if (seen.contains(iv.reference)) continue;
        bool matches = true;
        for (final kw in keywords) {
          if (!iv.words.contains(kw)) {
            matches = false;
            break;
          }
        }
        if (matches) {
          seen.add(iv.reference);
          results.add(
            DetectedCitation(
              id: '${iv.reference}_${now.millisecondsSinceEpoch}',
              reference: iv.reference,
              text: iv.text,
              time: timeStr,
              matchedText: phrase,
            ),
          );
          if (results.length >= 5) return results; // cap to top-5
        }
      }
    }

    return results;
  }

  static Future<List<VerseItem>> searchBible(
    String query, {
    String translation = 'KJV',
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];
    final code = translation.toUpperCase();

    // 1. Direct reference lookup (instant)
    final parsed = parseReferenceString(trimmed);
    if (parsed != null) {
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
    }

    // 2. Full-text keyword search across offline verses
    await loadBibleDataset(code);
    final indexedVerses = _ensureIndexed(code);
    if (indexedVerses.isEmpty) return [];

    final keywords = trimmed
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.length > 1)
        .toList();

    if (keywords.isEmpty) return [];

    final List<VerseItem> results = [];

    for (final iv in indexedVerses) {
      bool matches = true;
      for (int i = 0; i < keywords.length; i++) {
        if (!iv.lowerText.contains(keywords[i])) {
          matches = false;
          break;
        }
      }

      if (matches) {
        results.add(
          VerseItem(
            reference: iv.reference,
            book: iv.book,
            chapter: iv.chapter,
            verse: iv.verse,
            text: iv.text,
            translation: code,
          ),
        );
        if (results.length >= 40) break;
      }
    }

    return results;
  }
}
