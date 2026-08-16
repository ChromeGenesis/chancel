import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import '../models/models.dart';

class BibleBookMeta {
  final String name;
  final List<String> aliases;
  final int chapters;
  final String abbrev;
  final int index;

  const BibleBookMeta({
    required this.name,
    required this.aliases,
    required this.chapters,
    required this.abbrev,
    required this.index,
  });
}

class ParsedReference {
  final String book;
  final BibleBookMeta bookMeta;
  final int chapter;
  final int verseStart;
  final int? verseEnd;
  final bool hasExplicitVerse;
  final String reference;

  ParsedReference({
    required this.book,
    required this.bookMeta,
    required this.chapter,
    required this.verseStart,
    this.verseEnd,
    required this.hasExplicitVerse,
    required this.reference,
  });
}

class BibleEngine {
  static final List<BibleBookMeta> books = const [
    BibleBookMeta(name: 'Genesis', aliases: ['gen', 'genesis', 'ge', 'gn'], chapters: 50, abbrev: 'gn', index: 0),
    BibleBookMeta(name: 'Exodus', aliases: ['ex', 'exod', 'exodus', 'exo'], chapters: 40, abbrev: 'ex', index: 1),
    BibleBookMeta(name: 'Leviticus', aliases: ['lev', 'levit', 'leviticus', 'lv'], chapters: 27, abbrev: 'lv', index: 2),
    BibleBookMeta(name: 'Numbers', aliases: ['num', 'numb', 'numbers', 'nm'], chapters: 36, abbrev: 'nm', index: 3),
    BibleBookMeta(name: 'Deuteronomy', aliases: ['deut', 'deuteronomy', 'dt'], chapters: 34, abbrev: 'dt', index: 4),
    BibleBookMeta(name: 'Joshua', aliases: ['josh', 'joshua', 'jos'], chapters: 24, abbrev: 'js', index: 5),
    BibleBookMeta(name: 'Judges', aliases: ['judg', 'judges', 'jdg'], chapters: 21, abbrev: 'jud', index: 6),
    BibleBookMeta(name: 'Ruth', aliases: ['ruth', 'rth', 'ru'], chapters: 4, abbrev: 'rt', index: 7),
    BibleBookMeta(name: '1 Samuel', aliases: ['1 sam', '1 samuel', '1sam', '1samuel', 'first samuel', '1st samuel'], chapters: 31, abbrev: '1sm', index: 8),
    BibleBookMeta(name: '2 Samuel', aliases: ['2 sam', '2 samuel', '2sam', '2samuel', 'second samuel', '2nd samuel'], chapters: 24, abbrev: '2sm', index: 9),
    BibleBookMeta(name: '1 Kings', aliases: ['1 kings', '1 kgs', '1kings', '1kgs', 'first kings', '1st kings'], chapters: 22, abbrev: '1kg', index: 10),
    BibleBookMeta(name: '2 Kings', aliases: ['2 kings', '2 kgs', '2kings', '2kgs', 'second kings', '2nd kings'], chapters: 25, abbrev: '2kg', index: 11),
    BibleBookMeta(name: '1 Chronicles', aliases: ['1 chron', '1 chronicles', '1chr', '1chron', 'first chronicles'], chapters: 29, abbrev: '1ch', index: 12),
    BibleBookMeta(name: '2 Chronicles', aliases: ['2 chron', '2 chronicles', '2chr', '2chron', 'second chronicles'], chapters: 36, abbrev: '2ch', index: 13),
    BibleBookMeta(name: 'Ezra', aliases: ['ezra', 'ezr'], chapters: 10, abbrev: 'ezr', index: 14),
    BibleBookMeta(name: 'Nehemiah', aliases: ['neh', 'nehemiah', 'ne'], chapters: 13, abbrev: 'ne', index: 15),
    BibleBookMeta(name: 'Esther', aliases: ['est', 'esther', 'esth'], chapters: 10, abbrev: 'et', index: 16),
    BibleBookMeta(name: 'Job', aliases: ['job', 'jb'], chapters: 42, abbrev: 'job', index: 17),
    BibleBookMeta(name: 'Psalms', aliases: ['psalm', 'psalms', 'ps', 'psa', 'pss'], chapters: 150, abbrev: 'ps', index: 18),
    BibleBookMeta(name: 'Proverbs', aliases: ['prov', 'proverbs', 'prv', 'pr'], chapters: 31, abbrev: 'prv', index: 19),
    BibleBookMeta(name: 'Ecclesiastes', aliases: ['eccl', 'ecclesiastes', 'ecc', 'eccles'], chapters: 12, abbrev: 'ec', index: 20),
    BibleBookMeta(name: 'Song of Solomon', aliases: ['song of solomon', 'song of songs', 'songs', 'sos', 'canticles'], chapters: 8, abbrev: 'so', index: 21),
    BibleBookMeta(name: 'Isaiah', aliases: ['isa', 'isaiah', 'is'], chapters: 66, abbrev: 'is', index: 22),
    BibleBookMeta(name: 'Jeremiah', aliases: ['jer', 'jeremiah', 'jr'], chapters: 52, abbrev: 'jr', index: 23),
    BibleBookMeta(name: 'Lamentations', aliases: ['lam', 'lamentations', 'la'], chapters: 5, abbrev: 'lm', index: 24),
    BibleBookMeta(name: 'Ezekiel', aliases: ['ezek', 'ezekiel', 'eze'], chapters: 48, abbrev: 'ez', index: 25),
    BibleBookMeta(name: 'Daniel', aliases: ['dan', 'daniel', 'dn'], chapters: 12, abbrev: 'dn', index: 26),
    BibleBookMeta(name: 'Hosea', aliases: ['hos', 'hosea', 'ho'], chapters: 14, abbrev: 'ho', index: 27),
    BibleBookMeta(name: 'Joel', aliases: ['joel', 'jl', 'joe'], chapters: 3, abbrev: 'jl', index: 28),
    BibleBookMeta(name: 'Amos', aliases: ['amos', 'am'], chapters: 9, abbrev: 'am', index: 29),
    BibleBookMeta(name: 'Obadiah', aliases: ['obad', 'obadiah', 'ob'], chapters: 1, abbrev: 'ob', index: 30),
    BibleBookMeta(name: 'Jonah', aliases: ['jonah', 'jon', 'jnh'], chapters: 4, abbrev: 'jn', index: 31),
    BibleBookMeta(name: 'Micah', aliases: ['mic', 'micah', 'mc'], chapters: 7, abbrev: 'mi', index: 32),
    BibleBookMeta(name: 'Nahum', aliases: ['nah', 'nahum', 'na'], chapters: 3, abbrev: 'na', index: 33),
    BibleBookMeta(name: 'Habakkuk', aliases: ['hab', 'habakkuk', 'hbk'], chapters: 3, abbrev: 'hk', index: 34),
    BibleBookMeta(name: 'Zephaniah', aliases: ['zeph', 'zephaniah', 'zep'], chapters: 3, abbrev: 'zp', index: 35),
    BibleBookMeta(name: 'Haggai', aliases: ['hag', 'haggai', 'hg'], chapters: 2, abbrev: 'hg', index: 36),
    BibleBookMeta(name: 'Zechariah', aliases: ['zech', 'zechariah', 'zec'], chapters: 14, abbrev: 'zc', index: 37),
    BibleBookMeta(name: 'Malachi', aliases: ['mal', 'malachi', 'ml'], chapters: 4, abbrev: 'ml', index: 38),
    BibleBookMeta(name: 'Matthew', aliases: ['matt', 'matthew', 'mt'], chapters: 28, abbrev: 'mt', index: 39),
    BibleBookMeta(name: 'Mark', aliases: ['mark', 'mrk', 'mk'], chapters: 16, abbrev: 'mk', index: 40),
    BibleBookMeta(name: 'Luke', aliases: ['luke', 'luk', 'lk'], chapters: 24, abbrev: 'lk', index: 41),
    BibleBookMeta(name: 'John', aliases: ['john', 'jhn', 'jn'], chapters: 21, abbrev: 'jo', index: 42),
    BibleBookMeta(name: 'Acts', aliases: ['acts', 'act', 'ac'], chapters: 28, abbrev: 'act', index: 43),
    BibleBookMeta(name: 'Romans', aliases: ['rom', 'romans', 'ro', 'rm'], chapters: 16, abbrev: 'rm', index: 44),
    BibleBookMeta(name: '1 Corinthians', aliases: ['1 cor', '1 corinthians', '1cor', '1corinthians', 'first corinthians', '1st corinthians'], chapters: 16, abbrev: '1co', index: 45),
    BibleBookMeta(name: '2 Corinthians', aliases: ['2 cor', '2 corinthians', '2cor', '2corinthians', 'second corinthians', '2nd corinthians'], chapters: 13, abbrev: '2co', index: 46),
    BibleBookMeta(name: 'Galatians', aliases: ['gal', 'galatians', 'ga'], chapters: 6, abbrev: 'gl', index: 47),
    BibleBookMeta(name: 'Ephesians', aliases: ['eph', 'ephesians', 'ep'], chapters: 6, abbrev: 'ep', index: 48),
    BibleBookMeta(name: 'Philippians', aliases: ['phil', 'philippians', 'php'], chapters: 4, abbrev: 'ph', index: 49),
    BibleBookMeta(name: 'Colossians', aliases: ['col', 'colossians', 'cl'], chapters: 4, abbrev: 'cl', index: 50),
    BibleBookMeta(name: '1 Thessalonians', aliases: ['1 thess', '1 thessalonians', '1th', '1thess', 'first thessalonians'], chapters: 5, abbrev: '1th', index: 51),
    BibleBookMeta(name: '2 Thessalonians', aliases: ['2 thess', '2 thessalonians', '2th', '2thess', 'second thessalonians'], chapters: 3, abbrev: '2th', index: 52),
    BibleBookMeta(name: '1 Timothy', aliases: ['1 tim', '1 timothy', '1ti', '1tim', 'first timothy'], chapters: 6, abbrev: '1ti', index: 53),
    BibleBookMeta(name: '2 Timothy', aliases: ['2 tim', '2 timothy', '2ti', '2tim', 'second timothy'], chapters: 4, abbrev: '2ti', index: 54),
    BibleBookMeta(name: 'Titus', aliases: ['tit', 'titus', 'ti'], chapters: 3, abbrev: 'tit', index: 55),
    BibleBookMeta(name: 'Philemon', aliases: ['philem', 'philemon', 'phm'], chapters: 1, abbrev: 'phm', index: 56),
    BibleBookMeta(name: 'Hebrews', aliases: ['heb', 'hebrews', 'hb'], chapters: 13, abbrev: 'hb', index: 57),
    BibleBookMeta(name: 'James', aliases: ['james', 'jas', 'jm'], chapters: 5, abbrev: 'jm', index: 58),
    BibleBookMeta(name: '1 Peter', aliases: ['1 pet', '1 peter', '1pe', '1pet', 'first peter'], chapters: 5, abbrev: '1pe', index: 59),
    BibleBookMeta(name: '2 Peter', aliases: ['2 pet', '2 peter', '2pe', '2pet', 'second peter'], chapters: 3, abbrev: '2pe', index: 60),
    BibleBookMeta(name: '1 John', aliases: ['1 john', '1 jhn', '1jn', '1john', 'first john'], chapters: 5, abbrev: '1jo', index: 61),
    BibleBookMeta(name: '2 John', aliases: ['2 john', '2 jhn', '2jn', '2john', 'second john'], chapters: 1, abbrev: '2jo', index: 62),
    BibleBookMeta(name: '3 John', aliases: ['3 john', '3 jhn', '3jn', '3john', 'third john'], chapters: 1, abbrev: '3jo', index: 63),
    BibleBookMeta(name: 'Jude', aliases: ['jude', 'jud', 'jd'], chapters: 1, abbrev: 'jd', index: 64),
    BibleBookMeta(name: 'Revelation', aliases: ['rev', 'revelation', 'revelations', 'rv', 're'], chapters: 22, abbrev: 're', index: 65),
  ];

