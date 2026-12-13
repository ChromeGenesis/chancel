part of 'bible_engine.dart';

/// Public seam over [_BibleSearch.buildFtsQuery] so tests can run the exact
/// expression the app ships against the bundled FTS index.
String buildScriptureFtsQuery(String query) =>
    _BibleSearch.buildFtsQuery(query);

/// Builds the FTS5 verse query used by both the worker isolate (fast path)
/// and the main-isolate fallback, so the two search paths can never drift.
/// [testament] is 'all' | 'ot' | 'nt'.
({String sql, List<dynamic> params}) buildVerseFtsQuery({
  required String ftsQuery,
  required String searchCode,
  required String displayCode,
  required String testament,
  required int limit,
}) {
  final fetchLimit = limit < 100 ? 100 : limit;
  String testamentClause = '';
  if (testament == 'ot') {
    testamentClause = ' AND v.book_index < 39';
  } else if (testament == 'nt') {
    testamentClause = ' AND v.book_index >= 39';
  }

  if (searchCode == displayCode) {
    return (
      sql:
          '''
              SELECT v.book_name, v.book_index, v.chapter, v.verse, f.text
              FROM verses_fts f
              JOIN verses v ON v.id = f.verse_id
              WHERE verses_fts MATCH ? AND f.translation = ?$testamentClause
              LIMIT ?
            ''',
      params: [ftsQuery, searchCode, fetchLimit],
    );
  }
  return (
    sql:
        '''
              SELECT v.book_name, v.book_index, v.chapter, v.verse, tv.text
              FROM verses_fts f
              JOIN verses v ON v.id = f.verse_id
              JOIN translation_verses tv ON tv.verse_id = f.verse_id AND tv.translation = ?
              WHERE verses_fts MATCH ? AND f.translation = ?$testamentClause
              LIMIT ?
            ''',
    params: [displayCode, ftsQuery, searchCode, fetchLimit],
  );
}

/// Explicit hierarchy of search intent tiers and confidence floors.
///
/// Designed so any developer or AI inspecting this codebase can immediately
/// see how matches are ranked across different retrieval tiers:
///
///  * [explicitCitation] (10,000) - Direct book/chapter/verse address (e.g. "John 3:16").
///  * [verbatimExactPhrase] (8,500 – 9,500) - Contiguous exact phrase match in scripture text.
///  * [keywordDensity] (7,000 – 8,300) - Multi-token keyword overlap and sequential word order.
///  * [curatedTopic] (5,500 – 7,500) - Hand-curated life-concept mapping (e.g. "anxiety", "can't sleep").
///  * [semanticParaphrase] (3,000 – 6,000) - ONNX vector embeddings for natural language questions and story concepts.
enum SearchIntentTier {
  explicitCitation(
    baseScore: 10000.0,
    description: 'Direct scripture reference AST match (e.g. "John 3:16")',
  ),
  verbatimExactPhrase(
    baseScore: 8500.0,
    description: 'Contiguous exact phrase match in scripture text',
  ),
  keywordDensity(
    baseScore: 7000.0,
    description: 'High keyword overlap and sequential word order match',
  ),
  curatedTopic(
    baseScore: 5500.0,
    description: 'Curated thematic concept match from bible_topics catalog',
  ),
  semanticParaphrase(
    baseScore: 3000.0,
    description:
        'ONNX semantic vector similarity for paraphrases and conceptual questions',
  );

  const SearchIntentTier({required this.baseScore, required this.description});

  final double baseScore;
  final String description;
}

/// Orchestrates multi-tier scoring, ensuring exact quote supremacy over fuzzy semantic guesses.
abstract final class SearchConfidenceScorer {
  /// Scores an exact contiguous phrase match (Tier 2: 8,500 – 9,500).
  ///
  /// Verbatim quotes outrank all semantic and topic guesses because exact words
  /// represent undeniable direct quote intent.
  static double scoreVerbatimPhrase({
    required String normalizedQuery,
    required String verseText,
    required bool hasExactWordBoundary,
  }) {
    double score = SearchIntentTier.verbatimExactPhrase.baseScore;

    // Density bonus: short, exact verse matches score slightly higher (up to +500 pts)
    final queryLen = normalizedQuery.length;
    final verseLen = verseText.length;
    if (verseLen > 0) {
      final density = (queryLen / verseLen).clamp(0.0, 1.0);
      score += density * 500.0;
    }

    // Word boundary bonus: +500 pts
    if (hasExactWordBoundary) {
      score += 500.0;
    }

    return score;
  }

