// lib/services/aho_corasick_spotter.dart
//
// O(L) multi-pattern streaming spotter for Bible book names and high-signal
// verse key-phrases. Sits in the fast path before the regex and inverted-index
// tiers: when a confident match is found the downstream expensive layers can
// be skipped entirely.
//
// Architecture:
//  - AhoCorasickAutomaton  : trie + failure links, built once at warm-up.
//  - FuzzyBookMatcher      : Levenshtein ≤ 2 for tokens that resemble book
//                            names but didn't match an exact AC pattern.
//  - AhoCorasickSpotter    : public façade; call build() once, scan() per utterance.

import '../models/models.dart';
import 'bible_speech_parser.dart';
import 'logger.dart';

// ─── Result types ────────────────────────────────────────────────────────────

enum SpotterMatchKind {
  /// Exact match of a canonical book name or alias.
  exactBook,

  /// Levenshtein-fuzzy match of a book name (edit distance 1–2).
  fuzzyBook,

  /// Fully resolved verse reference (book + chapter/verse numbers).
  verseRef,

  /// Famous key-phrase from scripture (e.g. "for god so loved").
  keyPhrase,
}

class SpotterMatch {
  /// Canonical book name (e.g. "John"), or null when kind == keyPhrase and
  /// the book cannot be determined from the phrase alone.
  final String? bookName;

  /// Fully resolved "Book C:V" string when chapter/verse were extracted; null
  /// when only a book (or an unresolvable phrase) was matched.
  final String? verseRef;

  /// 0.0–1.0 evidence weight consumed by HypothesisTracker.
  final double score;

  final SpotterMatchKind kind;

  /// The raw substring in the utterance that triggered this match.
  final String matchedText;

  const SpotterMatch({
    this.bookName,
    this.verseRef,
    required this.score,
    required this.kind,
    required this.matchedText,
  });
}

// ─── Aho-Corasick internals ──────────────────────────────────────────────────

class _AcNode {
  final Map<int, _AcNode> children = {};
  _AcNode? failure;

  /// Non-null when this node terminates a pattern.
  _PatternInfo? output;

  /// Suffix output link (for patterns that are suffixes of longer ones).
  _PatternInfo? suffixOutput;
}

class _PatternInfo {
  final String pattern;
  final int metaIndex;
  final SpotterMatchKind kind;

  const _PatternInfo(this.pattern, this.metaIndex, this.kind);
}

class _AcHit {
  /// Inclusive end index in the scanned text.
  final int endIndex;
  final _PatternInfo pattern;

  const _AcHit(this.endIndex, this.pattern);
}

class _AhoCorasickAutomaton {
  final _AcNode _root = _AcNode();
  bool _built = false;

  void addPattern(String pattern, int metaIndex, SpotterMatchKind kind) {
    var node = _root;
    for (final char in pattern.codeUnits) {
      node = node.children.putIfAbsent(char, _AcNode.new);
    }
    node.output ??= _PatternInfo(pattern, metaIndex, kind);
  }

  /// Builds failure and suffix-output links. Call once after all addPattern().
  void buildFailureLinks() {
    if (_built) return;
    _built = true;
    final queue = <_AcNode>[];

    for (final child in _root.children.values) {
      child.failure = _root;
      queue.add(child);
    }

    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      for (final entry in current.children.entries) {
        final char = entry.key;
        final child = entry.value;

        var failure = current.failure!;
        while (failure != _root && !failure.children.containsKey(char)) {
          failure = failure.failure!;
        }
        child.failure = failure.children[char] ?? _root;
        if (child.failure == child) child.failure = _root;

        child.suffixOutput =
            child.failure!.output ?? child.failure!.suffixOutput;

        queue.add(child);
      }
    }
  }

  /// Scans [text] (pre-lowercased) and returns all pattern hits.
  List<_AcHit> search(String text) {
    final hits = <_AcHit>[];
    var node = _root;

    for (int i = 0; i < text.length; i++) {
      final char = text.codeUnitAt(i);

      while (node != _root && !node.children.containsKey(char)) {
        node = node.failure!;
      }
      node = node.children[char] ?? _root;

      if (node.output != null) {
        hits.add(_AcHit(i, node.output!));
      }
      var suffix = node.suffixOutput;
      if (suffix != null) {
        hits.add(_AcHit(i, suffix));
      }
    }
    return hits;
  }
}

// ─── Fuzzy Levenshtein book matcher ─────────────────────────────────────────

