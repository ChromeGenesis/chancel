import 'dart:collection';
import '../models/models.dart';

/// Single Source of Truth (SSOT) for song relevance ranking across Rhema.
///
/// Ensures Title and Artist/Writer matches take strict priority over verse/chorus lyrics,
/// while still allowing full-phrase lyric searches to surface relevant songs.
abstract final class SongSearchRanker {
  static const Set<String> _stopWords = {
    'a', 'an', 'and', 'the', 'in', 'on', 'at', 'to', 'for', 'of', 'with',
    'by', 'from', 'is', 'it', 'i', 'my', 'me', 'you', 'your', 'we', 'our',
    'he', 'his', 'she', 'her', 'they', 'their', 'when', 'so', 'that',
  };

  static const Map<String, String> _diacriticMap = {
    'ọ': 'o', 'Ọ': 'O', 'ọ́': 'o', 'Ọ́': 'O', 'ọ̀': 'o', 'Ọ̀': 'O',
    'ẹ': 'e', 'Ẹ': 'E', 'ẹ́': 'e', 'Ẹ́': 'E', 'ẹ̀': 'e', 'Ẹ̀': 'E',
    'ṣ': 's', 'Ṣ': 'S', 'ń': 'n', 'Ń': 'N', 'ǹ': 'n', 'Ǹ': 'N',
    'ŋ': 'n', 'Ŋ': 'N', 'ñ': 'n', 'Ñ': 'N', 'ị': 'i', 'Ị': 'I',
    'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a',
    'Á': 'A', 'À': 'A', 'Â': 'A', 'Ã': 'A', 'Ä': 'A', 'Å': 'A',
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e',
    'É': 'E', 'È': 'E', 'Ê': 'E', 'Ë': 'E',
    'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i',
    'Í': 'I', 'Ì': 'I', 'Î': 'I', 'Ï': 'I',
    'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ō': 'o',
    'Ó': 'O', 'Ò': 'O', 'Ô': 'O', 'Õ': 'O', 'Ö': 'O',
    'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ū': 'u',
    'Ú': 'U', 'Ù': 'U', 'Û': 'U', 'Ü': 'U',
    'ç': 'c', 'ć': 'c', 'č': 'c', 'Ç': 'C', 'Ć': 'C', 'Č': 'C',
    'ź': 'z', 'ż': 'z', 'ž': 'z', 'Ź': 'Z', 'Ż': 'Z', 'Ž': 'Z',
  };

  /// Normalizes tone marks and diacritics (Yoruba, Igbo, Efik, Latin) to their base characters.
  static String normalizeDiacritics(String text) {
    if (text.isEmpty) return '';
    final buffer = StringBuffer();
    for (int i = 0; i < text.length; i++) {
      final char = text[i];
      buffer.write(_diacriticMap[char] ?? char);
    }
    return buffer.toString();
  }

  /// Curated Nigerian Pidgin / colloquial → standard-English expansions, tried
  /// as per-position OR alternatives inside the AND tier so "no dey" also
  /// matches "not"/"don't" + "is/are" without loosening the AND semantics.
  static const Map<String, List<String>> _synonyms = {
    'no': ['not', "don't"],
    'dey': ['is', 'are', 'am'],
    'na': ['is', 'it'],
    'wetin': ['what'],
    'abeg': ['please'],
    'una': ['you'],
    'sabi': ['know'],
    'wey': ['that', 'which'],
    'wan': ['want'],
    'padi': ['friend'],
    'vex': ['angry'],
    'wahala': ['trouble'],
    'imela': ['thanks'],
  };

  /// One FTS5 atom for a query token. Short tokens (1–2 chars) match the whole
  /// token only — a prefix `*` on them ("no"* → Nothing/North/…) floods the
  /// candidate set with irrelevant matches.
  static String _ftsAtom(String token, {List<String>? synonyms}) {
    final exact = token.length >= 3 ? '"$token"*' : '"$token"';
    if (synonyms == null || synonyms.isEmpty) return exact;
    final alts = synonyms.map((s) => _ftsAtom(s)).join(' OR ');
    return '($exact OR $alts)';
  }