  /// Scores a multi-keyword token match (Tier 3: 7,000 – 8,300).
  static double scoreKeywordMatch({
    required int matchedKeywords,
    required int totalKeywords,
    required int inSequenceCount,
    required double proximityFraction,
    required double densityFraction,
  }) {
    if (totalKeywords == 0) return 0.0;
    double score = SearchIntentTier.keywordDensity.baseScore;

    // Keyword coverage: up to +600 pts
    final coverage = (matchedKeywords / totalKeywords).clamp(0.0, 1.0);
    score += coverage * 600.0;

    // In-sequence word order: up to +400 pts
    score += (inSequenceCount * 80.0).clamp(0.0, 400.0);

    // Word proximity: up to +200 pts
    score += proximityFraction.clamp(0.0, 1.0) * 200.0;

    // Verse brevity/density: up to +100 pts
    score += densityFraction.clamp(0.0, 1.0) * 100.0;

    return score;
  }

  /// Scores a curated topic match (Tier 4: 5,500 – 7,500).
  static double scoreTopicMatch({
    required double matchFraction,
    required int significantWordCount,
  }) {
    double score = SearchIntentTier.curatedTopic.baseScore;
    score += matchFraction.clamp(0.0, 1.0) * 1500.0;
    if (significantWordCount >= 2) {
      score += 500.0;
    }
    return score;
  }

  /// Scores a semantic vector paraphrase match (Tier 5: 3,000 – 6,000).
  static double scoreSemanticVector({required double cosineSimilarity}) {
    final clampedCosine = cosineSimilarity.clamp(0.0, 1.0);
    return SearchIntentTier.semanticParaphrase.baseScore +
        (clampedCosine * 3000.0);
  }
}

/// Owns verse *content* search: the inverted-index keyword search, the
/// speech→citation detection pipeline, and the spoken-utterance heuristics.
class _BibleSearch {
  /// Monotonic sequence for typing-path searches; a newer search supersedes
  /// any older one still waiting on the serial vector worker (#22).
  static int _typingSearchSeq = 0;

  // Hot-path regexes, compiled once (#38): the tokenizers run per phrase and
  // per verse per utterance/search; the phrase regex is memoized on the last
  // normalized query (searches repeat the same query across tiers).
  static final RegExp _tokenSplit = RegExp(r'[\s\p{P}]+', unicode: true);
  static final RegExp _whitespaceSplit = RegExp(r'\s+');
  static final RegExp _nonWordChars = RegExp(r'[^a-zA-Z0-9\s]');
  static String? _phraseRegexFor;
  static RegExp? _phraseRegex;

  static RegExp? _exactPhraseRegex(String normalizedQuery) {
    if (_phraseRegexFor == normalizedQuery) return _phraseRegex;
    RegExp? regex;
    try {
      regex = RegExp(
        r'\b' + RegExp.escape(normalizedQuery) + r'\b',
        caseSensitive: false,
      );
    } catch (_) {
      regex = null;
    }
    _phraseRegexFor = normalizedQuery;
    _phraseRegex = regex;
    return regex;
  }

