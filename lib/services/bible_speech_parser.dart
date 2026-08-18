import '../models/models.dart';
import 'bible_models.dart';

class BibleSpeechParser {
  static BibleBookMeta? findBook(String? nameOrAlias) {
    if (nameOrAlias == null || nameOrAlias.trim().isEmpty) return null;
    final clean = nameOrAlias.trim().toLowerCase();
    for (final book in kBibleBooks) {
      if (book.name.toLowerCase() == clean) return book;
      if (book.abbrev.toLowerCase() == clean) return book;
      if (book.aliases.any((a) => a.toLowerCase() == clean)) return book;
    }
    return null;
  }

  /// Returns true when [text] reads like a fragment of a longer utterance —
  /// i.e. Deepgram split a single sentence/reference across consecutive lines
  /// and this line continues the one before it.
  ///
  /// Used to decide how far back to look for cross-line citations without
  /// dragging in unrelated talk: a self-contained line is its own unit, while
  /// a fragment may be merged with the immediately preceding line(s).
  static bool isSpokenFragment(String text) {
    final t = text.trim();
    if (t.isEmpty) return false;

    // 1. No sentence-final punctuation → the utterance continues.
    //    (Deepgram smart_format adds terminal punctuation to finished lines.)
    if (!RegExp(
      r'[.!?]["'
      "'"
      r'”)]*\s*$',
    ).hasMatch(t)) {
      return true;
    }

    // 2. Short line ending in a number → likely the tail of a split
    //    reference (e.g. "verse 22", "3 10") that needs the book/verse from
    //    the preceding line to make sense.
    if (t.length <= 30 &&
        RegExp(r'\d{1,3}\s*$', caseSensitive: false).hasMatch(t)) {
      return true;
    }

    return false;
  }

  /// Corrects common speech-to-text acoustic misrecognitions of biblical
  /// words (e.g. Deepgram hearing "farmer mint" for "firmament").
  ///
  /// Deterministic and offline. Applied to the text that feeds the search
  /// engines (all tiers) — never to the verbatim transcript the operator
  /// sees, which must stay faithful to what was actually said.
  static String correctMisrecognitions(String text) {
    return text
        .toLowerCase()
        .replaceAll(
          RegExp(r'\bfarmer\s*mint\b|\bfarm\s*a\s*mint\b|\bfarma\s*ment\b'),
          'firmament',
        )
        .replaceAll(
          RegExp(r'\bmilk\s*is\s*a\s*deck\b|\bmel\s*keys\s*a\s*deck\b'),
          'melchizedek',
        )
        .replaceAll(RegExp(r'\bhave\s*a\s*cook\b'), 'habakkuk')
        .replaceAll(RegExp(r'\btester\s*mint\b'), 'testament')
        .replaceAll(RegExp(r'\bhallelu(?:jah|iah)\b'), 'alleluia')
        // "Jacob's so called face to face" ← "Jacob saw God face to face"
        // (Genesis 32:30). Guarded to the Jacob idiom so ordinary uses of
        // "so-called" in speech are left untouched.
        .replaceAll(
          RegExp(r"\bjacob'?s\s+so\s*-?\s*called\b"),
          'jacob saw god',
        );
  }