  /// Tokenizes and prepares a query for ranking and SQLite FTS5 searches.
  static ({
    String queryLower,
    List<String> rawTokens,
    List<String> evalTokens,
    String ftsTokens,
  }) prepareQuery(String query) {
    final clean = query.trim();
    final normalized = normalizeDiacritics(clean);
    final queryLower = normalized.toLowerCase();
    final rawTokens = normalized
        .replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((w) => w.toLowerCase())
        .toList();

    final meaningfulTokens = rawTokens.where((t) => !_stopWords.contains(t)).toList();
    final evalTokens = meaningfulTokens.isNotEmpty ? meaningfulTokens : rawTokens;

    // Explicit AND: FTS5 rejects implicit AND between parenthesized groups,
    // which synonym-expanded atoms produce.
    final andTier = evalTokens
        .map((w) => _ftsAtom(w, synonyms: _synonyms[w]))
        .join(' AND ');

    // Two-tier FTS query (same shape as the bible search):
    //  '"all raw tokens"' — verbatim phrase with stop words kept, so exact-
    //    lyric intent like "i love you lord" stays searchable;
    //  OR ("sig"* AND "sig"*) — broad AND net over significant tokens.
    // Phrase tier only added when stop words actually dropped tokens,
    // otherwise the OR half selects an identical candidate set for nothing.
    final ftsTokens = rawTokens.isEmpty || rawTokens.length == evalTokens.length
        ? andTier
        : '"${rawTokens.join(' ')}" OR ($andTier)';

    return (
      queryLower: queryLower,
      rawTokens: rawTokens,
      evalTokens: evalTokens,
      ftsTokens: ftsTokens,
    );
  }