  /// Searches verse *content* against spoken transcript segments using
  /// the intent-ranked confidence tiers.
  static Future<List<DetectedCitation>> detectBibleReferencesFromContent(
    List<String> recentSegments, {
    String translation = 'KJV',
    BibleTestamentFilter testament = BibleTestamentFilter.all,
    int minKeywords = 2,
    int minPhraseLength = 8,
  }) async {
    if (recentSegments.isEmpty) return [];

    final code = translation.toUpperCase();
    await _BibleDataset.loadBibleDataset(code);
    final indexedVerses = await _BibleDataset._ensureIndexed(code);
    if (indexedVerses.isEmpty) return [];

    // ── Current utterance unit (never the whole rolling window) ──────────
    final unit = _buildUtteranceUnit(recentSegments);

    // Candidate phrases with misrecognition corrections applied
    final candidatePhrases = <String>[];
    void addPhrase(String raw) {
      final corrected = BibleSpeechParser.correctMisrecognitions(raw.trim());
      if (corrected.isNotEmpty && !candidatePhrases.contains(corrected)) {
        candidatePhrases.add(corrected);
      }
    }

    addPhrase(unit.last); // latest line alone
    if (unit.length >= 2) {
      addPhrase('${unit[unit.length - 2]} ${unit.last}');
      addPhrase(unit.join(' '));
    }

    final now = DateTime.now();
    final timeStr = formatClock(now);

    // Map reference -> best scored citation
    final Map<String, ({DetectedCitation citation, double score})>
    candidateMatches = {};

    void addMatch(String ref, String phrase, double score) {
      final parsed = BibleEngine.parseReferenceString(ref);
      if (parsed == null ||
          !testament.matchesBookIndex(parsed.bookMeta.index)) {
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

    // ── 1. KEYWORD & VERBATIM FULL-TEXT SEARCH (Tier 2 & Tier 3: 7,000 – 9,500) ──
    // Evaluated first so that verbatim spoken quotes take #1 supremacy over fuzzy guesses.
    for (final rawPhrase in candidatePhrases) {
      final phrase = rawPhrase.trim();
      if (phrase.length < minPhraseLength) continue;

      final normalizedPhrase = BibleEngine.normalizeSpokenWords(phrase);
      final words = normalizedPhrase
          .split(_tokenSplit)
          .where((w) => w.isNotEmpty)
          .toList();

      final significantKeywords = words
          .where((w) => w.length > 2 && !_kStopWords.contains(w))
          .toList();

      if (significantKeywords.length < minKeywords) continue;

      // Use inverted index: intersect posting lists to find candidate verses
      final candidateIndices = _intersectPostings(
        code,
        significantKeywords,
        indexedVerses.length,
      );
      if (candidateIndices.isEmpty) continue;

      final exactPhraseRegex = _exactPhraseRegex(normalizedPhrase);

      for (final idx in candidateIndices) {
        final iv = indexedVerses[idx];
        if (!testament.matchesBookIndex(iv.bookIndex)) continue;

        // Count matched significant keywords in verse
        int matchedSigKeywords = 0;
        for (final kw in significantKeywords) {
          if (iv.lowerText.contains(kw)) {
            matchedSigKeywords++;
          }
        }

        final minRequired = significantKeywords.length <= 3
            ? significantKeywords.length
            : (significantKeywords.length * 0.75).ceil();

        if (matchedSigKeywords < minRequired) continue;

        // Check if verbatim contiguous phrase match
        if (iv.lowerText.contains(normalizedPhrase)) {
          final score = SearchConfidenceScorer.scoreVerbatimPhrase(
            normalizedQuery: normalizedPhrase,
            verseText: iv.lowerText,
            hasExactWordBoundary: exactPhraseRegex?.hasMatch(iv.text) ?? false,
          );
          addMatch(iv.reference, phrase, score);
        } else {
          // Calculate in-sequence word order & proximity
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

          double proximity = 0.0;
          if (inSequenceCount >= 2 && lastPos > firstPos) {
            final span = lastPos - firstPos;
            if (span > 0) {
              proximity = (normalizedPhrase.length / span).clamp(0.0, 1.0);
            }
          }

          double density = 0.0;
          if (iv.lowerText.isNotEmpty) {
            density = (normalizedPhrase.length / iv.lowerText.length).clamp(
              0.0,
              1.0,
            );
          }

          final score = SearchConfidenceScorer.scoreKeywordMatch(
            matchedKeywords: matchedSigKeywords,
            totalKeywords: significantKeywords.length,
            inSequenceCount: inSequenceCount,
            proximityFraction: proximity,
            densityFraction: density,
          );

          if (score >= SearchIntentTier.keywordDensity.baseScore) {
            addMatch(iv.reference, phrase, score);
          }
        }
      }
    }

    // ── 2. CURATED TOPIC / LIFE-CONCEPT SEARCH (Tier 4: 5,500 – 7,500) ────
    await _BibleTopics._ensureTopicsLoaded();
    for (final rawPhrase in candidatePhrases) {
      final phrase = rawPhrase.trim();
      if (phrase.length < minPhraseLength) continue;
      final (tRefs, fraction) = _BibleTopics._findTopicVersesWithScore(phrase);
      if (tRefs.isEmpty) continue;
      final significantCount = phrase
          .split(_whitespaceSplit)
          .where((w) => w.length > 2 && !_kStopWords.contains(w))
          .length;
      final score = SearchConfidenceScorer.scoreTopicMatch(
        matchFraction: fraction,
        significantWordCount: significantCount,
      );
      for (final tRef in tRefs) {
        addMatch(tRef, phrase, score);
      }
    }

    // ── 3. SEMANTIC ONNX VECTOR SEARCH (Tier 5: 3,000 – 6,000) ───────────
    // Fills in natural language paraphrases and conceptual stories.
    // One full-corpus vector scan per utterance unit (the joined text),
    // not one per candidate phrase — each scan is a serialized
    // 11.9M-MAC inference over the whole corpus (~100–450 ms).
    //
    // Skip it when a verbatim or explicit reference is already on the board:
    // an 8,500+ match cannot be overtaken by a 6,000 semantic score, and this
    // is the common case in live speech detection. The scan used to run even
    // then, costing 100–450 ms per final transcript segment.
    final hasDecisiveMatch = candidateMatches.values.any(
      (m) => m.score >= SearchIntentTier.verbatimExactPhrase.baseScore,
    );
    final semanticQuery = unit.join(' ').trim();
    if (!hasDecisiveMatch && semanticQuery.length >= minPhraseLength) {
      final vectorMatches = await _BibleVectorSearch.searchSemanticVectors(
        semanticQuery,
        topK: 5,
        minScore: 0.52,
      );
      for (final m in vectorMatches) {
        final score = SearchConfidenceScorer.scoreSemanticVector(
          cosineSimilarity: m.score,
        );
        addMatch(m.reference, semanticQuery, score);
      }
    }

    // Sort citations descending by confidence score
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
    final segments = recentSegments.where((s) => s.trim().isNotEmpty).toList();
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

    // Fetch each posting list once into a map — the sort comparator and the
    // intersection/fallback passes below previously re-fetched (and freshly
    // copied) Sets/Lists per call, which is very costly on common words.
    final postings = <String, List<int>>{};
    for (final kw in keywords) {
      postings[kw] = _BibleDataset._postingsFor(code, kw);
    }

    // Sort keywords by posting list size (rarest first) for fastest pruning.
    final sorted = keywords.toList()
      ..sort((a, b) => postings[a]!.length.compareTo(postings[b]!.length));

    // Start with the rarest keyword's postings.
    final rarest = postings[sorted.first]!;
    if (rarest.isEmpty) {
      // If rarest word has zero hits, try fuzzy: collect union of all others
      if (keywords.length <= 3) return {};
      final minRequired = (keywords.length * 0.75).ceil();
      final counts = <int, int>{};
      for (final kw in sorted) {
        for (final idx in postings[kw]!) {
          counts[idx] = (counts[idx] ?? 0) + 1;
        }
      }
      return counts.entries
          .where((e) => e.value >= minRequired)
          .map((e) => e.key)
          .toSet();
    }

    if (keywords.length <= 2) {
      // 1 or 2 keywords: strict intersection
      Set<int> result = rarest.toSet();
      for (int i = 1; i < sorted.length; i++) {
        result = result.intersection(postings[sorted[i]]!.toSet());
        if (result.isEmpty) return {};
      }
      return result;
    } else {
      // 3+ keywords: intersect all, but if empty or small, fall back to >= (N - 1) matches
      Set<int> strictResult = rarest.toSet();
      for (int i = 1; i < sorted.length; i++) {
        strictResult = strictResult.intersection(postings[sorted[i]]!.toSet());
      }
      if (strictResult.length >= 3) {
        return strictResult;
      }

      // Collect counts across all keywords
      final minRequired = keywords.length >= 4
          ? (keywords.length * 0.65).ceil()
          : (keywords.length - 1);
      final counts = <int, int>{};
      for (final kw in sorted) {
        for (final idx in postings[kw]!) {
          counts[idx] = (counts[idx] ?? 0) + 1;
        }
      }
      return counts.entries
          .where((e) => e.value >= minRequired)
          .map((e) => e.key)
          .toSet();
    }
  }

  /// Apostrophe-free contractions mapped to the token pair FTS5's `unicode61`
  /// tokenizer produces for the punctuated spelling.
  ///
  /// The corpus stores punctuated text, and the tokenizer splits `don't` into
  /// `don` + `t`. An operator who types `dont` therefore matches nothing at
  /// all, so the search silently falls through to weak topic guesses. Adding
  /// the split reading as an extra `OR` branch restores recall.
  ///
  /// Only forms whose joined spelling is not itself an English word are
  /// listed, so expanding one cannot hijack a legitimate search: `well`,
  /// `ill`, `cant`, `wont`, `lets`, `id` and `shell` are all real words and
  /// are deliberately absent, as is `were` (the ordinary past tense of "be",
  /// 17,858 rows, unrelated to the `we're` contraction).
  static const Map<String, String> _kSplitContractions = {
    // n't
    'dont': 'don t', 'didnt': 'didn t', 'doesnt': 'doesn t', 'isnt': 'isn t',
    'arent': 'aren t', 'wasnt': 'wasn t', 'werent': 'weren t',
    'couldnt': 'couldn t', 'wouldnt': 'wouldn t', 'shouldnt': 'shouldn t',
    'mustnt': 'mustn t', 'hasnt': 'hasn t', 'havent': 'haven t',
    'hadnt': 'hadn t', 'aint': 'ain t',
    // 're / 've
    'youre': 'you re', 'theyre': 'they re', 'weve': 'we ve',
    'youve': 'you ve', 'theyve': 'they ve', 'ive': 'i ve',
    // 's
    'thats': 'that s', 'whats': 'what s', 'whos': 'who s',
    'theres': 'there s', 'wheres': 'where s', 'hows': 'how s',
    'whens': 'when s', 'hes': 'he s', 'shes': 'she s',
  };

  /// Returns the split token pair for an apostrophe-free contraction, or null
  /// when [word] needs no expansion.
  static String? splitContraction(String word) {
    final split = _kSplitContractions[word.toLowerCase()];
    if (split == null || split.isEmpty) return null;
    return split;
  }

  /// Rewrites apostrophe-free contractions in [text] back to their punctuated
  /// spelling ("dont worry" -> "don't worry") so substring matching against
  /// stored verse text succeeds. Returns [text] unchanged when no word needs it.
  static String _joinContractions(String text) {
    var changed = false;
    final out = text
        .split(' ')
        .map((w) {
          final split = splitContraction(w);
          if (split == null) return w;
          changed = true;
          return split.replaceFirst(' ', "'");
        })
        .join(' ');
    return changed ? out : text;
  }

  /// Builds a sanitized, high-precision SQLite FTS5 search expression.
  ///
  /// Exposed through the top-level [buildScriptureFtsQuery] so the shipped
  /// expression can be exercised directly against the bundled FTS index.
  static String buildFtsQuery(String query) {
    final cleaned = query.replaceAll(_nonWordChars, ' ').trim();
    if (cleaned.isEmpty) return '';

    final allWords = cleaned
        .split(_whitespaceSplit)
        .where((w) => w.isNotEmpty)
        .toList();

    if (allWords.isEmpty) return '';

    // If single word and it is a pure stop word (e.g. 'for', 'the', 'and'),
    // skip massive whole-dictionary posting scans while typing
    if (allWords.length == 1 &&
        _kStopWords.contains(allWords.first.toLowerCase())) {
      return '';
    }

    if (allWords.length == 1) {
      final w = allWords.first;
      final base = w.length <= 2 ? w : '$w*';
      final split = splitContraction(w);
      return split == null ? base : '$base OR "$split"';
    }

    // Words the user typed without an apostrophe are expanded to the token
    // pair the tokenizer produces for the punctuated spelling, so the phrase
    // and keyword branches stay alive instead of matching nothing.
    final expanded = <String>[];
    for (final w in allWords) {
      final split = splitContraction(w);
      if (split == null) {
        expanded.add(w);
      } else {
        expanded.addAll(split.split(' '));
      }
    }

    final filtered = expanded
        .where((w) => w.length > 2 && !_kStopWords.contains(w.toLowerCase()))
        .toList();
    final searchWords = filtered.isNotEmpty ? filtered : expanded;

    // A Set keeps the original phrase first and drops the duplicate emitted
    // when the query contains no contractions at all.
    final branches = <String>{
      '"${allWords.join(' ')}"',
      '"${expanded.join(' ')}"',
      '(${searchWords.map((w) => w.length <= 2 ? w : '$w*').join(' AND ')})',
    };
    return branches.join(' OR ');
  }

  /// Ranks search candidate verses so exact verbatim matches strictly outrank fuzzy keyword hits.
  static List<VerseItem> _rankVerses(List<VerseItem> verses, String query) {
    if (verses.length <= 1) return verses;
    final normalizedQuery = BibleEngine.normalizeSpokenWords(
      query,
    ).trim().toLowerCase();
    if (normalizedQuery.isEmpty) return verses;

    final words = normalizedQuery
        .split(_tokenSplit)
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return verses;

    final significantKeywords = words
        .where((w) => w.length > 2 && !_kStopWords.contains(w))
        .toList();
    final evalKeywords = significantKeywords.isNotEmpty
        ? significantKeywords
        : words;

    final exactPhraseRegex = _exactPhraseRegex(normalizedQuery);

    // An apostrophe-free query ("dont worry") must still count as a verbatim
    // match against the punctuated verse text ("don't worry"), otherwise the
    // right verse is scored in the keyword tier and buried under rows that
    // only match the FTS branch.
    final joinedQuery = _joinContractions(normalizedQuery);

    final scored = <({VerseItem item, double score, int originalIndex})>[];

    for (int i = 0; i < verses.length; i++) {
      final verse = verses[i];
      // Rank on the raw lowercased text: normalizeSpokenWords per verse
      // (~25 regex passes) is far too costly at up to 100 verses per search.
      final lowerText = verse.text.toLowerCase();
      double score = 0.0;

      // 1. Verbatim exact phrase check (Tier 2: 8,500 – 9,500)
      if (lowerText.contains(normalizedQuery) ||
          (joinedQuery != normalizedQuery && lowerText.contains(joinedQuery))) {
        score = SearchConfidenceScorer.scoreVerbatimPhrase(
          normalizedQuery: normalizedQuery,
          verseText: lowerText,
          hasExactWordBoundary: exactPhraseRegex?.hasMatch(verse.text) ?? false,
        );
      } else {
        // 2. Keyword density & sequence scoring (Tier 3: 7,000 – 8,300)
        int matchedKeywords = 0;
        for (final kw in evalKeywords) {
          if (lowerText.contains(kw)) {
            matchedKeywords++;
          }
        }

        int lastPos = 0;
        int firstPos = -1;
        int inSequenceCount = 0;

        for (final w in words) {
          final pos = lowerText.indexOf(w, lastPos);
          if (pos != -1) {
            if (firstPos == -1) firstPos = pos;
            lastPos = pos + w.length;
            inSequenceCount++;
          }
        }

        double proximity = 0.0;
        if (inSequenceCount >= 2 && lastPos > firstPos) {
          final span = lastPos - firstPos;
          if (span > 0) {
            proximity = (normalizedQuery.length / span).clamp(0.0, 1.0);
          }
        }

        double density = 0.0;
        if (lowerText.isNotEmpty) {
          density = (normalizedQuery.length / lowerText.length).clamp(0.0, 1.0);
        }

        score = SearchConfidenceScorer.scoreKeywordMatch(
          matchedKeywords: matchedKeywords,
          totalKeywords: evalKeywords.length,
          inSequenceCount: inSequenceCount,
          proximityFraction: proximity,
          densityFraction: density,
        );
      }

      scored.add((item: verse, score: score, originalIndex: i));
    }

    scored.sort((a, b) {
      final cmp = b.score.compareTo(a.score);
      if (cmp != 0) return cmp;
      return a.originalIndex.compareTo(b.originalIndex);
    });

    return scored.map((s) => s.item).toList();
  }

  /// Finished typing-path searches, keyed by query + both translation codes +
  /// testament + limit. Insertion-ordered, oldest evicted first.
  ///
  /// Typing re-sends prefixes the operator already passed through ("rev" and
  /// "rev " are the same trimmed query; backspacing re-walks every prefix) and
  /// the FTS branch costs 10–30 ms plus up to 50 result tiles of downstream
  /// work per run. A hit here returns in microseconds instead. Only non-empty
  /// results are stored, so a transient failure (worker still booting, DB not
  /// open) can never be frozen in.
  static final Map<String, List<VerseItem>> _searchCache = {};
  static const int _maxSearchCacheEntries = 24;

  static String _searchCacheKey(
    String trimmed,
    String searchCode,
    String displayCode,
    BibleTestamentFilter testament,
    int limit,
  ) =>
      // Case-folded: the FTS tokenizer and the reference parser are both
      // case-insensitive, so "Rev 12:11" and "rev 12:11" must share a slot.
      '${trimmed.toLowerCase()}|$searchCode|$displayCode|'
      '${testament.name}|$limit';

  static void _cacheResults(String key, List<VerseItem> results) {
    _searchCache.remove(key);
    _searchCache[key] = List<VerseItem>.unmodifiable(results);
    while (_searchCache.length > _maxSearchCacheEntries) {
      _searchCache.remove(_searchCache.keys.first);
    }
  }

  /// Drops cached searches. Translation installs/uninstalls change what a
  /// query returns, and a cached set would otherwise survive them.
  static void clearSearchCache() => _searchCache.clear();

  /// Full-text search with relevance ranking, exact-phrase prioritization, and testament filtering.
  /// Uses native SQLite FTS5 index for instant sub-millisecond query performance.
  static Future<List<VerseItem>> searchBible(
    String query, {
    String translation = 'KJV',
    String? targetTranslation,
    BibleTestamentFilter testament = BibleTestamentFilter.all,
    int limit = 50,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];
    final searchCode = translation.toUpperCase();
    final displayCode = (targetTranslation ?? translation).toUpperCase();

    final cacheKey = _searchCacheKey(
      trimmed,
      searchCode,
      displayCode,
      testament,
      limit,
    );
    // Remove + re-insert refreshes recency on a plain insertion-ordered Map.
    final cached = _searchCache.remove(cacheKey);
    if (cached != null) {
      _searchCache[cacheKey] = cached;
      // Copied out so a caller cannot mutate the shared cached list.
      return List<VerseItem>.of(cached);
    }

    final results = await _searchBibleUncached(
      trimmed,
      searchCode: searchCode,
      displayCode: displayCode,
      testament: testament,
      limit: limit,
    );
    if (results.isNotEmpty) _cacheResults(cacheKey, results);
    return results;
  }

  static Future<List<VerseItem>> _searchBibleUncached(
    String trimmed, {
    required String searchCode,
    required String displayCode,
    required BibleTestamentFilter testament,
    required int limit,
  }) async {
    // 1. Direct reference lookup (Instant Tier 1: 10,000)
    final parsed = BibleEngine.parseReferenceString(trimmed);
    if (parsed != null && testament.matchesBookIndex(parsed.bookMeta.index)) {
      final text = await _BibleDataset.getVerseText(
        parsed.reference,
        translation: displayCode,
      );
      if (text.isNotEmpty && text != parsed.reference) {
        return [
          VerseItem(
            reference: parsed.reference,
            book: parsed.book,
            chapter: parsed.chapter,
            verse: parsed.verseStart,
            text: text,
            translation: displayCode,
          ),
        ];
      }
    }

    // 2. Direct chapter lookup (e.g. "Psalm 23" or "Gen 1"). Same testament
    // guard as the Tier-1 reference path above — the old unguarded return
    // leaked OT chapters while the NT filter (or vice versa) was active,
    // bypassing the operator's filter for exactly the queries that parse.
    if (parsed != null &&
        !parsed.hasExplicitVerse &&
        testament.matchesBookIndex(parsed.bookMeta.index)) {
      final chapterVerses = await _BibleDataset.getChapterVerses(
        parsed.book,
        parsed.chapter,
        translation: displayCode,
      );
      if (chapterVerses.isNotEmpty) {
        return chapterVerses;
      }
    }

    // 3. High-Speed Native SQLite FTS5 Search (Tier 2 & Tier 3: 7,000 – 9,500)
    final ftsQuery = buildFtsQuery(trimmed);
    if (ftsQuery.isNotEmpty) {
      // Fast path: try background worker isolate (0ms UI thread overhead)
      final workerResults = await _BibleSearchWorker.searchFts(
        query: trimmed,
        ftsQuery: ftsQuery,
        searchCode: searchCode,
        displayCode: displayCode,
        testament: testament,
        limit: limit,
      );

      if (workerResults != null && workerResults.isNotEmpty) {
        return workerResults;
      }
    }

    await _BibleDataset._initDatabase();
    final db = _BibleDataset._db;

    if (db != null) {
      final List<VerseItem> results = [];
      final Set<String> seenRefs = {};

      if (ftsQuery.isNotEmpty) {
        try {
          final testamentStr = testament == BibleTestamentFilter.ot
              ? 'ot'
              : testament == BibleTestamentFilter.nt
              ? 'nt'
              : 'all';
          final (:sql, :params) = buildVerseFtsQuery(
            ftsQuery: ftsQuery,
            searchCode: searchCode,
            displayCode: displayCode,
            testament: testamentStr,
            limit: limit,
          );

          final ResultSet rows = db.select(sql, params);
          for (final row in rows) {
            final bookName = row['book_name'] as String;
            final ch = row['chapter'] as int;
            final v = row['verse'] as int;
            final ref = '$bookName $ch:$v';
            if (seenRefs.contains(ref)) continue;
            seenRefs.add(ref);

            final rawText = row['text'] as String;
            results.add(
              VerseItem(
                reference: ref,
                book: bookName,
                chapter: ch,
                verse: v,
                text: BibleEngine.cleanVerseText(rawText),
                translation: displayCode,
              ),
            );
          }
        } catch (e) {
          Logger.warning('SQLite FTS5 search error for "$trimmed": $e');
        }
      }

      // Fast-Bail: If FTS returned solid direct matches, rank and return immediately with zero lag
      if (results.isNotEmpty) {
        return _rankVerses(results, trimmed).take(limit).toList();
      }

      // 4. Topic Fallback (Tier 4: 5,500 – 7,500)
      if (results.isEmpty && trimmed.length >= 3) {
        await _BibleTopics._ensureTopicsLoaded();
        final topicVerses = _BibleTopics._findTopicVerses(trimmed);
        // Parse + filter synchronously first, then fetch all verse texts in
        // one parallel batch — awaiting getVerseText one-by-one inside the
        // loop made a 15-ref topic cost 15 serial DB round-trips.
        final pending = <(String, ParsedReference)>[];
        for (final ref in topicVerses) {
          if (seenRefs.contains(ref)) continue;
          final p = BibleEngine.parseReferenceString(ref);
          if (p != null && testament.matchesBookIndex(p.bookMeta.index)) {
            pending.add((ref, p));
          }
        }
        final texts = await Future.wait(
          pending.map(
            (r) => _BibleDataset.getVerseText(r.$1, translation: displayCode),
          ),
        );
        for (var i = 0; i < pending.length; i++) {
          final (ref, p) = pending[i];
          final text = texts[i];
          if (text.isNotEmpty && text != ref) {
            results.add(
              VerseItem(
                reference: ref,
                book: p.book,
                chapter: p.chapter,
                verse: p.verseStart,
                text: text,
                translation: displayCode,
              ),
            );
            seenRefs.add(ref);
          }
        }
      }

      // 5. Semantic Vector Fallback (Tier 5: 3,000 – 6,000)
      // Seq-guard: fast typing queues searches serially in the worker;
      // a newer query supersedes this one, so skip the expensive
      // full-corpus inference and drop results if superseded mid-flight.
      final seq = ++_typingSearchSeq;
      if (results.length < 5 &&
          _BibleVectorSearch.isLoaded &&
          trimmed.length >= 10 &&
          trimmed.contains(' ') &&
          seq == _typingSearchSeq) {
        final vectorMatches = await _BibleVectorSearch.searchSemanticVectors(
          trimmed,
          topK: 10,
          minScore: 0.48,
        );
        if (seq != _typingSearchSeq) return results;
        final pendingVector = <(String, ParsedReference)>[];
        for (final m in vectorMatches) {
          final ref = m.reference;
          if (!seenRefs.contains(ref)) {
            final p = BibleEngine.parseReferenceString(ref);
            if (p != null && testament.matchesBookIndex(p.bookMeta.index)) {
              pendingVector.add((ref, p));
            }
          }
        }
        // Batch the fetches (keeps ranked order) instead of one serial DB
        // round-trip per matched verse.
        final vectorTexts = await Future.wait(
          pendingVector.map(
            (r) => _BibleDataset.getVerseText(r.$1, translation: displayCode),
          ),
        );
        for (var i = 0; i < pendingVector.length; i++) {
          final (ref, p) = pendingVector[i];
          final text = vectorTexts[i];
          if (text.isNotEmpty && text != ref) {
            results.add(
              VerseItem(
                reference: ref,
                book: p.book,
                chapter: p.chapter,
                verse: p.verseStart,
                text: text,
                translation: displayCode,
              ),
            );
            seenRefs.add(ref);
          }
        }
      }

      return results;
    }

    return [];
  }
}