  static String normalizeSpokenWords(String text) {
    String s = correctMisrecognitions(text);

    // 1. Separate joined letters and numbers (e.g. "malachi310" -> "malachi 310", "john3:16" -> "john 3:16")
    s = s.replaceAllMapped(
      RegExp(r'([a-z]{3,})(\d+)'),
      (m) => '${m.group(1)} ${m.group(2)}',
    );

    // 2. Normalize punctuation & structural spoken keywords
    s = s
        .replaceAll(RegExp(r'[,;]'), ' ')
        .replaceAll(RegExp(r'\bfirst\b|\b1st\b'), '1')
        .replaceAll(RegExp(r'\bsecond\b|\b2nd\b'), '2')
        .replaceAll(RegExp(r'\bthird\b|\b3rd\b'), '3')
        .replaceAll(RegExp(r'\bfourth\b|\b4th\b'), '4')
        .replaceAll(RegExp(r'\bfifth\b|\b5th\b'), '5')
        .replaceAll(RegExp(r'\bchapter\b|\bchap\b|\bch\b\.?'), ' ')
        .replaceAll(RegExp(r'\bverses?\b|\bver\b\.?|\bv\b\.?'), ':')
        .replaceAll(
          RegExp(r'\bthrough\b|\bthru\b|\bto\b|\btill\b|\buntil\b'),
          '-',
        )
        .replaceAll(RegExp(r'\band\b'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ');

    // 3. Convert spoken word numbers (e.g. "three ten" -> "3 10", "twenty three" -> "23")
    s = _convertSpokenNumberWords(s);

    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String _convertSpokenNumberWords(String text) {
    final tens = {
      'twenty': 20,
      'thirty': 30,
      'forty': 40,
      'fourty': 40,
      'fifty': 50,
      'sixty': 60,
      'seventy': 70,
      'eighty': 80,
      'ninety': 90,
    };
    final units = {
      'zero': 0,
      'one': 1,
      'two': 2,
      'three': 3,
      'four': 4,
      'five': 5,
      'six': 6,
      'seven': 7,
      'eight': 8,
      'nine': 9,
      'ten': 10,
      'eleven': 11,
      'twelve': 12,
      'thirteen': 13,
      'fourteen': 14,
      'fifteen': 15,
      'sixteen': 16,
      'seventeen': 17,
      'eighteen': 18,
      'nineteen': 19,
    };

    String s = text;

    for (final t in tens.entries) {
      for (final u in units.entries) {
        if (u.value > 0 && u.value < 10) {
          final comp = t.value + u.value;
          s = s.replaceAll(RegExp('\\b${t.key}[-\\s]+${u.key}\\b'), '$comp');
        }
      }
      s = s.replaceAll(RegExp('\\b${t.key}\\b'), '${t.value}');
    }

    for (final u in units.entries) {
      s = s.replaceAll(RegExp('\\b${u.key}\\b'), '${u.value}');
    }

    s = s.replaceAllMapped(RegExp(r'\b(\d{1,2})\s*hundred\s*(\d{1,2})?\b'), (
      m,
    ) {
      final h = int.parse(m.group(1)!);
      final rest = m.group(2) != null ? int.parse(m.group(2)!) : 0;
      return '${h * 100 + rest}';
    });
    s = s.replaceAll(RegExp(r'\bhundred\b'), '100');

    return s;
  }

  static ({int chapter, int verseStart})? disambiguateChapterVerse(
    BibleBookMeta book,
    String digits,
  ) {
    if (digits.length == 3) {
      final ch1 = int.tryParse(digits.substring(0, 1)) ?? 0;
      final v1 = int.tryParse(digits.substring(1)) ?? 0;
      final ch2 = int.tryParse(digits.substring(0, 2)) ?? 0;
      final v2 = int.tryParse(digits.substring(2)) ?? 0;

      if (ch2 > book.chapters &&
          ch1 > 0 &&
          ch1 <= book.chapters &&
          v1 > 0 &&
          v1 <= 176) {
        return (chapter: ch1, verseStart: v1);
      }
      if (ch2 > 0 && ch2 <= book.chapters && v2 > 0 && v2 <= 176) {
        return (chapter: ch2, verseStart: v2);
      }
      if (ch1 > 0 && ch1 <= book.chapters && v1 > 0 && v1 <= 176) {
        return (chapter: ch1, verseStart: v1);
      }
    } else if (digits.length == 4) {
      final ch2 = int.tryParse(digits.substring(0, 2)) ?? 0;
      final v2 = int.tryParse(digits.substring(2)) ?? 0;
      if (ch2 > 0 && ch2 <= book.chapters && v2 > 0 && v2 <= 176) {
        return (chapter: ch2, verseStart: v2);
      }
      final ch1 = int.tryParse(digits.substring(0, 1)) ?? 0;
      final v3 = int.tryParse(digits.substring(1)) ?? 0;
      if (ch1 > 0 && ch1 <= book.chapters && v3 > 0 && v3 <= 176) {
        return (chapter: ch1, verseStart: v3);
      }
    } else if (digits.length == 5 || digits.length == 6) {
      final ch3 = int.tryParse(digits.substring(0, 3)) ?? 0;
      final v3 = int.tryParse(digits.substring(3)) ?? 0;
      if (ch3 > 0 && ch3 <= book.chapters && v3 > 0 && v3 <= 176) {
        return (chapter: ch3, verseStart: v3);
      }
    } else if (digits.length == 2) {
      final ch1 = int.tryParse(digits.substring(0, 1)) ?? 0;
      final v1 = int.tryParse(digits.substring(1, 2)) ?? 0;
      if (ch1 > 0 && ch1 <= book.chapters && v1 > 0 && v1 <= 176) {
        return (chapter: ch1, verseStart: v1);
      }
    }
    return null;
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
        final verseStart = match.group(3) != null
            ? int.tryParse(match.group(3)!) ?? 1
            : 1;
        final verseEnd = match.group(4) != null
            ? int.tryParse(match.group(4)!)
            : null;
        final hasExplicitVerse = match.group(3) != null;

        // Guard against fabricated references: a chapter beyond the book (or
        // an inverted range) doesn't exist in any translation, and accepting
        // it produced phantom verses like "Psalms 23:19" (Psalm 23 has 6).
        if (chapter < 1 || chapter > bookMeta.chapters) return null;
        if (verseEnd != null && verseEnd < verseStart) return null;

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

    final undelimitedMatch = RegExp(
      r'^(.+?)\s+(\d{2,6})$',
    ).firstMatch(normalized);
    if (undelimitedMatch != null) {
      final bookStr = undelimitedMatch.group(1)?.trim() ?? '';
      final digits = undelimitedMatch.group(2) ?? '';
      final bookMeta = findBook(bookStr);
      if (bookMeta != null) {
        final split = disambiguateChapterVerse(bookMeta, digits);
        if (split != null) {
          final ref = '${bookMeta.name} ${split.chapter}:${split.verseStart}';
          return ParsedReference(
            book: bookMeta.name,
            bookMeta: bookMeta,
            chapter: split.chapter,
            verseStart: split.verseStart,
            verseEnd: null,
            hasExplicitVerse: true,
            reference: ref,
          );
        }
      }
    }

    return null;
  }

  static List<DetectedCitation> detectBibleReferences(
    String? rawText, {
    BibleTestamentFilter testament = BibleTestamentFilter.all,
  }) {
    if (rawText == null || rawText.trim().isEmpty) return [];
    final text = normalizeSpokenWords(rawText);
    final List<DetectedCitation> detected = [];

    for (final book in kBibleBooks) {
      if (!testament.matchesBookIndex(book.index)) continue;
      for (final alias in book.aliases) {
        final escaped = RegExp.escape(alias);

        // 1. Standard explicit & spaced format: (e.g. "malachi 3:10", "malachi 3 10", "malachi 3:10-12")
        final regexStandard = RegExp(
          '\\b$escaped\\s*[:.,]?\\s*(\\d{1,3})(?:\\s*[:.,\\s]\\s*|\\s+)(\\d{1,3})(?:\\s*-\\s*(\\d{1,3}))?',
          caseSensitive: false,
        );

        for (final match in regexStandard.allMatches(text)) {
          final chapter = int.tryParse(match.group(1) ?? '') ?? 0;
          final verseStart = int.tryParse(match.group(2) ?? '') ?? 0;
          final verseEnd = match.group(3) != null
              ? int.tryParse(match.group(3)!)
              : null;

          if (chapter > 0 &&
              chapter <= book.chapters &&
              verseStart > 0 &&
              verseStart <= 176) {
            final verseRef = verseEnd != null
                ? '${book.name} $chapter:$verseStart-$verseEnd'
                : '${book.name} $chapter:$verseStart';

            if (!detected.any((d) => d.reference == verseRef)) {
              detected.add(
                DetectedCitation(
                  id: '${verseRef}_${DateTime.now().millisecondsSinceEpoch}',
                  reference: verseRef,
                  text: '',
                  time: DateTime.now().toLocal().toString().substring(11, 19),
                  matchedText: match.group(0) ?? '',
                ),
              );
            }
          }
        }

        // 2. Undelimited numeric format: (e.g. "malachi 310" -> Malachi 3:10)
        final regexUndelimited = RegExp(
          '\\b$escaped\\s*[:.,]?\\s*(\\d{2,6})\\b',
          caseSensitive: false,
        );

        for (final match in regexUndelimited.allMatches(text)) {
          final digits = match.group(1) ?? '';
          final split = disambiguateChapterVerse(book, digits);
          if (split != null) {
            final verseRef =
                '${book.name} ${split.chapter}:${split.verseStart}';
            if (!detected.any((d) => d.reference == verseRef)) {
              detected.add(
                DetectedCitation(
                  id: '${verseRef}_${DateTime.now().millisecondsSinceEpoch}',
                  reference: verseRef,
                  text: '',
                  time: DateTime.now().toLocal().toString().substring(11, 19),
                  matchedText: match.group(0) ?? '',
                ),
              );
            }
          }
        }

        // 3. Chapter-only format: (e.g. "leviticus 1" -> Leviticus 1:1)
        //    Only match if no more specific reference was already found for this
        //    book+chapter combination and the token following the chapter number
        //    is NOT a digit (so we don't re-match things already caught above).
        final regexChapterOnly = RegExp(
          '\\b$escaped\\s+(\\d{1,3})(?!\\s*[:.,\\s]\\d|\\d)',
          caseSensitive: false,
        );

        for (final match in regexChapterOnly.allMatches(text)) {
          final chapter = int.tryParse(match.group(1) ?? '') ?? 0;
          if (chapter > 0 && chapter <= book.chapters) {
            final verseRef = '${book.name} $chapter:1';
            if (!detected.any((d) => d.reference == verseRef)) {
              detected.add(
                DetectedCitation(
                  id: '${verseRef}_${DateTime.now().millisecondsSinceEpoch}',
                  reference: verseRef,
                  text: '',
                  time: DateTime.now().toLocal().toString().substring(11, 19),
                  matchedText: match.group(0) ?? '',
                ),
              );
            }
          }
        }
      }
    }
    return detected;
  }

  /// Detects Bible references across a sliding window of recent transcript
  /// segments. Segments are concatenated (space-joined) so that citations
  /// split across consecutive speech lines are still recognised.
  ///
  /// [recentSegments] should be the last N raw transcript strings (oldest
  /// first). A window of 3–5 segments is recommended.
  static List<DetectedCitation> detectBibleReferencesFromWindow(
    List<String> recentSegments, {
    BibleTestamentFilter testament = BibleTestamentFilter.all,
  }) {
    if (recentSegments.isEmpty) return [];

    final Set<String> seen = {};
    final List<DetectedCitation> results = [];

    // 1. Try each individual segment first (normal case).
    for (final seg in recentSegments) {
      for (final d in detectBibleReferences(seg, testament: testament)) {
        if (seen.add(d.reference)) results.add(d);
      }
    }

    // 2. Try the concatenated window to catch cross-line citations.
    final window = recentSegments.join(' ');
    for (final d in detectBibleReferences(window, testament: testament)) {
      if (seen.add(d.reference)) results.add(d);
    }

    // 3. Also try pairs of adjacent segments (book on one line, numbers on
    //    next) for extra robustness.
    for (int i = 0; i < recentSegments.length - 1; i++) {
      final pair = '${recentSegments[i]} ${recentSegments[i + 1]}';
      for (final d in detectBibleReferences(pair, testament: testament)) {
        if (seen.add(d.reference)) results.add(d);
      }
    }

    return results;
  }
}