  /// Calculates relevance score for a [SongItem].
  ///
  /// Score hierarchy:
  /// 1. Exact / Prefix Title matches: 50,000 - 100,000+ pts
  /// 2. Word-level Title matches: 25,000 - 45,000 pts
  /// 3. Exact / Prefix Artist matches: 35,000 - 60,000 pts
  /// 4. Word-level Artist matches: 15,000 - 30,000 pts
  /// 5. Full phrase lyrics matches: 10,000 - 15,000 pts
  /// 6. Individual verse/chorus lyrics matches: 300 - 3,000 pts
  static double scoreSong({
    required String title,
    required String artist,
    required List<SongSection> sections,
    required String queryLower,
    required List<String> evalTokens,
  }) {
    if (queryLower.isEmpty || evalTokens.isEmpty) return 0.0;

    final tLower = normalizeDiacritics(title).toLowerCase().trim();
    final aLower = normalizeDiacritics(artist).toLowerCase().trim();
    double score = 0.0;

    final tWords = tLower
        .replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final aWords = aLower
        .replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();

    final totalTokens = evalTokens.length;

    // 1. TITLE MATCHING (Highest priority)
    if (tLower == queryLower) {
      score += 100000.0;
    } else if (tLower.startsWith(queryLower)) {
      score += 60000.0;
    } else if (tLower.contains(queryLower)) {
      score += 25000.0;
    }

    int titleMatchedTokens = 0;
    for (final tok in evalTokens) {
      for (final tw in tWords) {
        if (tw == tok) {
          titleMatchedTokens++;
          score += 3000.0;
          break;
        } else if (tok.length >= 2 && tw.startsWith(tok)) {
          titleMatchedTokens++;
          score += 2000.0;
          break;
        }
      }
    }

    if (titleMatchedTokens == totalTokens && totalTokens > 0) {
      score += 30000.0;
      final minLen = queryLower.length < tLower.length ? queryLower.length : tLower.length;
      final maxLen = queryLower.length > tLower.length ? queryLower.length : tLower.length;
      if (maxLen > 0) {
        score += (minLen / maxLen) * 3000.0;
      }
    } else if (titleMatchedTokens > 0) {
      final ratio = titleMatchedTokens / totalTokens;
      score += ratio * 5000.0;
    }

    // 2. ARTIST / WRITER MATCHING (Second priority)
    if (aLower == queryLower) {
      score += 60000.0;
    } else if (aLower.startsWith(queryLower)) {
      score += 35000.0;
    } else if (aLower.contains(queryLower)) {
      score += 20000.0;
    }

    int artistMatchedTokens = 0;
    for (final tok in evalTokens) {
      for (final aw in aWords) {
        if (aw == tok) {
          artistMatchedTokens++;
          score += 2000.0;
          break;
        } else if (tok.length >= 2 && aw.startsWith(tok)) {
          artistMatchedTokens++;
          score += 1200.0;
          break;
        }
      }
    }

    if (artistMatchedTokens == totalTokens && totalTokens > 0) {
      score += 20000.0;
    } else if (artistMatchedTokens > 0) {
      final ratio = artistMatchedTokens / totalTokens;
      score += ratio * 4000.0;
    }

    // 3. LYRICS MATCHING (Verses, Choruses, Bridges)
    bool matchedLyricsFullPhrase = false;
    final Set<String> lyricsMatchedTokens = {};
    bool chorusHit = false;

    for (final sec in sections) {
      final isChorus = sec.name.toLowerCase().contains('chorus');
      for (final line in sec.lines) {
        final lLower = normalizeDiacritics(line).toLowerCase();
        if (totalTokens >= 2 && lLower.contains(queryLower)) {
          matchedLyricsFullPhrase = true;
          if (isChorus) chorusHit = true;
        }

        for (final tok in evalTokens) {
          if (tok.length >= 3 && lLower.contains(tok)) {
            lyricsMatchedTokens.add(tok);
          }
        }
      }
    }

    if (matchedLyricsFullPhrase) {
      score += chorusHit ? 15000.0 : 10000.0;
    }

    if (lyricsMatchedTokens.length == totalTokens && totalTokens > 0) {
      score += chorusHit ? 3000.0 : 1500.0;
    } else if (lyricsMatchedTokens.isNotEmpty) {
      final lyricRatio = lyricsMatchedTokens.length / totalTokens;
      score += lyricRatio * (chorusHit ? 600.0 : 300.0);
    }

    return score;
  }