  static List<dynamic>? _cachedBibleData;
  static final Map<String, String> _verseTextCache = {};
  static List<IndexedVerse>? _indexedVerses;
  static final Map<String, List<VerseItem>> _chapterCache = {};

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
          final clean = cleanVerseText(chapterVerses[vIdx].toString());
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
          chList.add(iv.toVerseItem());
        }
        _chapterCache['${book.name}_${cIdx + 1}_KJV'] = chList;
      }
    }
    _indexedVerses = list;
  }

  static BibleBookMeta? findBook(String? nameOrAlias) {
    if (nameOrAlias == null || nameOrAlias.trim().isEmpty) return null;
    final clean = nameOrAlias.trim().toLowerCase();
    for (final book in books) {
      if (book.name.toLowerCase() == clean) return book;
      if (book.abbrev.toLowerCase() == clean) return book;
      if (book.aliases.any((a) => a.toLowerCase() == clean)) return book;
    }
    return null;
  }

  static String normalizeSpokenWords(String text) {
    return text
        .toLowerCase()
        .replaceAll(RegExp(r'\bfirst\b'), '1')
        .replaceAll(RegExp(r'\b1st\b'), '1')
        .replaceAll(RegExp(r'\bsecond\b'), '2')
        .replaceAll(RegExp(r'\b2nd\b'), '2')
        .replaceAll(RegExp(r'\bthird\b'), '3')
        .replaceAll(RegExp(r'\b3rd\b'), '3')
        .replaceAll(RegExp(r'\bchapter\b'), ' ')
        .replaceAll(RegExp(r'\bverses?\b'), ':')
        .replaceAll(RegExp(r'\bthrough\b|\bto\b'), '-')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static ParsedReference? parseReferenceString(String? refStr) {
    if (refStr == null || refStr.trim().isEmpty) return null;
    final normalized = normalizeSpokenWords(refStr);

    final regex = RegExp(r'^(.+?)\s+(\d+)(?:[:.,\s]+(\d+))?(?:\s*-\s*(\d+))?$');
    final match = regex.firstMatch(normalized);
    if (match != null) {
      final bookStr = match.group(1)?.trim() ?? '';
      final bookMeta = findBook(bookStr);
      if (bookMeta != null) {
        final chapter = int.tryParse(match.group(2) ?? '') ?? 1;
        final verseStart = match.group(3) != null ? int.tryParse(match.group(3)!) ?? 1 : 1;
        final verseEnd = match.group(4) != null ? int.tryParse(match.group(4)!) : null;
        final hasExplicitVerse = match.group(3) != null;

        final ref = hasExplicitVerse
            ? (verseEnd != null
                ? '${bookMeta.name} $chapter:$verseStart-$verseEnd'
                : '${bookMeta.name} $chapter:$verseStart')
            : '${bookMeta.name} $chapter:$verseStart';

        return ParsedReference(
          book: bookMeta.name,
          bookMeta: bookMeta,
          chapter: chapter,
          verseStart: verseStart,
          verseEnd: verseEnd,
          hasExplicitVerse: hasExplicitVerse,
          reference: ref,
        );
      }
    }
    return null;
  }

  static List<DetectedCitation> detectBibleReferences(String? rawText) {
    if (rawText == null || rawText.trim().isEmpty) return [];
    final text = normalizeSpokenWords(rawText);
    final List<DetectedCitation> detected = [];

    for (final book in books) {
      for (final alias in book.aliases) {
        final escaped = RegExp.escape(alias);
        final regex = RegExp(
          '\\b$escaped\\s+(\\d{1,3})(?:\\s*[:.,]\\s*|\\s+)(\\d{1,3})(?:\\s*-\\s*(\\d{1,3}))?',
          caseSensitive: false,
        );

        for (final match in regex.allMatches(text)) {
          final chapter = int.tryParse(match.group(1) ?? '') ?? 0;
          final verseStart = int.tryParse(match.group(2) ?? '') ?? 0;
          final verseEnd = match.group(3) != null ? int.tryParse(match.group(3)!) : null;

          if (chapter > 0 && chapter <= book.chapters && verseStart > 0 && verseStart <= 176) {
            final verseRef = verseEnd != null
                ? '${book.name} $chapter:$verseStart-$verseEnd'
                : '${book.name} $chapter:$verseStart';

            if (!detected.any((d) => d.reference == verseRef)) {
              detected.add(DetectedCitation(
                id: '${verseRef}_${DateTime.now().millisecondsSinceEpoch}',
                reference: verseRef,
                text: '',
                time: DateTime.now().toLocal().toString().substring(11, 19),
                matchedText: match.group(0) ?? '',
              ));
            }
          }
        }
      }
    }
    return detected;
  }

  static String cleanVerseText(String? raw) {
    if (raw == null) return '';
    return raw
        .replaceAll(RegExp(r'\{[^{}]*:[^{}]*\}'), '')
        .replaceAll(RegExp(r'\{\s*(?:Heb|Gr|that is|or|i\.e\.|meaning)\b[^{}]*\}', caseSensitive: false), '')
        .replaceAllMapped(RegExp(r'\{([^{}]+)\}'), (m) => m.group(1) ?? '')
        .replaceAll(RegExp(r'[{}]'), '')
        .replaceAll(RegExp(r'\s+([.,;:!?])'), r'\1')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static Future<String> getVerseText(String reference, {String translation = 'KJV'}) async {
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
    }

    // 2. Fallback network API for other translations
    try {
      final encoded = Uri.encodeComponent(reference);
      final trans = translation.toLowerCase();
      final res = await http.get(Uri.parse('https://bible-api.com/$encoded?translation=$trans'));
      if (res.statusCode == 200) {
        final jsonMap = json.decode(res.body);
        if (jsonMap['text'] != null) {
          final clean = cleanVerseText(jsonMap['text'].toString().replaceAll('\n', ' '));
          _verseTextCache[cacheKey] = clean;
          return clean;
        }
      }
    } catch (e) {
      debugPrint('Bible API error: $e');
    }

    return reference;
  }

  static Future<List<VerseItem>> getChapterVerses(String bookName, int chapterNum, {String translation = 'KJV'}) async {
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

  static Future<VerseItem?> getNextVerse(String currentRef, {String translation = 'KJV'}) async {
    final parsed = parseReferenceString(currentRef);
    if (parsed == null) return null;

    final chapterVerses = await getChapterVerses(parsed.book, parsed.chapter, translation: translation);
    final nextVerseNum = parsed.verseStart + 1;

    if (nextVerseNum <= chapterVerses.length) {
      return chapterVerses[nextVerseNum - 1];
    } else if (parsed.chapter < parsed.bookMeta.chapters) {
      final nextChVerses = await getChapterVerses(parsed.book, parsed.chapter + 1, translation: translation);
      if (nextChVerses.isNotEmpty) {
        return nextChVerses.first;
      }
    }
    return null;
  }

  static Future<VerseItem?> getPrevVerse(String currentRef, {String translation = 'KJV'}) async {
    final parsed = parseReferenceString(currentRef);
    if (parsed == null) return null;

    if (parsed.verseStart > 1) {
      final chapterVerses = await getChapterVerses(parsed.book, parsed.chapter, translation: translation);
      final prevVerseNum = parsed.verseStart - 1;
      if (prevVerseNum - 1 < chapterVerses.length) {
        return chapterVerses[prevVerseNum - 1];
      }
    } else if (parsed.chapter > 1) {
      final prevChVerses = await getChapterVerses(parsed.book, parsed.chapter - 1, translation: translation);
      if (prevChVerses.isNotEmpty) {
        return prevChVerses.last;
      }
    }
    return null;
  }

  static Future<List<VerseItem>> searchBible(String query, {String translation = 'KJV'}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    // 1. Direct reference lookup (instant)
    final parsed = parseReferenceString(trimmed);
    if (parsed != null) {
      final text = await getVerseText(parsed.reference, translation: translation);
      return [
        VerseItem(
          reference: parsed.reference,
          book: parsed.book,
          chapter: parsed.chapter,
          verse: parsed.verseStart,
          text: text,
          translation: translation,
        )
      ];
    }

    // 2. Instant memory indexed full text search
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
        results.add(iv.toVerseItem(translation: translation));
        if (results.length >= 40) break;
      }
    }

    return results;
  }
}

class IndexedVerse {
  final String reference;
  final String book;
  final int chapter;
  final int verse;
  final String text;
  final String lowerText;

  const IndexedVerse({
    required this.reference,
    required this.book,
    required this.chapter,
    required this.verse,
    required this.text,
    required this.lowerText,
  });

  VerseItem toVerseItem({String translation = 'KJV'}) => VerseItem(
        reference: reference,
        book: book,
        chapter: chapter,
        verse: verse,
        text: text,
        translation: translation,
      );
}
