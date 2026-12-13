import 'dart:collection';
import '../models/models.dart';

/// Prepared query tokens produced by [SongSearchRanker.prepareQuery]; pass it
/// back into [SongSearchRanker.rankSongs] to avoid preparing the same query
/// twice per search.
///
/// [queryLower] keeps punctuation so it can be bound straight into the SQL
/// `LIKE`/equality predicates, which compare against raw normalized columns.
/// [phraseQuery] is the punctuation-free form used by every Dart-side phrase
/// match (see [SongSearchRanker.phraseText]).
typedef PreparedSongQuery = ({
  String queryLower,
  String phraseQuery,
  String phraseFts,
  List<String> rawTokens,
  List<String> evalTokens,
  String ftsTokens,
});

/// Normalized, tokenized lyric data for one song's sections. Cached per
/// `SongItem.sections` list identity (the list is final on SongItem, and a
/// song edit produces a new list), so each song's lyrics are normalized once
/// instead of on every keystroke that rescores it.
///
/// [lineLowers] holds the [phraseText] form (punctuation collapsed to spaces)
/// so [phraseMatchQuality] sees real word boundaries; the word sets below are
/// derived from the same string, so they are unaffected.
class _SongLyricNorm {
  final List<String> lineLowers; // flattened (section, line) normalized text
  final List<bool> isChorus; // one flag per line, flattened
  final Set<String> allWords;
  final Set<String> chorusWords;

  _SongLyricNorm({
    required this.lineLowers,
    required this.isChorus,
    required this.allWords,
    required this.chorusWords,
  });
}

/// Single Source of Truth (SSOT) for song relevance ranking across Chancel.
///
/// Ensures Title and Artist/Writer matches take strict priority over verse/chorus lyrics,
/// while still allowing full-phrase lyric searches to surface relevant songs.
abstract final class SongSearchRanker {
  /// Score added per phrase tier. Must stay comfortably above the maximum
  /// additive score a phrase-less song can reach (coverage alone stacks to
  /// ~325,000 pts), so that an exact contiguous phrase match can never be
  /// outranked by scattered bag-of-words relevance.
  static const double _phraseTierStep = 1000000.0;
  // English stop words that are NOT common functional words or verbs in
  // African or regional languages (e.g. 'to', 'so' in Yoruba/Igbo/Hausa).
  static const Set<String> _stopWords = {
    'a',
    'an',
    'and',
    'the',
    'in',
    'on',
    'at',
    'for',
    'of',
    'with',
    'by',
    'from',
    'is',
    'it',
    'your',
    'our',
    'their',
    'when',
    'that',
  };

  static const Map<String, String> _diacriticMap = {
    // Yoruba & Efik Tone Marks (sub-dots and vowels)
    'ọ': 'o', 'Ọ': 'O', 'ọ́': 'o', 'Ọ́': 'O', 'ọ̀': 'o', 'Ọ̀': 'O',
    'ẹ': 'e', 'Ẹ': 'E', 'ẹ́': 'e', 'Ẹ́': 'E', 'ẹ̀': 'e', 'Ẹ̀': 'E',
    'ṣ': 's', 'Ṣ': 'S',
    // Igbo Sub-dots & Nasals
    'ị': 'i', 'Ị': 'I', 'ị́': 'i', 'Ị́': 'I', 'ị̀': 'i', 'Ị̀': 'I',
    'ụ': 'u', 'Ụ': 'U', 'ụ́': 'u', 'Ụ́': 'U', 'ụ̀': 'u', 'Ụ̀': 'U',
    'ń': 'n', 'Ń': 'N', 'ǹ': 'n', 'Ǹ': 'N',
    'ṅ': 'n', 'Ṅ': 'N', 'ŋ': 'n', 'Ŋ': 'N', 'ñ': 'n', 'Ñ': 'N',
    // Hausa Hooked Characters
    'ɓ': 'b', 'Ɓ': 'B',
    'ɗ': 'd', 'Ɗ': 'D',
    'ƙ': 'k', 'Ƙ': 'K',
    'ƴ': 'y', 'Ƴ': 'Y',
    // Additional African Phonetic Characters (Ewe/Twi/Ga/Yoruba/Efik)
    'ɛ': 'e', 'Ɛ': 'E',
    'ɔ': 'o', 'Ɔ': 'O',
    'ʋ': 'v', 'Ʋ': 'V',
    'ɣ': 'g', 'Ɣ': 'G',
    // Latin / Romance / Germanic Vowels & Accents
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
    'æ': 'ae', 'Æ': 'AE', 'œ': 'oe', 'Œ': 'OE', 'ß': 'ss',
  };