class _FuzzyBookHit {
  final BibleBookMeta book;
  final int editDistance;
  final String token;

  const _FuzzyBookHit(this.book, this.editDistance, this.token);
}

abstract final class _FuzzyBookMatcher {
  static final RegExp _digit = RegExp(r'\d');

  static int _maxDistance(String token) => token.length > 6 ? 2 : 1;

  // Precomputed (book, lowercased alias) pairs — the books list is a compile
  // constant, so lowercasing every alias once beats re-trimming/lowering all
  // ~280 aliases for every unmatched token.
  static List<BibleBookMeta>? _cachedFor;
  static List<(BibleBookMeta book, String alias)> _aliasIndex = const [];

  static List<(BibleBookMeta book, String alias)> _lowercasedAliases(
    List<BibleBookMeta> books,
  ) {
    if (!identical(_cachedFor, books)) {
      _aliasIndex = [
        for (final b in books)
          for (final a in b.aliases) (b, a.trim().toLowerCase()),
      ];
      _cachedFor = books;
    }
    return _aliasIndex;
  }

  /// Returns the best fuzzy match for [token], or null when nothing is
  /// close enough. Only tokens ≥ 5 chars without digits are considered.
  static _FuzzyBookHit? bestMatch(String token, List<BibleBookMeta> books) {
    if (token.length < 5) return null;
    if (token.contains(_digit)) return null;

    final maxDist = _maxDistance(token);
    _FuzzyBookHit? best;

    for (final (book, trimAlias) in _lowercasedAliases(books)) {
      if ((trimAlias.length - token.length).abs() > maxDist) continue;
      final d = _levenshtein(token, trimAlias, cap: maxDist);
      if (d <= maxDist && (best == null || d < best.editDistance)) {
        best = _FuzzyBookHit(book, d, token);
      }
    }
    return best;
  }

  /// Standard 2-row DP Levenshtein, capped at [cap] for early exit.
  static int _levenshtein(String a, String b, {required int cap}) {
    final n = a.length;
    final m = b.length;
    if ((n - m).abs() > cap) return cap + 1;

    var prev = List<int>.generate(m + 1, (i) => i);
    var curr = List<int>.filled(m + 1, 0);

    for (int i = 1; i <= n; i++) {
      curr[0] = i;
      int rowMin = curr[0];
      for (int j = 1; j <= m; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        curr[j] = _min3(curr[j - 1] + 1, prev[j] + 1, prev[j - 1] + cost);
        if (curr[j] < rowMin) rowMin = curr[j];
      }
      if (rowMin > cap) return cap + 1;
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }
    return prev[m];
  }

  static int _min3(int a, int b, int c) =>
      a < b ? (a < c ? a : c) : (b < c ? b : c);
}

// ─── Public façade ───────────────────────────────────────────────────────────

