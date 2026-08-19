part of 'bible_engine.dart';

/// Owns verse *content* search: the inverted-index keyword search, the
/// speech→citation detection pipeline, and the spoken-utterance heuristics.
class _BibleSearch {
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
    await _BibleDataset.loadBibleDataset(code);
    final indexedVerses = _BibleDataset._ensureIndexed(code);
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
      final vectorMatches = await _BibleVectorSearch.searchSemanticVectors(
        phrase,
        topK: 5,
        minScore: 0.52,
      );
      for (final m in vectorMatches) {
        addMatch(m.reference, phrase, 5000.0 + 5000.0 * m.score);
      }
    }

    // ── TIER 2: Topic / life-concept lookup ──────────────────────────────
    // Curated concept→verse map; fills gaps semantic didn't surface. Strong
    // multi-word paraphrase matches encode knowledge the embedding model
    // lacks (spoken "Paul persecuting Christians" must surface Acts 8–9, not
    // Paul's letter openings), so they outrank even plausible semantic
    // guesses. Single-word topic hits keep the old flat score.
    await _BibleTopics._ensureTopicsLoaded();
    for (final rawPhrase in candidatePhrases) {
      final phrase = rawPhrase.trim();
      if (phrase.length < minPhraseLength) continue;
      final (tRefs, fraction) = _BibleTopics._findTopicVersesWithScore(phrase);
      if (tRefs.isEmpty) continue;
      final significantCount = phrase
          .split(RegExp(r'\s+'))
          .where((w) => w.length > 2 && !_kStopWords.contains(w))
          .length;
      final score = significantCount >= 2 ? 5500.0 + 5000.0 * fraction : 4000.0;
      for (final tRef in tRefs) {
        addMatch(tRef, phrase, score);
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

      final normalizedPhrase = BibleEngine.normalizeSpokenWords(phrase);
      final words = normalizedPhrase
          .split(RegExp(r'[\s\p{P}]+', unicode: true))
          .where((w) => w.isNotEmpty)
          .toList();

      final significantKeywords = words
          .where((w) => w.length > 2 && !_kStopWords.contains(w))
          .toList();

      if (significantKeywords.length < minKeywords) continue;

      // Use inverted index: intersect posting lists to find candidate verses.
      final candidateIndices = _intersectPostings(
        code,
        significantKeywords,
        indexedVerses.length,
      );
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
              final proximity = (normalizedPhrase.length / span).clamp(
                0.0,
                1.0,
              );
              score += 200.0 * proximity;
            }
          }
        }

        // 5. Verse brevity / density bonus
        if (iv.lowerText.isNotEmpty) {
          final density = (normalizedPhrase.length / iv.lowerText.length).clamp(
            0.0,
            1.0,
          );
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

    // Sort keywords by posting list size (rarest first) for fastest pruning.
    final sorted = keywords.toList()
      ..sort((a, b) {
        final la = _BibleDataset._postingsFor(code, a).length;
        final lb = _BibleDataset._postingsFor(code, b).length;
        return la.compareTo(lb);
      });

    // Start with the rarest keyword's postings.
    final rarest = _BibleDataset._postingsFor(code, sorted.first);
    if (rarest.isEmpty) {
      // If rarest word has zero hits, try fuzzy: collect union of all others
      if (keywords.length <= 3) return {};
      final minRequired = (keywords.length * 0.75).ceil();
      final counts = <int, int>{};
      for (final kw in sorted) {
        for (final idx in _BibleDataset._postingsFor(code, kw)) {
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
        final postings = _BibleDataset._postingsFor(code, sorted[i]).toSet();
        result = result.intersection(postings);
        if (result.isEmpty) return {};
      }
      return result;
    } else {
      // 3+ keywords: intersect all, but if empty or small, fall back to >= (N - 1) matches
      Set<int> strictResult = rarest.toSet();
      for (int i = 1; i < sorted.length; i++) {
        final postings = _BibleDataset._postingsFor(code, sorted[i]).toSet();
        strictResult = strictResult.intersection(postings);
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
        for (final idx in _BibleDataset._postingsFor(code, kw)) {
          counts[idx] = (counts[idx] ?? 0) + 1;
        }
      }
      return counts.entries
          .where((e) => e.value >= minRequired)
          .map((e) => e.key)
          .toSet();
    }
  }

  /// Builds a sanitized, high-precision SQLite FTS5 search expression.
  static String _buildFtsQuery(String query) {
    final cleaned = query.replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), ' ').trim();
    if (cleaned.isEmpty) return '';

    final words = cleaned
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();

    if (words.isEmpty) return '';

    // If single word and it is a pure stop word (e.g. 'for', 'the', 'and'),
    // skip massive whole-dictionary posting scans while typing
    if (words.length == 1 && _kStopWords.contains(words.first.toLowerCase())) {
      return '';
    }

    final filtered = words.length > 1
        ? words.where((w) => w.length > 2 && !_kStopWords.contains(w.toLowerCase())).toList()
        : words;

    final searchWords = filtered.isNotEmpty ? filtered : words;

    if (searchWords.length == 1) {
      final w = searchWords.first;
      return w.length <= 2 ? w : '$w*';
    }

    final phrase = '"${searchWords.join(' ')}"';
    final andKeywords = searchWords.map((w) => w.length <= 2 ? w : '$w*').join(' AND ');
    return '$phrase OR ($andKeywords)';
  }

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

    // 1. Direct reference lookup (instant < 0.1ms)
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

    // 2. Direct chapter lookup (e.g. "Psalm 23" or "Gen 1")
    if (parsed != null && parsed.verseEnd == null) {
      final chapterVerses = await _BibleDataset.getChapterVerses(
        parsed.book,
        parsed.chapter,
        translation: displayCode,
      );
      if (chapterVerses.isNotEmpty) {
        return chapterVerses;
      }
    }

    // 3. High-Speed Native SQLite FTS5 Search
    await _BibleDataset._initDatabase();
    final db = _BibleDataset._db;

    if (db != null) {
      final List<VerseItem> results = [];
      final Set<String> seenRefs = {};

      final ftsQuery = _buildFtsQuery(trimmed);
      if (ftsQuery.isNotEmpty) {
        try {
          String testamentClause = '';
          if (testament == BibleTestamentFilter.ot) {
            testamentClause = ' AND v.book_index < 39';
          } else if (testament == BibleTestamentFilter.nt) {
            testamentClause = ' AND v.book_index >= 39';
          }

          final String sql;
          final List<dynamic> params;

          if (searchCode == displayCode) {
            sql = '''
              SELECT v.book_name, v.book_index, v.chapter, v.verse, f.text
              FROM verses_fts f
              JOIN verses v ON v.id = f.verse_id
              WHERE verses_fts MATCH ? AND f.translation = ?$testamentClause
              LIMIT ?
            ''';
            params = [ftsQuery, searchCode, limit];
          } else {
            sql = '''
              SELECT v.book_name, v.book_index, v.chapter, v.verse, tv.text
              FROM verses_fts f
              JOIN verses v ON v.id = f.verse_id
              JOIN translation_verses tv ON tv.verse_id = f.verse_id AND tv.translation = ?
              WHERE verses_fts MATCH ? AND f.translation = ?$testamentClause
              LIMIT ?
            ''';
            params = [displayCode, ftsQuery, searchCode, limit];
          }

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

      // If FTS returned solid matches, return immediately with zero lag
      if (results.isNotEmpty) {
        return results;
      }

      // 4. Topic & Semantic Vector fallback (only when text FTS returns no direct matches)
      if (results.isEmpty && trimmed.length >= 3) {
        await _BibleTopics._ensureTopicsLoaded();
        final topicVerses = _BibleTopics._findTopicVerses(trimmed);
        for (final ref in topicVerses) {
          if (seenRefs.contains(ref)) continue;
          final p = BibleEngine.parseReferenceString(ref);
          if (p != null && testament.matchesBookIndex(p.bookMeta.index)) {
            final text = await _BibleDataset.getVerseText(ref, translation: displayCode);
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
      }

      // Semantic vector search: only run if the engine is already loaded in memory
      // and query is a multi-word concept (never block interactive typing to load 50MB model)
      if (results.length < 5 && _BibleVectorSearch.isLoaded && trimmed.length >= 10 && trimmed.contains(' ')) {
        final vectorMatches = await _BibleVectorSearch.searchSemanticVectors(
          trimmed,
          topK: 10,
          minScore: 0.48,
        );
        for (final m in vectorMatches) {
          final ref = m.reference;
          if (!seenRefs.contains(ref)) {
            final p = BibleEngine.parseReferenceString(ref);
            if (p != null && testament.matchesBookIndex(p.bookMeta.index)) {
              final text = await _BibleDataset.getVerseText(
                ref,
                translation: displayCode,
              );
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
        }
      }

      // SQLite is active: return results directly, never fall through to in-memory indexing
      return results;
    }

    // 5. Fallback in-memory inverted index (only reachable if SQLite db is null)
    final List<VerseItem> semanticResults = [];
    final Set<String> seenRefs = {};

    await _BibleDataset.loadBibleDataset(searchCode);
    final indexedVerses = _BibleDataset._ensureIndexed(searchCode);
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
    final candidateIndices = _intersectPostings(
      searchCode,
      keywords,
      indexedVerses.length,
    );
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
          final stems = _BibleDataset._expandBiblicalStems(kw);
          if (stems.any((st) => iv.lowerText.contains(st))) {
            matchedKeywordCount++;
          }
        }
      }

      // Filter out non-matching verses
      if (keywords.length <= 2) {
        if (matchedKeywordCount < keywords.length) continue;
      } else {
        final minRequired = keywords.length == 3
            ? 2
            : (keywords.length * 0.65).ceil();
        if (matchedKeywordCount < minRequired) continue;
      }

      double score = 0.0;

      // 1. Exact phrase match bonus (Top priority)
      if (exactPhrase.isNotEmpty) {
        if (iv.lowerText.contains(exactPhrase)) {
          score += 1000.0;
          if (exactPhraseRegex != null && exactPhraseRegex.hasMatch(iv.text)) {
            score += 500.0;
          }
        } else {
          // Check synonym phrases (e.g., "lord strong and mighty" for "god strong and mighty")
          final lordPhrase = exactPhrase.replaceAll('god', 'lord');
          final godPhrase = exactPhrase.replaceAll('lord', 'god');
          if (iv.lowerText.contains(lordPhrase) ||
              iv.lowerText.contains(godPhrase)) {
            score += 900.0;
          }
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
        final density = (exactPhrase.length / iv.lowerText.length).clamp(
          0.0,
          1.0,
        );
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
        translation: displayCode,
      );
    }).toList();

    return [...semanticResults, ...keywordItems];
  }
}
