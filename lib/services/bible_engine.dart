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

  static List<dynamic>? _cachedBibleData;
  static final Map<String, String> _verseTextCache = {};
  static List<IndexedVerse>? _indexedVerses;
  static final Map<String, List<VerseItem>> _chapterCache = {};

  static BibleBookMeta? findBook(String? nameOrAlias) =>
      BibleSpeechParser.findBook(nameOrAlias);
  static ParsedReference? parseReferenceString(String? refStr) =>
      BibleSpeechParser.parseReferenceString(refStr);
  static List<DetectedCitation> detectBibleReferences(String? rawText) =>
      BibleSpeechParser.detectBibleReferences(rawText);
  static String normalizeSpokenWords(String text) =>
      BibleSpeechParser.normalizeSpokenWords(text);

  static Future<List<dynamic>?> loadBibleDataset() async {
    if (_cachedBibleData != null) return _cachedBibleData;
    try {
      final jsonStr = await rootBundle.loadString('assets/bible-kjv.json');
      _cachedBibleData = json.decode(jsonStr) as List<dynamic>;
      _buildIndex();
      return _cachedBibleData;
    } catch (e) {
      debugPrint('Error loading offline bible dataset: $e');
    }
    return null;
  }

  static void _buildIndex() {
    if (_cachedBibleData == null || _indexedVerses != null) return;
    final List<IndexedVerse> list = [];

    for (final book in books) {
      if (book.index >= _cachedBibleData!.length) continue;
      final bookData = _cachedBibleData![book.index];
      final chapters = bookData['chapters'] as List<dynamic>?;
      if (chapters == null) continue;

      for (int cIdx = 0; cIdx < chapters.length; cIdx++) {
        final chapterVerses = chapters[cIdx] as List<dynamic>?;
        if (chapterVerses == null) continue;

        final chList = <VerseItem>[];
        for (int vIdx = 0; vIdx < chapterVerses.length; vIdx++) {
          final raw = chapterVerses[vIdx].toString();
          final clean = cleanVerseText(raw);
          final ref = '${book.name} ${cIdx + 1}:${vIdx + 1}';
          final iv = IndexedVerse(
            reference: ref,
            book: book.name,
            chapter: cIdx + 1,
            verse: vIdx + 1,
            text: clean,
            lowerText: clean.toLowerCase(),
          );
          list.add(iv);
          chList.add(
            VerseItem(
              reference: iv.reference,
              book: iv.book,
              chapter: iv.chapter,
              verse: iv.verse,
              text: iv.text,
              translation: 'KJV',
            ),
          );
        }
        _chapterCache['${book.name}_${cIdx + 1}_KJV'] = chList;
      }
    }
    _indexedVerses = list;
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
    final cacheKey = '${reference}_$translation'.toUpperCase();
    if (_verseTextCache.containsKey(cacheKey)) {
      return _verseTextCache[cacheKey]!;
    }

    final parsed = parseReferenceString(reference);
    if (parsed == null) return reference;

    final bookMeta = parsed.bookMeta;

    // 1. Offline instant lookup for KJV
    if (translation.toUpperCase() == 'KJV') {
      final bible = await loadBibleDataset();
      if (bible != null && bookMeta.index < bible.length) {
        final bookData = bible[bookMeta.index];
        final chapters = bookData['chapters'] as List<dynamic>?;
        if (chapters != null && parsed.chapter - 1 < chapters.length) {
          final chapterVerses = chapters[parsed.chapter - 1] as List<dynamic>?;
          if (chapterVerses != null) {
            final vStart = parsed.verseStart - 1;
            final vEnd = parsed.verseEnd != null
                ? parsed.verseEnd! - 1
                : vStart;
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
    }

    // 2. Fallback network API for other translations
    try {
      final encoded = Uri.encodeComponent(reference);
      final trans = translation.toLowerCase();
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
    final cacheKey = '${bookName}_${chapterNum}_${translation.toUpperCase()}';
    if (_chapterCache.containsKey(cacheKey)) {
      return _chapterCache[cacheKey]!;
    }

    final bookMeta = findBook(bookName);
    if (bookMeta == null) return [];

    final bible = await loadBibleDataset();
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
              translation: translation,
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

  static Future<List<VerseItem>> searchBible(
    String query, {
    String translation = 'KJV',
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    // 1. Direct reference lookup (instant)
    final parsed = parseReferenceString(trimmed);
    if (parsed != null) {
      final text = await getVerseText(
        parsed.reference,
        translation: translation,
      );
      return [
        VerseItem(
          reference: parsed.reference,
          book: parsed.book,
          chapter: parsed.chapter,
          verse: parsed.verseStart,
          text: text,
          translation: translation,
        ),
      ];
    }

    // 2. Full-text keyword search across offline verses
    await loadBibleDataset();
    if (_indexedVerses == null || _indexedVerses!.isEmpty) return [];

    final keywords = trimmed
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.length > 1)
        .toList();

    if (keywords.isEmpty) return [];

    final List<VerseItem> results = [];

    for (final iv in _indexedVerses!) {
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
            translation: translation,
          ),
        );
        if (results.length >= 40) break;
      }
    }

    return results;
  }
}