  /// Ranks an iterable of [SongItem]s according to relevance to [query].
  ///
  /// [usage] optionally supplies per-song congregation usage (count + last
  /// used epoch ms). It only breaks ties between songs with identical
  /// relevance scores — it can never promote a lyric-only match past a real
  /// title/artist match, and capping it at the call site keeps popularity
  /// from manufacturing relevance.
  static List<SongItem> rankSongs(
    Iterable<SongItem> songs,
    String query, {
    Map<String, ({int count, int lastUsed})>? usage,
  }) {
    final qPrep = prepareQuery(query);
    if (qPrep.queryLower.isEmpty) return songs.toList();

    final scored = <({SongItem song, double score})>[];
    for (final song in songs) {
      final score = scoreSong(
        title: song.title,
        artist: song.artist,
        sections: song.sections,
        queryLower: qPrep.queryLower,
        evalTokens: qPrep.evalTokens,
      );
      if (score > 0) {
        scored.add((song: song, score: score));
      }
    }

    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final byCount = (usage?[b.song.id]?.count ?? 0)
          .compareTo(usage?[a.song.id]?.count ?? 0);
      if (byCount != 0) return byCount;
      return (usage?[b.song.id]?.lastUsed ?? 0)
          .compareTo(usage?[a.song.id]?.lastUsed ?? 0);
    });
    return scored.map((item) => item.song).toList();
  }

  static final LinkedHashMap<String, LyricMatchResult?> _lyricMatchCache = LinkedHashMap();

  /// Finds the single best matching lyric line across all sections of a [song] for a given [query].
  static LyricMatchResult? findBestLyricMatch(SongItem song, String query) {
    final clean = query.trim();
    if (clean.length < 2) return null;

    final cacheKey = '${song.id}|${clean.toLowerCase()}';
    if (_lyricMatchCache.containsKey(cacheKey)) {
      final result = _lyricMatchCache.remove(cacheKey);
      _lyricMatchCache[cacheKey] = result;
      return result;
    }

    final qPrep = prepareQuery(clean);
    if (qPrep.queryLower.isEmpty) return null;

    LyricMatchResult? bestResult;
    double bestScore = 0.0;

    final totalTokens = qPrep.evalTokens.isNotEmpty ? qPrep.evalTokens.length : qPrep.rawTokens.length;
    final tokensToMatch = qPrep.evalTokens.isNotEmpty ? qPrep.evalTokens : qPrep.rawTokens;

    for (int secIdx = 0; secIdx < song.sections.length; secIdx++) {
      final sec = song.sections[secIdx];
      final isChorus = sec.name.toLowerCase().contains('chorus');

      for (int lineIdx = 0; lineIdx < sec.lines.length; lineIdx++) {
        final rawLine = sec.lines[lineIdx];
        final parsed = ParsedLyricLine.parse(rawLine);

        // Evaluate primary line
        final pLower = normalizeDiacritics(parsed.primary).toLowerCase();
        double lineScore = 0.0;
        bool isFull = false;

        if (pLower.contains(qPrep.queryLower)) {
          lineScore += 1000.0;
          isFull = true;
        }

        int matchedCount = 0;
        for (final tok in tokensToMatch) {
          if (tok.length >= 2 && pLower.contains(tok)) {
            matchedCount++;
          }
        }

        if (totalTokens > 0 && matchedCount > 0) {
          lineScore += (matchedCount / totalTokens) * 500.0;
        }

        if (isChorus && lineScore > 0) {
          lineScore += 50.0;
        }

        // Evaluate translation if present
        if (parsed.hasTranslation) {
          final tLower = normalizeDiacritics(parsed.translation!).toLowerCase();
          if (tLower.contains(qPrep.queryLower)) {
            lineScore += 800.0;
            isFull = true;
          }
          int tMatched = 0;
          for (final tok in tokensToMatch) {
            if (tok.length >= 2 && tLower.contains(tok)) {
              tMatched++;
            }
          }
          if (totalTokens > 0 && tMatched > 0) {
            lineScore += (tMatched / totalTokens) * 400.0;
          }
        }

        if (lineScore > bestScore && (isFull || matchedCount >= 1 || (totalTokens <= 1 && matchedCount == totalTokens))) {
          bestScore = lineScore;
          bestResult = LyricMatchResult(
            sectionIndex: secIdx,
            sectionName: sec.name,
            lineIndex: lineIdx,
            lineText: parsed.primary,
            translation: parsed.translation,
            isFullPhraseMatch: isFull,
            score: lineScore,
          );
        }
      }
    }

    if (_lyricMatchCache.length >= 2000) {
      final evictCount = _lyricMatchCache.length ~/ 2;
      final keys = _lyricMatchCache.keys.take(evictCount).toList();
      for (final k in keys) {
        _lyricMatchCache.remove(k);
      }
    }
    _lyricMatchCache[cacheKey] = bestResult;

    return bestResult;
  }
}

/// Metadata about a matched lyric line in a song search result.
class LyricMatchResult {
  final int sectionIndex;
  final String sectionName;
  final int lineIndex;
  final String lineText;
  final String? translation;
  final bool isFullPhraseMatch;
  final double score;

  const LyricMatchResult({
    required this.sectionIndex,
    required this.sectionName,
    required this.lineIndex,
    required this.lineText,
    this.translation,
    this.isFullPhraseMatch = false,
    required this.score,
  });
}