/// Key-phrase table used by the AC automaton.
///
/// Sourced from the `bible_topics` curated catalog's highest-confidence
/// entries plus universally recognised verse openings. Lowercase; word
/// boundaries are enforced at scan time.
///
/// Best-practice scope (v1): include famous verse-opening phrases because they
/// appear frequently in sermons with exact wording and provide the highest
/// signal-to-noise for auto-projection.
const List<(String phrase, String verseRef)> kHighSignalKeyPhrases = [
  // ── John ────────────────────────────────────────────────────────────
  ('for god so loved the world', 'John 3:16'),
  ('god so loved the world', 'John 3:16'),
  ('i am the way the truth and the life', 'John 14:6'),
  ('i am the resurrection and the life', 'John 11:25'),
  ('the truth shall make you free', 'John 8:32'),
  ('the truth will set you free', 'John 8:32'),
  // ── Psalms ──────────────────────────────────────────────────────────
  ('the lord is my shepherd', 'Psalms 23:1'),
  ('yea though i walk through the valley', 'Psalms 23:4'),
  ('be still and know that i am god', 'Psalms 46:10'),
  ('the lord is my light and my salvation', 'Psalms 27:1'),
  ('delight yourself in the lord', 'Psalms 37:4'),
  // ── Proverbs ────────────────────────────────────────────────────────
  ('trust in the lord with all your heart', 'Proverbs 3:5'),
  ('lean not on your own understanding', 'Proverbs 3:5'),
  // ── Romans ──────────────────────────────────────────────────────────
  ('all things work together for good', 'Romans 8:28'),
  ('the wages of sin is death', 'Romans 6:23'),
  ('if god be for us who can be against us', 'Romans 8:31'),
  // ── Philippians ─────────────────────────────────────────────────────
  ('i can do all things through christ', 'Philippians 4:13'),
  ('the peace of god which passes all understanding', 'Philippians 4:7'),
  // ── 1 Corinthians ───────────────────────────────────────────────────
  ('love is patient', '1 Corinthians 13:4'),
  ('love is patient love is kind', '1 Corinthians 13:4'),
  ('love never fails', '1 Corinthians 13:8'),
  // ── Hebrews ─────────────────────────────────────────────────────────
  ('faith is the substance of things hoped for', 'Hebrews 11:1'),
  ('faith without works is dead', 'James 2:26'),
  // ── Matthew ─────────────────────────────────────────────────────────
  ('ask and it shall be given', 'Matthew 7:7'),
  ('seek and you shall find', 'Matthew 7:7'),
  ('knock and the door shall be opened', 'Matthew 7:7'),
  ('blessed are the pure in heart', 'Matthew 5:8'),
  ('blessed are the peacemakers', 'Matthew 5:9'),
  ('blessed are the meek', 'Matthew 5:5'),
  ('come unto me all ye that labour', 'Matthew 11:28'),
  // ── Genesis ─────────────────────────────────────────────────────────
  ('in the beginning god created', 'Genesis 1:1'),
  // ── Isaiah ──────────────────────────────────────────────────────────
  ('no weapon formed against me', 'Isaiah 54:17'),
  ('no weapon formed against you', 'Isaiah 54:17'),
  ('they that wait upon the lord', 'Isaiah 40:31'),
  // ── Nehemiah / Jeremiah ─────────────────────────────────────────────
  ('the joy of the lord is your strength', 'Nehemiah 8:10'),
  ('i know the plans i have for you', 'Jeremiah 29:11'),
  // ── 1 John ──────────────────────────────────────────────────────────
  ('greater is he that is in me', '1 John 4:4'),
];

class AhoCorasickSpotter {
  AhoCorasickSpotter._();

  static AhoCorasickSpotter? _instance;

  late final _AhoCorasickAutomaton _bookAc;
  late final _AhoCorasickAutomaton _phraseAc;

  // Parallel metadata arrays indexed by metaIndex in _PatternInfo.
  late final List<BibleBookMeta> _bookMeta;
  late final List<(String phrase, String verseRef)> _phraseMeta;
  late final List<BibleBookMeta> _allBooks;
  late final Map<String, Set<int>> _exactTokenBooks;

  // Evidence score constants
  static const double _scoreExactBook = 0.80;
  static const double _scoreFuzzyBookDist1 = 0.65;
  static const double _scoreFuzzyBookDist2 = 0.45;
  static const double _scoreVerseRef = 1.00;
  static const double _scoreKeyPhrase = 0.90;
  static const double _scoreVerseRefFuzzyBonus = 0.15;

  // Pre-compiled normalization/scan patterns — _scan runs on every utterance
  // and used to recompile these per call (once per token in the fuzzy loop).
  static final RegExp _nonWordChars = RegExp(r'[^a-z0-9\s]');
  static final RegExp _whitespaceRun = RegExp(r'\s+');
  static final RegExp _anyDigit = RegExp(r'\d');
  static final RegExp _afterBookVerseRef = RegExp(
    r'^(?:chapter\s+)?(\d{1,3})(?:\s*[:.\s]\s*(?:verse\s+)?(\d{1,3}))?',
    caseSensitive: false,
  );