  /// Returns whether [code] is a Unicode combining diacritical mark.
  static bool isCombiningDiacritic(int code) =>
      (code >= 0x0300 && code <= 0x036F) || // Combining Diacritical Marks
      (code >= 0x1AB0 &&
          code <= 0x1AFF) || // Combining Diacritical Marks Extended
      (code >= 0x1DC0 &&
          code <= 0x1DFF) || // Combining Diacritical Marks Supplement
      (code >= 0x20D0 &&
          code <= 0x20FF) || // Combining Diacritical Marks for Symbols
      (code >= 0xFE20 && code <= 0xFE2F); // Combining Half Marks

  /// Normalizes tone marks and diacritics (Yoruba, Igbo, Efik, Latin) to their base characters,
  /// stripping both precomposed characters and decomposed combining marks.
  /// Also unifies curly quotes/apostrophes into standard single quote for uniform contraction handling.
  static String normalizeDiacritics(String text) {
    if (text.isEmpty) return '';
    final buffer = StringBuffer();
    for (int i = 0; i < text.length; i++) {
      final char = text[i];
      if (char == '\u2019' || char == '\u2018' || char == '`') {
        buffer.write("'");
        continue;
      }
      final mapped = _diacriticMap[char];
      if (mapped != null) {
        buffer.write(mapped);
      } else if (!isCombiningDiacritic(char.codeUnitAt(0))) {
        buffer.write(char);
      }
    }
    return buffer.toString();
  }

  /// Exposes the diacritic mapping table for monotonic character alignment.
  static String? mapDiacritic(String char) => _diacriticMap[char];

  /// Normalizes text for search index and query matching:
  /// 1. Maps all African & Latin diacritics and tone marks to base ASCII.
  /// 2. Converts to lowercase.
  /// 3. Normalizes curly quotes/apostrophes (`’`, `‘`, ``` ` ```) to standard `'`.
  /// 4. Removes apostrophes (`t'o` -> `to`, `l'ogo` -> `logo`, `don't` -> `dont`)
  ///    so queries typed with or without apostrophe match seamlessly.
  static String normalizeForSearch(String text) {
    if (text.isEmpty) return '';
    return normalizeDiacritics(text).toLowerCase().replaceAll("'", '');
  }

  /// Punctuation-free, whitespace-collapsed form used for every phrase
  /// comparison in the ranker (titles, artists, lyrics, and the query).
  ///
  /// [normalizeForSearch] deliberately keeps punctuation so its output stays
  /// bindable into the SQL `LIKE` predicates, but that means a comma or dash
  /// sitting between two words silently breaks an otherwise word-for-word
  /// sequence: the lyric "Lord, come and give you" would not register as a
  /// phrase hit for the query "lord come", and would fall back to bag-of-words
  /// scoring. Collapsing every non-word character to a space makes phrase
  /// matching genuinely word-for-word while keeping word boundaries intact.
  static String phraseText(String text) {
    if (text.isEmpty) return '';
    return normalizeForSearch(
      text,
    ).replaceAll(_kNonWordChars, ' ').replaceAll(_kWhitespaceRun, ' ').trim();
  }

