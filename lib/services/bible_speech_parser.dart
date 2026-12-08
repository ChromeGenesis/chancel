import '../models/bible_verse_counts.dart';
import '../models/models.dart';

class BibleSpeechParser {
  // ── Pre-compiled patterns ──────────────────────────────────────────────
  // Everything in this class runs per transcript line and per search query,
  // on the UI isolate. Compiling regexes per call is measurable waste, so
  // they are built exactly once here.

  static final RegExp _sentenceEnd = RegExp(
    r'[.!?]["'
    "'"
    r'”)]*\s*$',
  );

  static final RegExp _digitTail = RegExp(r'\d{1,3}\s*$', caseSensitive: false);

  static final RegExp _joinedLetterDigits = RegExp(r'([a-z]{3,})(\d+)');

  static final RegExp _whitespaceRun = RegExp(r'\s+');
  static final RegExp _numberedBookTail = RegExp(
    r'(?:\d|\b(?:one|two|three))\s+$',
  );
  static final RegExp _numberedBookName = RegExp(r'^[123]\s');
  static final RegExp _numberedBookAlias = RegExp(r'^[123]');
  static final RegExp _undelimitedReference = RegExp(r'^(.+?)\s+(\d{3,6})$');

  static final List<(RegExp, String)> _misrecognitions = [
    (
      RegExp(r'\bfarmer\s*mint\b|\bfarm\s*a\s*mint\b|\bfarma\s*ment\b'),
      'firmament',
    ),
    (
      RegExp(r'\bmilk\s*is\s*a\s*deck\b|\bmel\s*keys\s*a\s*deck\b'),
      'melchizedek',
    ),
    (RegExp(r'\bhave\s*a\s*cook\b'), 'habakkuk'),
    (RegExp(r'\btester\s*mint\b'), 'testament'),
    (RegExp(r'\bhallelu(?:jah|iah)\b'), 'alleluia'),
    // "Jacob's so called face to face" ← "Jacob saw God face to face"
    // (Genesis 32:30). Guarded to the Jacob idiom so ordinary uses of
    // "so-called" in speech are left untouched.
    (RegExp(r"\bjacob'?s\s+so\s*-?\s*called\b"), 'jacob saw god'),
  ];

  static final List<(RegExp, String)> _spokenKeywords = [
    (RegExp(r'[,;]'), ' '),
    (RegExp(r'\bfirst\b|\b1st\b'), '1'),
    (RegExp(r'\bsecond\b|\b2nd\b'), '2'),
    (RegExp(r'\bthird\b|\b3rd\b'), '3'),
    (RegExp(r'\bfourth\b|\b4th\b'), '4'),
    (RegExp(r'\bfifth\b|\b5th\b'), '5'),
    (RegExp(r'\bchapter\b|\bchap\b|\bch\b\.?'), ' '),
    (RegExp(r'\bverses?\b|\bver\b\.?|\bv\b\.?'), ':'),
    (RegExp(r'\bthrough\b|\bthru\b|\bto\b|\btill\b|\buntil\b'), '-'),
    (RegExp(r'\band\b'), ' '),
  ];