  /// Builds the automaton from [books] and [keyPhrases]. Idempotent — only
  /// runs on the first call. Should be invoked from
  /// [BibleEngine.preWarmTranslations] so the automaton is ready before the
  /// first utterance arrives.
  static void build(
    List<BibleBookMeta> books,
    List<(String phrase, String verseRef)> keyPhrases,
  ) {
    if (_instance != null) return;
    final spotter = AhoCorasickSpotter._();

    // ── Book name automaton ──────────────────────────────────────────────
    spotter._bookAc = _AhoCorasickAutomaton();
    spotter._bookMeta = [];

    for (final book in books) {
      // Canonical name
      final nameIdx = spotter._bookMeta.length;
      spotter._bookMeta.add(book);
      spotter._bookAc.addPattern(
        book.name.toLowerCase(),
        nameIdx,
        SpotterMatchKind.exactBook,
      );
      // All aliases
      for (final alias in book.aliases) {
        final al = alias.toLowerCase().trim();
        if (al.length < 2) continue;
        final aliasIdx = spotter._bookMeta.length;
        spotter._bookMeta.add(book);
        spotter._bookAc.addPattern(al, aliasIdx, SpotterMatchKind.exactBook);
      }
    }
    spotter._bookAc.buildFailureLinks();

    // ── Key-phrase automaton ─────────────────────────────────────────────
    spotter._phraseAc = _AhoCorasickAutomaton();
    spotter._phraseMeta = List.of(keyPhrases);
    for (int i = 0; i < keyPhrases.length; i++) {
      spotter._phraseAc.addPattern(
        keyPhrases[i].$1.toLowerCase(),
        i,
        SpotterMatchKind.keyPhrase,
      );
    }
    spotter._phraseAc.buildFailureLinks();

    spotter._allBooks = List.of(books);
    // Lowercased token → book indices, built once so the fuzzy pass can skip
    // already-exact tokens without re-lowercasing every book name/alias per
    // token per utterance.
    final exactTokenBooks = <String, Set<int>>{};
    for (final b in spotter._allBooks) {
      final idx = b.index;
      final names = [b.name, ...b.aliases];
      for (final n in names) {
        exactTokenBooks
            .putIfAbsent(n.toLowerCase().trim(), () => <int>{})
            .add(idx);
      }
    }
    spotter._exactTokenBooks = exactTokenBooks;
    _instance = spotter;

    Logger.info(
      'AhoCorasickSpotter built: '
      '${spotter._bookMeta.length} book patterns, '
      '${keyPhrases.length} key-phrase patterns.',
    );
  }

  /// Whether the automaton is ready for scanning.
  static bool get isReady => _instance != null;

  /// Scans a finalised Deepgram utterance and returns all matches sorted by
  /// descending score. Returns an empty list when [build] has not yet been
  /// called — the existing pipeline handles detection as a fallback.
  static List<SpotterMatch> scan(
    String utterance, {
    BibleTestamentFilter testament = BibleTestamentFilter.all,
  }) {
    final inst = _instance;
    if (inst == null) return [];
    return inst._scan(utterance, testament: testament);
  }