  /// Curated worship transliterations and Nigerian Pidgin expansions,
  /// matching alternative spellings (e.g. "yaweh" ↔ "yahweh" ↔ "yhwh") seamlessly.
  static const Map<String, List<String>> _synonyms = {
    // Worship & Divine names / transliterations
    'yaweh': ['yahweh', 'yhwh'],
    'yahweh': ['yaweh', 'yhwh'],
    'yhwh': ['yahweh', 'yaweh'],
    'yahwe': ['yahweh', 'yaweh'],
    'hallelujah': ['alleluia', 'halleluiah', 'halleluyah'],
    'alleluia': ['hallelujah', 'halleluiah'],
    'halleluiah': ['hallelujah', 'alleluia'],
    'halleluyah': ['hallelujah', 'alleluia'],
    'hosanna': ['hosannah'],
    'hosannah': ['hosanna'],
    'adonai': ['adonay'],
    'adonay': ['adonai'],

    // Nigerian Pidgin / colloquial expansions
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

  /// Returns known worship, phonetic, or language synonyms for [token].
  static List<String>? getSynonyms(String token) => _synonyms[token];

  /// One FTS5 atom for a query token. Short tokens (1–2 chars) match the whole
  /// token only — a prefix `*` on them ("no"* → Nothing/North/…) floods the
  /// candidate set with irrelevant matches.
  static String _ftsAtom(String token, {List<String>? synonyms}) {
    final exact = token.length >= 3 ? '"$token"*' : '"$token"';
    if (synonyms == null || synonyms.isEmpty) return exact;
    final alts = synonyms.map((s) => _ftsAtom(s)).join(' OR ');
    return '($exact OR $alts)';
  }

  static bool _isWordCode(int code) =>
      (code >= 48 && code <= 57) || // 0-9
      (code >= 65 && code <= 90) || // A-Z
      (code >= 97 && code <= 122); // a-z

  // Hot-path regexes, hoisted so searches don't recompile them per field per
  // song per keystroke.
  static final RegExp _kNonWordChars = RegExp(r'[^a-zA-Z0-9\s]');
  static final RegExp _kWhitespaceRun = RegExp(r'\s+');

  static final Expando<_SongLyricNorm> _lyricNormCache = Expando();

  /// Folded title/artist per immutable [SongItem]. Only lyrics were memoized
  /// before, so every keystroke re-folded the title and artist of every
  /// candidate (two diacritic passes + two regex passes each).
  static final Expando<({String title, String artist})> _songTextCache =
      Expando('SongSearchRanker.songText');

  /// Folded title/artist for [song], cached for the song's lifetime.
  static ({String title, String artist}) normalizedTitleArtist(SongItem song) {
    final cached = _songTextCache[song];
    if (cached != null) return cached;
    final text = (
      title: phraseText(song.title),
      artist: phraseText(song.artist),
    );
    _songTextCache[song] = text;
    return text;
  }

  /// Returns the cached normalized lyric data for [sections], computing it on
  /// first sight of that list. Keyed by identity — song edits build a new
  /// sections list, so stale entries are never reused and Expando entries
  /// die with their song (no leak).
  static _SongLyricNorm _lyricNormFor(List<SongSection> sections) {
    final cached = _lyricNormCache[sections];
    if (cached != null) return cached;

    final lineLowers = <String>[];
    final lineChorus = <bool>[];
    final allWords = <String>{};
    final chorusWords = <String>{};
    for (final sec in sections) {
      final isChorus = sec.name.toLowerCase().contains('chorus');
      for (final line in sec.lines) {
        final lLower = phraseText(line);
        lineLowers.add(lLower);
        lineChorus.add(isChorus);
        final words = lLower
            .replaceAll(_kNonWordChars, ' ')
            .split(_kWhitespaceRun)
            .where((w) => w.isNotEmpty);
        allWords.addAll(words);
        if (isChorus) chorusWords.addAll(words);
      }
    }
    final norm = _SongLyricNorm(
      lineLowers: lineLowers,
      isChorus: lineChorus,
      allWords: allWords,
      chorusWords: chorusWords,
    );
    _lyricNormCache[sections] = norm;
    return norm;
  }

  /// Evaluates phrase match quality:
  /// 2 = Exact word-boundary match (e.g. "full of your" in "the earth is full of your glory")
  /// 1 = Prefix phrase match (e.g. "full of you" in "full of your glory")
  /// 0 = No phrase match
  ///
  /// Both [text] and [queryLower] are expected to already be in [phraseText]
  /// form so punctuation never splits a genuine word-for-word sequence.
  static int phraseMatchQuality(
    String text,
    String queryLower,
    List<String> rawTokens,
  ) {
    if (text.isEmpty || queryLower.isEmpty) return 0;
    int start = 0;
    int bestQuality = 0;

    while (start < text.length) {
      final idx = text.indexOf(queryLower, start);
      if (idx == -1) break;

      final prevIsWord = idx > 0 && _isWordCode(text.codeUnitAt(idx - 1));
      if (!prevIsWord) {
        final endIdx = idx + queryLower.length;
        if (endIdx >= text.length) {
          return 2; // Exact word match to end of string
        }
        final nextCode = text.codeUnitAt(endIdx);
        if (!_isWordCode(nextCode)) {
          return 2; // Exact word-boundary match
        } else if (rawTokens.length >= 2) {
          // Trailing word continuation (e.g. "full of you" -> "full of your")
          bestQuality = 1;
        }
      }
      start = idx + 1;
    }
    return bestQuality;
  }

  /// Tokenizes and prepares a query for ranking and SQLite FTS5 searches.
  static PreparedSongQuery prepareQuery(String query) {
    final clean = query.trim();
    final normalized = normalizeForSearch(clean);
    final queryLower = normalized.replaceAll(_kWhitespaceRun, ' ');
    final phraseQuery = phraseText(clean);
    final rawTokens = normalized
        .replaceAll(_kNonWordChars, ' ')
        .split(_kWhitespaceRun)
        .where((w) => w.isNotEmpty)
        .toList();

    final meaningfulTokens = rawTokens
        .where((t) => !_stopWords.contains(t))
        .toList();
    final evalTokens = meaningfulTokens.isNotEmpty
        ? meaningfulTokens
        : rawTokens;

    // Explicit AND: FTS5 rejects implicit AND between parenthesized groups,
    // which synonym-expanded atoms produce.
    final andTier = evalTokens
        .map((w) => _ftsAtom(w, synonyms: _synonyms[w]))
        .join(' AND ');

    // Two-tier FTS query:
    // 1. Exact / prefix phrase: '"all raw tokens"*' and synonym phrase expansions.
    // 2. Broad AND net over significant tokens.
    //
    // [phraseFts] is the phrase half on its own. Callers run it as a separate
    // pre-filter so exact phrase hits reach the Dart re-rank window even when
    // the SQL `LIKE` boost misses them (that boost is punctuation-sensitive,
    // while the FTS tokenizer is not, so "Lord, come" and "we're" style
    // phrases were landing past the window and were never re-scored).
    final String phraseFts;
    final String ftsTokens;
    if (rawTokens.isEmpty) {
      phraseFts = '';
      ftsTokens = '';
    } else if (rawTokens.length >= 2) {
      final phrase = rawTokens.join(' ');
      final altPhrases = <String>[];
      for (int i = 0; i < rawTokens.length; i++) {
        final syns = _synonyms[rawTokens[i]];
        if (syns != null && syns.isNotEmpty) {
          for (final syn in syns) {
            final altList = List<String>.from(rawTokens);
            altList[i] = syn;
            altPhrases.add('"${altList.join(' ')}"*');
          }
        }
      }
      phraseFts = altPhrases.isNotEmpty
          ? '"$phrase"* OR ${altPhrases.join(' OR ')}'
          : '"$phrase"*';
      ftsTokens = '($phraseFts OR ($andTier))';
    } else {
      // A single token has no phrase form distinct from the AND tier.
      phraseFts = '';
      ftsTokens = andTier;
    }

    return (
      queryLower: queryLower,
      phraseQuery: phraseQuery,
      phraseFts: phraseFts,
      rawTokens: rawTokens,
      evalTokens: evalTokens,
      ftsTokens: ftsTokens,
    );
  }

  /// Calculates relevance score for a [SongItem].
  ///
  /// Score hierarchy (see also [_phraseTierStep]):
  /// 1. Exact / Prefix Phrase matches (Title, Chorus, Lyrics, Artist): 110,000 - 200,000+ pts
  ///    (Exact phrase matches wherever they appear strictly beat partial token title matches)
  /// 2. Multi-word Token Coverage (Title+Artist cross-match, Chorus, Lyrics): 30,000 - 95,000 pts
  /// 3. Partial Token matches: 300 - 35,000 pts
  ///
  /// The tiers above are additive, so on their own they let a song that merely
  /// *contains every query token* somewhere outscore a song holding the exact
  /// phrase: coverage can stack past 300,000 pts (cross-field 95k + title 75k +
  /// artist 65k + chorus 45k + lyrics 30k) while a lyric phrase hit is worth
  /// 120-145k. That is why searching a short phrase surfaced scattered,
  /// fragmented matches above the real one, and why widening the query made it
  /// appear — a longer query dilutes coverage but keeps the phrase. Phrase
  /// quality is therefore also applied as a *lexicographic* tier
  /// ([_phraseTierStep]) that no amount of coverage can outrank.
  /// [preparedPhrase] is the punctuation-free query from [prepareQuery]'
  /// [PreparedSongQuery.phraseQuery] — pass it whenever the query has already
  /// been prepared, which is every search path: it is a property of the query,
  /// not of the song, so deriving it per candidate re-normalized the same
  /// string once per song per keystroke. Omitted (tests, one-off calls) it is
  /// derived from [queryLower].
  static double scoreSong({
    required String title,
    required String artist,
    required List<SongSection> sections,
    required String queryLower,
    List<String>? rawTokens,
    List<String>? evalTokens,
    String? preparedPhrase,
    String? preparedTitle,
    String? preparedArtist,
  }) {
    if (queryLower.isEmpty) return 0.0;
    // Punctuation-free form: phrase matching must survive lyric punctuation
    // ("Lord, come" vs the query "lord come").
    final phraseQuery = preparedPhrase ?? phraseText(queryLower);
    if (phraseQuery.isEmpty) return 0.0;
    final tokens = (rawTokens != null && rawTokens.isNotEmpty)
        ? rawTokens
        : (evalTokens ?? const <String>[]);
    if (tokens.isEmpty) return 0.0;

    final tLower = preparedTitle ?? phraseText(title);
    final aLower = preparedArtist ?? phraseText(artist);
    double score = 0.0;

    final tWords = tLower
        .split(_kWhitespaceRun)
        .where((w) => w.isNotEmpty)
        .toSet();
    final aWords = aLower
        .split(_kWhitespaceRun)
        .where((w) => w.isNotEmpty)
        .toSet();

    final totalTokens = tokens.length;
    final isMultiWord = totalTokens >= 2;

    final altQueries = <String>[];
    if (tokens.length == 1) {
      final syns = _synonyms[tokens.first];
      if (syns != null) altQueries.addAll(syns);
    } else {
      for (int i = 0; i < tokens.length; i++) {
        final syns = _synonyms[tokens[i]];
        if (syns != null) {
          for (final syn in syns) {
            final alts = List<String>.from(tokens);
            alts[i] = syn;
            altQueries.add(alts.join(' '));
          }
        }
      }
    }

    // -----------------------------------------------------------------------
    // TIER 1: EXACT & PREFIX PHRASE MATCHING (100,000 - 200,000+ pts)
    // -----------------------------------------------------------------------

    // 1.1 Title Phrase Matching
    int tMatch = phraseMatchQuality(tLower, phraseQuery, tokens);
    bool tExact = tLower == phraseQuery;
    bool tStart = tLower.startsWith(phraseQuery);
    bool tContains = tLower.contains(phraseQuery);

    for (final alt in altQueries) {
      if (!tExact && tLower == alt) tExact = true;
      if (!tStart && tLower.startsWith(alt)) tStart = true;
      if (!tContains && tLower.contains(alt)) tContains = true;
      final q = phraseMatchQuality(tLower, alt, tokens);
      if (q > tMatch) tMatch = q;
    }

    if (tExact) {
      score += 200000.0;
    } else if (tStart) {
      score += 175000.0;
    } else if (tMatch == 2) {
      score += 150000.0;
    } else if (tMatch == 1) {
      score += 135000.0;
    } else if (tContains) {
      score += 120000.0;
    }

    // 1.2 Artist Phrase Matching
    int aMatch = phraseMatchQuality(aLower, phraseQuery, tokens);
    bool aExact = aLower == phraseQuery;
    bool aStart = aLower.startsWith(phraseQuery);
    bool aContains = aLower.contains(phraseQuery);

    for (final alt in altQueries) {
      if (!aExact && aLower == alt) aExact = true;
      if (!aStart && aLower.startsWith(alt)) aStart = true;
      if (!aContains && aLower.contains(alt)) aContains = true;
      final q = phraseMatchQuality(aLower, alt, tokens);
      if (q > aMatch) aMatch = q;
    }

    if (aExact) {
      score += 160000.0;
    } else if (aStart) {
      score += 140000.0;
    } else if (aMatch == 2) {
      score += 125000.0;
    } else if (aMatch == 1) {
      score += 115000.0;
    } else if (aContains) {
      score += 105000.0;
    }

    // 1.3 Lyrics Phrase Matching (Chorus vs Verses/Bridge)
    int bestLyricPhrase = 0; // 2 = exact word-boundary, 1 = prefix-phrase
    int chorusPhraseHit = 0;
    final norm = _lyricNormFor(sections);
    final Set<String> allLyricWords = norm.allWords;
    final Set<String> chorusWords = norm.chorusWords;

    final lineLowers = norm.lineLowers;
    final lineChorus = norm.isChorus;
    for (var li = 0; li < lineLowers.length; li++) {
      if (isMultiWord) {
        final line = lineLowers[li];
        var q = phraseMatchQuality(line, phraseQuery, tokens);
        for (final alt in altQueries) {
          final altQ = phraseMatchQuality(line, alt, tokens);
          if (altQ > q) q = altQ;
        }
        if (q > bestLyricPhrase) bestLyricPhrase = q;
        if (lineChorus[li] && q > chorusPhraseHit) chorusPhraseHit = q;
      }
    }

    if (isMultiWord) {
      if (chorusPhraseHit == 2) {
        score += 145000.0;
      } else if (chorusPhraseHit == 1) {
        score += 130000.0;
      } else if (bestLyricPhrase == 2) {
        score += 120000.0;
      } else if (bestLyricPhrase == 1) {
        score += 110000.0;
      }
    }

    // -----------------------------------------------------------------------
    // TIER 2: TOKEN COVERAGE (30,000 - 95,000 pts)
    // -----------------------------------------------------------------------
    int titleMatched = 0;
    int artistMatched = 0;
    int chorusMatched = 0;
    int lyricMatched = 0;

    for (final tok in tokens) {
      final syns = _synonyms[tok];
      final inTitle =
          tWords.contains(tok) || (syns != null && syns.any(tWords.contains));
      final inArtist =
          aWords.contains(tok) || (syns != null && syns.any(aWords.contains));
      final inChorus =
          chorusWords.contains(tok) ||
          (syns != null && syns.any(chorusWords.contains));
      final inLyrics =
          allLyricWords.contains(tok) ||
          (syns != null && syns.any(allLyricWords.contains));

      if (inTitle) titleMatched++;
      if (inArtist) artistMatched++;
      if (inChorus) chorusMatched++;
      if (inLyrics) lyricMatched++;
    }

    // Cross-field match: Artist + Title (e.g. "Sinach Way Maker")
    final combinedMeta = tokens
        .where((t) => tWords.contains(t) || aWords.contains(t))
        .length;
    if (isMultiWord &&
        combinedMeta == totalTokens &&
        titleMatched > 0 &&
        artistMatched > 0) {
      score += 95000.0;
    }

    // All tokens in Title
    if (titleMatched == totalTokens) {
      score += 75000.0;
      final ratio =
          phraseQuery.length / (tLower.isNotEmpty ? tLower.length : 1);
      score += (ratio > 1.0 ? 1.0 : ratio) * 10000.0;
    } else if (titleMatched > 0) {
      score += (titleMatched / totalTokens) * 35000.0;
    }

    // All tokens in Artist
    if (artistMatched == totalTokens) {
      score += 65000.0;
      final ratio =
          phraseQuery.length / (aLower.isNotEmpty ? aLower.length : 1);
      score += (ratio > 1.0 ? 1.0 : ratio) * 5000.0;
    } else if (artistMatched > 0) {
      score += (artistMatched / totalTokens) * 20000.0;
    }

    // All tokens in Chorus
    if (chorusMatched == totalTokens) {
      score += 45000.0;
    } else if (chorusMatched > 0) {
      score += (chorusMatched / totalTokens) * 15000.0;
    }

    // All tokens in Lyrics
    if (lyricMatched == totalTokens) {
      score += 30000.0;
    } else if (lyricMatched > 0) {
      score += (lyricMatched / totalTokens) * 10000.0;
    }

    return score +
        _phraseTier(
              tExact,
              tMatch,
              aExact,
              aMatch,
              tContains,
              aContains,
              bestLyricPhrase,
              isMultiWord,
            ) *
            _phraseTierStep;
  }

  /// Lexicographic phrase tier applied on top of the additive [scoreSong]
  /// score. Returns 5 (exact phrase in title) down to 0 (no phrase at all).
  ///
  /// Kept as a separate multiplier rather than folded into the additive score
  /// because the additive tiers alone cannot express "an exact phrase always
  /// wins": coverage points can exceed any fixed phrase bonus.
  static int _phraseTier(
    bool tExact,
    int tMatch,
    bool aExact,
    int aMatch,
    bool tContains,
    bool aContains,
    int bestLyricPhrase,
    bool isMultiWord,
  ) {
    if (tExact || tMatch == 2) return 5; // exact phrase in TITLE
    if (aExact || aMatch == 2) return 4; // exact phrase in ARTIST
    if (isMultiWord && bestLyricPhrase == 2) return 3; // exact phrase in LYRICS
    if (tMatch == 1 || aMatch == 1 || bestLyricPhrase == 1) {
      return 2; // query is a prefix of a longer phrase
    }
    if (tContains || aContains) return 1; // raw substring only
    return 0; // bag of words / fuzzy
  }

  /// Returns the top custom-song matches for [query], ordered by relevance.
  /// This is used by the worker isolate to give SQL FTS hits first chance at the
  /// re-rank window before weaker custom-song token matches consume the cap.
  static List<SongItem> pickTopCustomMatches(
    Iterable<SongItem> songs,
    String query, {
    PreparedSongQuery? qPrep,
    int cap = 0,
  }) {
    final prep = qPrep ?? prepareQuery(query);
    if (prep.phraseQuery.isEmpty) return const [];

    final scored = <({SongItem song, double score})>[];
    for (final song in songs) {
      final text = normalizedTitleArtist(song);
      final score = scoreSong(
        title: song.title,
        artist: song.artist,
        sections: song.sections,
        queryLower: prep.queryLower,
        preparedPhrase: prep.phraseQuery,
        preparedTitle: text.title,
        preparedArtist: text.artist,
        rawTokens: prep.rawTokens,
        evalTokens: prep.evalTokens,
      );
      if (score > 0) {
        scored.add((song: song, score: score));
      }
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    if (cap > 0) {
      return scored.take(cap).map((item) => item.song).toList();
    }
    return scored.map((item) => item.song).toList();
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
    PreparedSongQuery? qPrep,
    int cap = 0,
  }) {
    final prep = qPrep ?? prepareQuery(query);
    if (prep.phraseQuery.isEmpty) return songs.toList();

    // With [cap] > 0 only the head of an already SQL-ordered candidate window
    // is re-scored in Dart; the tail keeps its SQL order untouched. SQL has
    // applied the same relevance hierarchy, so re-scoring the whole window
    // just duplicates work per keystroke.
    final List<SongItem> head;
    final List<SongItem> tail;
    if (cap > 0) {
      head = songs.take(cap).toList();
      tail = songs.skip(cap).toList();
    } else {
      head = songs.toList();
      tail = const [];
    }

    // Pre-resolve usage counts so the comparator does zero map lookups per
    // comparison (4 lookups per pair used to mean ~2,700 probes per keystroke).
    final scored = <({SongItem song, double score, int count, int lastUsed})>[];
    for (final song in head) {
      final text = normalizedTitleArtist(song);
      final score = scoreSong(
        title: song.title,
        artist: song.artist,
        sections: song.sections,
        queryLower: prep.queryLower,
        preparedPhrase: prep.phraseQuery,
        preparedTitle: text.title,
        preparedArtist: text.artist,
        rawTokens: prep.rawTokens,
        evalTokens: prep.evalTokens,
      );
      if (score > 0) {
        final u = usage?[song.id];
        scored.add((
          song: song,
          score: score,
          count: u?.count ?? 0,
          lastUsed: u?.lastUsed ?? 0,
        ));
      }
    }

    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final byCount = b.count.compareTo(a.count);
      if (byCount != 0) return byCount;
      return b.lastUsed.compareTo(a.lastUsed);
    });
    return [...scored.map((item) => item.song), ...tail];
  }

  static final LinkedHashMap<String, LyricMatchResult?> _lyricMatchCache =
      LinkedHashMap();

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
    if (qPrep.phraseQuery.isEmpty) return null;

    LyricMatchResult? bestResult;
    double bestScore = 0.0;

    final totalTokens = qPrep.rawTokens.isNotEmpty
        ? qPrep.rawTokens.length
        : qPrep.evalTokens.length;
    final tokensToMatch = qPrep.rawTokens.isNotEmpty
        ? qPrep.rawTokens
        : qPrep.evalTokens;

    for (int secIdx = 0; secIdx < song.sections.length; secIdx++) {
      final sec = song.sections[secIdx];
      final isChorus = sec.name.toLowerCase().contains('chorus');

      for (int lineIdx = 0; lineIdx < sec.lines.length; lineIdx++) {
        final rawLine = sec.lines[lineIdx];
        final parsed = ParsedLyricLine.parse(rawLine);

        // Evaluate primary line
        final pLower = phraseText(parsed.primary);
        double lineScore = 0.0;
        bool isFull = false;

        final phraseQ = phraseMatchQuality(
          pLower,
          qPrep.phraseQuery,
          qPrep.rawTokens,
        );
        if (phraseQ == 2) {
          lineScore += 2000.0;
          isFull = true;
        } else if (phraseQ == 1) {
          lineScore += 1500.0;
          isFull = true;
        } else if (pLower.contains(qPrep.phraseQuery)) {
          lineScore += 1000.0;
          isFull = true;
        }

        int matchedCount = 0;
        for (final tok in tokensToMatch) {
          final syns = _synonyms[tok];
          final inP =
              (tok.length >= 2 && pLower.contains(tok)) ||
              (syns != null &&
                  syns.any((s) => s.length >= 2 && pLower.contains(s)));
          if (inP) {
            matchedCount++;
          }
        }

        if (totalTokens > 0 && matchedCount > 0) {
          lineScore += (matchedCount / totalTokens) * 500.0;
        }

        if (isChorus && lineScore > 0) {
          lineScore += 100.0;
        }

        // Evaluate translation if present
        if (parsed.hasTranslation) {
          final tLower = phraseText(parsed.translation!);
          final tPhraseQ = phraseMatchQuality(
            tLower,
            qPrep.phraseQuery,
            qPrep.rawTokens,
          );
          if (tPhraseQ == 2) {
            lineScore += 1600.0;
            isFull = true;
          } else if (tPhraseQ == 1) {
            lineScore += 1200.0;
            isFull = true;
          } else if (tLower.contains(qPrep.phraseQuery)) {
            lineScore += 800.0;
            isFull = true;
          }

          int tMatched = 0;
          for (final tok in tokensToMatch) {
            final syns = _synonyms[tok];
            final inT =
                (tok.length >= 2 && tLower.contains(tok)) ||
                (syns != null &&
                    syns.any((s) => s.length >= 2 && tLower.contains(s)));
            if (inT) {
              tMatched++;
            }
          }
          if (totalTokens > 0 && tMatched > 0) {
            lineScore += (tMatched / totalTokens) * 400.0;
          }
        }

        if (lineScore > bestScore &&
            (isFull ||
                matchedCount >= 1 ||
                (totalTokens <= 1 && matchedCount == totalTokens))) {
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