  static const Map<String, int> _tensWords = {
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

  static const Map<String, int> _unitWords = {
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

  static final RegExp _compoundNumbers = RegExp(
    r'\b(twenty|thirty|forty|fourty|fifty|sixty|seventy|eighty|ninety)'
    r'[-\s]+(one|two|three|four|five|six|seven|eight|nine)\b',
  );

  static final RegExp _tensWord = RegExp(
    r'\b(twenty|thirty|forty|fourty|fifty|sixty|seventy|eighty|ninety)\b',
  );

  static final RegExp _unitWord = RegExp(
    r'\b(zero|one|two|three|four|five|six|seven|eight|nine|ten|eleven|'
    r'twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen)\b',
  );

  static final RegExp _hundredsPhrase = RegExp(
    r'\b(\d{1,2})\s*hundred\s*(\d{1,2})?\b',
  );

  static final RegExp _hundredWord = RegExp(r'\bhundred\b');

  /// "Book C:V[-V]" style reference string (used by parseReferenceString).
  static final RegExp _refString = RegExp(
    r'^(.+?)\s+(\d+)(?:[:.,\s]+(\d+))?(?:\s*-\s*(\d+))?$',
  );

  /// Compact reference: the book (with its optional leading book number)
  /// glued straight onto the numbers — `jn316`, `jn3:16`, `ps23`, `1cor13:4`,
  /// `rom828`. Spaced forms can match too; the spaced paths simply win first.
  static final RegExp _compactRef = RegExp(
    r'^(\d?)\s*([a-z]{2,20})\s*(\d{1,3})(?:\s*[:.]\s*(\d{1,3}))?(?:\s*-\s*(\d{1,3}))?$',
    caseSensitive: false,
  );

  /// Pre-compiled reference patterns per book alias, in kBibleBooks order.
  /// detectBibleReferences runs on every finalized transcript line and used
  /// to recompile 2–3 regexes per alias (~66 books × several aliases) per
  /// call — the hottest waste in the speech pipeline. Built once, lazily.
  static List<
    ({
      BibleBookMeta book,
      RegExp standard,
      RegExp undelimited,
      RegExp chapterOnly,
    })
  >?
  _aliasPatterns;

  static List<
    ({
      BibleBookMeta book,
      RegExp standard,
      RegExp undelimited,
      RegExp chapterOnly,
    })
  >
  get _refPatterns {
    var patterns = _aliasPatterns;
    if (patterns == null) {
      patterns = [
        for (final book in kBibleBooks)
          for (final alias in book.aliases)
            (
              book: book,
              standard: RegExp(
                '\\b${RegExp.escape(alias)}\\s*[:.,]?\\s*(\\d{1,3})(?:\\s*[:.,\\s]\\s*|\\s+)(\\d{1,3})(?:\\s*-\\s*(\\d{1,3}))?',
                caseSensitive: false,
              ),
              undelimited: RegExp(
                '\\b${RegExp.escape(alias)}\\s*[:.,]?\\s*(\\d{3,6})\\b(?!\\s*[:.,]\\s*\\d|\\d)',
                caseSensitive: false,
              ),
              chapterOnly: RegExp(
                '\\b${RegExp.escape(alias)}\\s+(\\d{1,3})(?!\\s*[:.,]?\\s*\\d|\\d)',
                caseSensitive: false,
              ),
            ),
      ];
      _aliasPatterns = patterns;
    }
    return patterns;
  }

  static BibleBookMeta? findBook(String? nameOrAlias) {
    if (nameOrAlias == null || nameOrAlias.trim().isEmpty) return null;
    final clean = nameOrAlias.trim().toLowerCase();
    final prefixMatches = <BibleBookMeta>{};
    for (final book in kBibleBooks) {
      final names = [
        book.name,
        book.abbrev,
        ...book.aliases,
      ].map((n) => n.toLowerCase()).toList();
      if (names.contains(clean)) return book;
      // A half-typed name ("psal" while reaching for "psalm") is still the
      // book when exactly one book matches the prefix. Ambiguous prefixes
      // ("jo") stay unresolved rather than guessing.
      if (clean.length >= 2 && names.any((n) => n.startsWith(clean))) {
        prefixMatches.add(book);
      }
    }
    if (prefixMatches.length == 1) return prefixMatches.first;
    return null;
  }

  /// A bare book alias ("John") must not fire when the text actually names a
  /// numbered book ("1 John"): both books carry the "john" alias.
  static bool _isNumberedBookLeak(
    String text,
    int matchStart,
    BibleBookMeta book,
  ) {
    final before = text.substring(0, matchStart).toLowerCase();
    final number = _numberedBookTail.firstMatch(before);
    if (number == null) return false;
    final token = number.group(0)!.trim();
    const numbered = {'1', '2', '3', 'one', 'two', 'three'};
    if (!numbered.contains(token)) return false;
    final bookIsNumbered =
        _numberedBookName.hasMatch(book.name) ||
        book.aliases.any(_numberedBookAlias.hasMatch);
    return !bookIsNumbered;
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
    if (!_sentenceEnd.hasMatch(t)) {
      return true;
    }

    // 2. Short line ending in a number → likely the tail of a split
    //    reference (e.g. "verse 22", "3 10") that needs the book/verse from
    //    the preceding line to make sense.
    if (t.length <= 30 && _digitTail.hasMatch(t)) {
      return true;
    }

    return false;
  }

  /// Small insertion-order memo caches for the pure string→string passes.
  /// The same transcript is corrected/normalized 3–5× per utterance (window
  /// join, detectCitations, normalizeSpokenWords, correctLines); results are
  /// deterministic, so a bounded LRU (oldest key evicted) is safe.
  static const int _normalizeCacheCap = 64;
  static final Map<String, String> _correctCache = {};
  static final Map<String, String> _normalizeCache = {};

  static String _memoized(
    Map<String, String> cache,
    String input,
    String Function(String) compute,
  ) {
    final cached = cache[input];
    if (cached != null) {
      // Move-to-back for LRU ordering.
      cache.remove(input);
      cache[input] = cached;
      return cached;
    }
    final result = compute(input);
    if (cache.length >= _normalizeCacheCap) {
      cache.remove(cache.keys.first);
    }
    cache[input] = result;
    return result;
  }

  /// Corrects common speech-to-text acoustic misrecognitions of biblical
  /// words (e.g. Deepgram hearing "farmer mint" for "firmament").
  ///
  /// Deterministic and offline. Applied to the text that feeds the search
  /// engines (all tiers) — never to the verbatim transcript the operator
  /// sees, which must stay faithful to what was actually said.
  static String correctMisrecognitions(String text) {
    return _memoized(_correctCache, text, _correctMisrecognitionsUncached);
  }

  static String _correctMisrecognitionsUncached(String text) {
    String s = text.toLowerCase();
    for (final (pattern, replacement) in _misrecognitions) {
      s = s.replaceAll(pattern, replacement);
    }
    return s;
  }

  static String normalizeSpokenWords(String text) {
    return _memoized(_normalizeCache, text, _normalizeSpokenWordsUncached);
  }

  static String _normalizeSpokenWordsUncached(String text) {
    String s = correctMisrecognitions(text);

    // 1. Separate joined letters and numbers (e.g. "malachi310" -> "malachi 310", "john3:16" -> "john 3:16")
    s = s.replaceAllMapped(
      _joinedLetterDigits,
      (m) => '${m.group(1)} ${m.group(2)}',
    );

    // 2. Normalize punctuation & structural spoken keywords
    for (final (pattern, replacement) in _spokenKeywords) {
      s = s.replaceAll(pattern, replacement);
    }
    s = s.replaceAll(_whitespaceRun, ' ');

    // 3. Convert spoken word numbers (e.g. "three ten" -> "3 10", "twenty three" -> "23")
    s = _convertSpokenNumberWords(s);

    return s.replaceAll(_whitespaceRun, ' ').trim();
  }

  static String _convertSpokenNumberWords(String text) {
    // "twenty three" -> "23" (compound first, so bare-word passes can't
    // split it); then bare tens, bare units, hundreds phrases.
    String s = text.replaceAllMapped(_compoundNumbers, (m) {
      final tens = _tensWords[m.group(1)!]!;
      final units = _unitWords[m.group(2)!]!;
      return '${tens + units}';
    });
    s = s.replaceAllMapped(_tensWord, (m) => '${_tensWords[m.group(1)!]}');
    s = s.replaceAllMapped(_unitWord, (m) => '${_unitWords[m.group(1)!]}');
    s = s.replaceAllMapped(_hundredsPhrase, (m) {
      final h = int.parse(m.group(1)!);
      final rest = m.group(2) != null ? int.parse(m.group(2)!) : 0;
      // The trailing \s* may have been consumed when there is no "and N"
      // tail; keep the separator so "one hundred years" stays two tokens.
      return '${h * 100 + rest}${m.group(2) == null ? ' ' : ''}';
    });
    s = s.replaceAll(_hundredWord, '100');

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

  static int _maxVerse(BibleBookMeta book, int chapter) =>
      kVerseCounts['${book.index}:$chapter'] ?? 176;

  static ParsedReference? parseReferenceString(String? refStr) {
    if (refStr == null || refStr.trim().isEmpty) return null;
    final normalized = normalizeSpokenWords(refStr);

    final match = _refString.firstMatch(normalized);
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
        //
        // These guards FALL THROUGH instead of returning null: an
        // out-of-range chapter is exactly what a glued number looks like
        // ("john316" normalizes to "john 316", which _refString reads as
        // chapter 316), and the compact/undelimited passes below are the ones
        // that can still make sense of it.
        final maxVerse = _maxVerse(bookMeta, chapter);
        if (chapter >= 1 &&
            chapter <= bookMeta.chapters &&
            verseStart >= 1 &&
            verseStart <= maxVerse &&
            (verseEnd == null ||
                (verseEnd >= verseStart && verseEnd <= maxVerse))) {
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
    }

    // Compact shorthand (`jn316`, `ps23`, `1cor13:4`): no space between the
    // book and the numbers. Typed references are the last mile of search — an
    // operator who types `jn316` means John 3:16 and should not have to know
    // where the space goes. Short aliases are the reason this cannot lean on
    // normalizeSpokenWords, which only splits 3+ letters from digits.
    final compact = _parseCompactReference(normalized);
    if (compact != null) return compact;

    final undelimitedMatch = _undelimitedReference.firstMatch(normalized);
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

  /// Resolves the compact shapes matched by [_compactRef]. Returns null when
  /// the text names no book or the numbers cannot exist in that book.
  ///
  /// Chapter/verse split: an explicit `:` always wins; otherwise 1–2 digits
  /// are a chapter (`ps23` = Psalm 23, matching how the spaced form reads a
  /// bare number) and 3+ digits are disambiguated with the book's chapter
  /// count deciding (`jn316` = John 3:16, `rom828` = Romans 8:28).
  static ParsedReference? _parseCompactReference(String normalized) {
    final match = _compactRef.firstMatch(normalized.trim());
    if (match == null) return null;

    final digits = match.group(3)!;
    final explicitVerse = match.group(4);
    final rangeEnd = match.group(5);
    final prefix = match.group(1) ?? '';
    final letters = match.group(2)!;
    final bookMeta =
        findBook('$prefix$letters') ?? findBook('$prefix $letters');
    if (bookMeta == null) return null;

    int? chapter;
    var verseStart = 1;
    int? verseEnd;

    if (explicitVerse != null) {
      chapter = int.tryParse(digits);
      verseStart = int.tryParse(explicitVerse) ?? 1;
      if (rangeEnd != null) verseEnd = int.tryParse(rangeEnd);
    } else if (digits.length <= 2) {
      chapter = int.tryParse(digits);
    } else {
      final split = disambiguateChapterVerse(bookMeta, digits);
      if (split == null) return null;
      chapter = split.chapter;
      verseStart = split.verseStart;
    }

    if (chapter == null || chapter < 1 || chapter > bookMeta.chapters) {
      return null;
    }
    final maxVerse = _maxVerse(bookMeta, chapter);
    if (verseStart < 1 || verseStart > maxVerse) return null;
    if (verseEnd != null && (verseEnd < verseStart || verseEnd > maxVerse)) {
      return null;
    }

    final hasExplicitVerse = explicitVerse != null || digits.length > 2;
    final ref = verseEnd != null
        ? '${bookMeta.name} $chapter:$verseStart-$verseEnd'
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

  static List<DetectedCitation> detectBibleReferences(
    String? rawText, {
    BibleTestamentFilter testament = BibleTestamentFilter.all,
  }) {
    if (rawText == null || rawText.trim().isEmpty) return [];
    final text = normalizeSpokenWords(rawText);
    final List<DetectedCitation> detected = [];

    for (final pattern in _refPatterns) {
      final book = pattern.book;
      if (!testament.matchesBookIndex(book.index)) continue;

      // 1. Standard explicit & spaced format: (e.g. "malachi 3:10", "malachi 3 10", "malachi 3:10-12")
      for (final match in pattern.standard.allMatches(text)) {
        if (_isNumberedBookLeak(text, match.start, book)) continue;
        final chapter = int.tryParse(match.group(1) ?? '') ?? 0;
        final verseStart = int.tryParse(match.group(2) ?? '') ?? 0;
        final verseEnd = match.group(3) != null
            ? int.tryParse(match.group(3)!)
            : null;

        final maxVerse = _maxVerse(book, chapter);
        if (chapter > 0 &&
            chapter <= book.chapters &&
            verseStart > 0 &&
            verseStart <= maxVerse &&
            (verseEnd == null ||
                (verseEnd >= verseStart && verseEnd <= maxVerse))) {
          final verseRef = verseEnd != null
              ? '${book.name} $chapter:$verseStart-$verseEnd'
              : '${book.name} $chapter:$verseStart';

          if (!detected.any((d) => d.reference == verseRef)) {
            detected.add(
              DetectedCitation(
                id: '${verseRef}_${DateTime.now().millisecondsSinceEpoch}',
                reference: verseRef,
                text: '',
                time: formatClock(DateTime.now()),
                matchedText: match.group(0) ?? '',
              ),
            );
          }
        }
      }

      // 2. Undelimited numeric format: (e.g. "malachi 310" -> Malachi 3:10)
      for (final match in pattern.undelimited.allMatches(text)) {
        if (_isNumberedBookLeak(text, match.start, book)) continue;
        final digits = match.group(1) ?? '';
        final split = disambiguateChapterVerse(book, digits);
        if (split != null) {
          final verseRef = '${book.name} ${split.chapter}:${split.verseStart}';
          if (!detected.any((d) => d.reference == verseRef)) {
            detected.add(
              DetectedCitation(
                id: '${verseRef}_${DateTime.now().millisecondsSinceEpoch}',
                reference: verseRef,
                text: '',
                time: formatClock(DateTime.now()),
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
      for (final match in pattern.chapterOnly.allMatches(text)) {
        if (_isNumberedBookLeak(text, match.start, book)) continue;
        final chapter = int.tryParse(match.group(1) ?? '') ?? 0;
        if (chapter > 0 && chapter <= book.chapters) {
          final verseRef = '${book.name} $chapter:1';
          if (!detected.any((d) => d.reference == verseRef)) {
            detected.add(
              DetectedCitation(
                id: '${verseRef}_${DateTime.now().millisecondsSinceEpoch}',
                reference: verseRef,
                text: '',
                time: formatClock(DateTime.now()),
                matchedText: match.group(0) ?? '',
              ),
            );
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
  ///
  /// Runs the full detection exactly once, on the joined window: every
  /// per-segment and adjacent-pair text is a contiguous substring of that
  /// join, so re-running the ~20 normalizations + ~280 alias regexes per
  /// segment/pair only re-scanned text already covered (N+2 full sweeps per
  /// utterance). Callers dedupe references downstream, so the collapsed
  /// passes cost nothing but CPU.
  static List<DetectedCitation> detectBibleReferencesFromWindow(
    List<String> recentSegments, {
    BibleTestamentFilter testament = BibleTestamentFilter.all,
  }) {
    if (recentSegments.isEmpty) return [];

    final window = recentSegments.join(' ');
    return detectBibleReferences(window, testament: testament);
  }
}