  List<SpotterMatch> _scan(
    String utterance, {
    required BibleTestamentFilter testament,
  }) {
    // Normalise for matching. The verbatim transcript is never touched.
    final normalized = BibleSpeechParser.correctMisrecognitions(utterance)
        .toLowerCase()
        .replaceAll(_nonWordChars, ' ')
        .replaceAll(_whitespaceRun, ' ')
        .trim();

    final results = <SpotterMatch>[];
    final seenRefs = <String>{};
    final matchedBookIndices = <int>{};

    // ── 1. Key-phrase scan (highest confidence) ──────────────────────────
    final phraseHits = _phraseAc.search(normalized);
    for (final hit in phraseHits) {
      final meta = _phraseMeta[hit.pattern.metaIndex];
      final verseRef = meta.$2;
      if (seenRefs.contains(verseRef)) continue;

      final patternLen = hit.pattern.pattern.length;
      final startIdx = hit.endIndex - patternLen + 1;
      if (!_wordBoundaryOk(normalized, startIdx, hit.endIndex)) continue;

      final parsed = BibleSpeechParser.parseReferenceString(verseRef);
      if (parsed != null &&
          !testament.matchesBookIndex(parsed.bookMeta.index)) {
        continue;
      }

      seenRefs.add(verseRef);
      if (parsed != null) matchedBookIndices.add(parsed.bookMeta.index);

      results.add(
        SpotterMatch(
          bookName: parsed?.book,
          verseRef: verseRef,
          score: _scoreKeyPhrase,
          kind: SpotterMatchKind.keyPhrase,
          matchedText: meta.$1,
        ),
      );
    }

    // ── 2. Book name scan ────────────────────────────────────────────────
    final bookHits = _bookAc.search(normalized);
    for (final hit in bookHits) {
      final book = _bookMeta[hit.pattern.metaIndex];
      if (!testament.matchesBookIndex(book.index)) continue;
      if (matchedBookIndices.contains(book.index)) continue;

      final patternLen = hit.pattern.pattern.length;
      final startIdx = hit.endIndex - patternLen + 1;
      if (!_wordBoundaryOk(normalized, startIdx, hit.endIndex)) continue;

      matchedBookIndices.add(book.index);

      final afterHit = hit.endIndex + 1 < normalized.length
          ? normalized.substring(hit.endIndex + 1).trimLeft()
          : '';
      final verseRef = _tryExtractVerseRef(book, afterHit);
      final refKey = verseRef ?? book.name;
      if (seenRefs.contains(refKey)) continue;
      seenRefs.add(refKey);

      if (verseRef != null) {
        results.add(
          SpotterMatch(
            bookName: book.name,
            verseRef: verseRef,
            score: _scoreVerseRef,
            kind: SpotterMatchKind.verseRef,
            matchedText: hit.pattern.pattern,
          ),
        );
      } else {
        results.add(
          SpotterMatch(
            bookName: book.name,
            verseRef: null,
            score: _scoreExactBook,
            kind: SpotterMatchKind.exactBook,
            matchedText: hit.pattern.pattern,
          ),
        );
      }
    }

    // ── 3. Fuzzy fallback for unmatched book-like tokens ─────────────────
    final tokens = normalized.split(_whitespaceRun);
    for (int ti = 0; ti < tokens.length; ti++) {
      final token = tokens[ti];
      if (token.length < 5) continue;
      if (token.contains(_anyDigit)) continue;

      // Skip tokens already resolved by the exact automaton.
      final exactBooks = _exactTokenBooks[token];
      if (exactBooks != null &&
          matchedBookIndices.any(exactBooks.contains)) {
        continue;
      }

      final fuzzyHit = _FuzzyBookMatcher.bestMatch(token, _allBooks);
      if (fuzzyHit == null) continue;
      if (!testament.matchesBookIndex(fuzzyHit.book.index)) continue;
      if (matchedBookIndices.contains(fuzzyHit.book.index)) continue;

      matchedBookIndices.add(fuzzyHit.book.index);

      final afterTokens =
          ti + 1 < tokens.length ? tokens.sublist(ti + 1).join(' ') : '';
      final verseRef = _tryExtractVerseRef(fuzzyHit.book, afterTokens);
      final refKey = verseRef ?? fuzzyHit.book.name;
      if (seenRefs.contains(refKey)) continue;
      seenRefs.add(refKey);

      final baseScore = fuzzyHit.editDistance == 1
          ? _scoreFuzzyBookDist1
          : _scoreFuzzyBookDist2;

      if (verseRef != null) {
        results.add(
          SpotterMatch(
            bookName: fuzzyHit.book.name,
            verseRef: verseRef,
            score: (baseScore + _scoreVerseRefFuzzyBonus).clamp(0.0, 1.0),
            kind: SpotterMatchKind.verseRef,
            matchedText: token,
          ),
        );
      } else {
        results.add(
          SpotterMatch(
            bookName: fuzzyHit.book.name,
            verseRef: null,
            score: baseScore,
            kind: SpotterMatchKind.fuzzyBook,
            matchedText: token,
          ),
        );
      }
    }

    results.sort((a, b) => b.score.compareTo(a.score));
    return results;
  }

  /// Attempts to parse a chapter and optional verse from [afterBook] — the
  /// text immediately following a matched book name. Returns "Book C:V" or
  /// "Book C:1" on success, null when no number follows.
  static String? _tryExtractVerseRef(BibleBookMeta book, String afterBook) {
    if (afterBook.isEmpty) return null;

    final m = _afterBookVerseRef.firstMatch(afterBook.trimLeft());
    if (m == null) return null;

    final chapter = int.tryParse(m.group(1) ?? '');
    if (chapter == null || chapter < 1 || chapter > book.chapters) return null;

    final verse = m.group(2) != null ? int.tryParse(m.group(2)!) : null;
    if (verse != null && verse > 0 && verse <= 176) {
      return '${book.name} $chapter:$verse';
    }
    return '${book.name} $chapter:1';
  }

  /// Returns true when the AC match at [startIdx..endIdx] sits on a word
  /// boundary — i.e. not surrounded by alphabetic characters.
  static bool _wordBoundaryOk(String text, int startIdx, int endIdx) {
    if (startIdx > 0 && _isAlpha(text.codeUnitAt(startIdx - 1))) return false;
    if (endIdx + 1 < text.length && _isAlpha(text.codeUnitAt(endIdx + 1))) {
      return false;
    }
    return true;
  }

  static bool _isAlpha(int c) =>
      (c >= 97 && c <= 122) || (c >= 65 && c <= 90);
}
