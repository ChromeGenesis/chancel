import 'package:flutter/foundation.dart';

import 'song_search_ranker.dart';

/// Minimal metadata the typo-tolerant search needs. Kept separate from
/// [SongItem] so the worker can score the whole catalogue without decoding
/// lyric JSON for every song.
typedef SongSearchMeta = ({String id, String title, String artist});

/// Last-resort, metadata-only match for queries that find nothing exact.
///
/// The exact FTS pass already accepts prefixes and punctuation-folded phrases.
/// What it cannot do is forgive a mistyped character: "wroship", "kign",
/// "hosana", or a missing space in "waymaker" all return nothing even though
/// the intended song is in the library.
///
/// This pass only runs when the exact search found zero results, and only
/// matches titles and artists. Every significant query token must find a word,
/// so a single loose comparison cannot drag an unrelated song in:
///
/// - exact word or prefix ("worsh" → Worship);
/// - adjacent title words joined ("waymaker" → Way Maker, "10000" → 10,000);
/// - same consonant skeleton, which catches the vowel swaps distance misses
///   ("grate" → Great, but not Grace);
/// - one insertion, deletion, substitution or adjacent transposition
///   ("wroship" → Worship, "kign" → King, "hosana" → Hosanna).
///
/// The corrected phrase is then matched against the title and artist as a
/// phrase, so the focused title outranks a long title that merely contains the
/// same words. Unknown one- and two-letter tokens are treated as connective
/// noise ("king og glory").
abstract final class SongSearchFuzzy {
  /// Returns up to [limit] song ids ordered best-first.
  static List<String> rankIds(
    Iterable<SongSearchMeta> songs,
    String query, {
    int limit = 12,
    Map<String, int> usage = const {},
  }) {
    final tokens = _tokens(query);
    if (tokens.isEmpty || limit <= 0) return const [];

    final candidates = <_Candidate>[];
    final seen = <String>{};
    for (final song in songs) {
      if (!seen.add(song.id)) continue;
      final candidate = _score(song, tokens);
      if (candidate == null) continue;
      candidate
        ..titleLength = song.title.length
        ..usage = usage[song.id] ?? 0;
      candidates.add(candidate);
    }
    candidates.sort(_compare);
    return candidates
        .take(limit)
        .map((candidate) => candidate.id)
        .toList(growable: false);
  }

  /// Exposed for unit tests; the search path only needs [rankIds].
  @visibleForTesting
  static bool withinOneEdit(String a, String b) {
    if (a == b) return true;
    final aLength = a.length;
    final bLength = b.length;
    if ((aLength - bLength).abs() > 1) return false;

    if (aLength == bLength) {
      var firstMismatch = -1;
      for (var i = 0; i < aLength; i++) {
        if (a.codeUnitAt(i) == b.codeUnitAt(i)) continue;
        if (firstMismatch == -1) {
          firstMismatch = i;
          continue;
        }
        // Two mismatches only survive when they are one adjacent swap.
        return i == firstMismatch + 1 &&
            a.codeUnitAt(firstMismatch) == b.codeUnitAt(i) &&
            a.codeUnitAt(i) == b.codeUnitAt(firstMismatch) &&
            _sameAfter(a, b, i + 1);
      }
      return true;
    }

    // One extra character in the longer string.
    final longer = aLength > bLength ? a : b;
    final shorter = aLength > bLength ? b : a;
    var i = 0;
    var j = 0;
    var skipped = false;
    while (i < longer.length && j < shorter.length) {
      if (longer.codeUnitAt(i) == shorter.codeUnitAt(j)) {
        i++;
        j++;
        continue;
      }
      if (skipped) return false;
      skipped = true;
      i++;
    }
    return true;
  }

  static bool _sameAfter(String a, String b, int from) {
    for (var i = from; i < a.length; i++) {
      if (a.codeUnitAt(i) != b.codeUnitAt(i)) return false;
    }
    return true;
  }

  static List<String> _tokens(String query) {
    final text = SongSearchRanker.phraseText(query);
    if (text.isEmpty) return const [];
    return text.split(' ').where((token) => token.isNotEmpty).toList();
  }

  static _Candidate? _score(SongSearchMeta song, List<String> tokens) {
    final titleWords = _words(song.title);
    final artistWords = _words(song.artist);
    if (titleWords.isEmpty && artistWords.isEmpty) return null;

    var levelSum = 0;
    var edits = 0;
    var titleHits = 0;
    final corrected = <String>[];

    final allowShortEdit = tokens.length >= 2;
    for (final token in tokens) {
      final match = _bestMatch(
        token,
        titleWords,
        artistWords,
        allowShortEdit: allowShortEdit,
      );
      if (match == null) {
        if (token.length <= 2) {
          // Connective noise ("og" in "king og glory"): keep a close word in
          // the phrase when one exists, but do not reject the song over it.
          final near = _nearestSmallWord(token, titleWords, artistWords);
          if (near != null) corrected.add(near);
          continue;
        }
        return null;
      }
      if (match.inTitle) titleHits++;
      levelSum += match.level;
      edits += match.edits;
      corrected.addAll(match.words);
    }

    if (corrected.isEmpty) return null;
    if (tokens.length == 1) {
      if (edits > 1) return null;
    } else {
      if (edits > 2) return null;
    }

    final phrase = corrected.join(' ');
    final titleQuality = _phraseQuality(titleWords, phrase);
    final artistQuality = _phraseQuality(artistWords, phrase);
    // The corrected words have to form a phrase in the title or artist. A
    // bag of matched words scattered across a title is exactly the false
    // positive this pass must not create ("kign of kings" must not surface
    // "King Of All").
    if (titleQuality < 1 && artistQuality < 1) return null;

    return _Candidate(
      id: song.id,
      title: song.title,
      titleQuality: titleQuality,
      artistQuality: artistQuality,
      titleHits: titleHits,
      levelSum: levelSum,
      edits: edits,
    );
  }

  static List<_Word> _words(String text) {
    final normalized = SongSearchRanker.phraseText(text);
    if (normalized.isEmpty) return const [];
    return [
      for (final word in normalized.split(' '))
        if (word.isNotEmpty) _Word(word, _skeleton(word)),
    ];
  }

  static _TokenMatch? _bestMatch(
    String token,
    List<_Word> titleWords,
    List<_Word> artistWords, {
    required bool allowShortEdit,
  }) {
    _TokenMatch? best;
    void consider(_TokenMatch match) {
      if (best == null || match.level < best!.level) best = match;
    }

    for (final word in titleWords) {
      if (word.text == token) {
        consider(_TokenMatch.exact(word.text, true));
      }
      if (token.length >= 3 && word.text.startsWith(token)) {
        consider(_TokenMatch(1, 0, [word.text], true));
      }
    }
    for (final word in artistWords) {
      if (word.text == token) {
        consider(_TokenMatch.exact(word.text, false));
      }
      if (token.length >= 3 && word.text.startsWith(token)) {
        consider(_TokenMatch(1, 0, [word.text], false));
      }
    }
    if (best != null) return best;

    final titleJoin = _joinedMatch(token, titleWords);
    if (titleJoin != null) return _TokenMatch(2, 0, titleJoin, true);
    final artistJoin = _joinedMatch(token, artistWords);
    if (artistJoin != null) return _TokenMatch(2, 0, artistJoin, false);

    if (token.length < 4 && (!allowShortEdit || token.length < 3)) {
      return null;
    }
    final skeleton = _skeleton(token);
    for (final word in titleWords) {
      if (word.text.length >= 3 &&
          word.text.codeUnitAt(0) == token.codeUnitAt(0) &&
          word.skeleton == skeleton &&
          skeleton.length >= 2) {
        consider(_TokenMatch(3, 1, [word.text], true));
      }
    }
    for (final word in artistWords) {
      if (word.text.length >= 3 &&
          word.text.codeUnitAt(0) == token.codeUnitAt(0) &&
          word.skeleton == skeleton &&
          skeleton.length >= 2) {
        consider(_TokenMatch(3, 1, [word.text], false));
      }
    }
    if (best != null) return best;

    final minEditLength = allowShortEdit ? 3 : 4;
    for (final word in titleWords) {
      if (token.length >= minEditLength &&
          word.text.length >= 3 &&
          word.text.codeUnitAt(0) == token.codeUnitAt(0) &&
          withinOneEdit(token, word.text)) {
        consider(_TokenMatch(4, 1, [word.text], true));
      }
    }
    for (final word in artistWords) {
      if (token.length >= minEditLength &&
          word.text.length >= 3 &&
          word.text.codeUnitAt(0) == token.codeUnitAt(0) &&
          withinOneEdit(token, word.text)) {
        consider(_TokenMatch(4, 1, [word.text], false));
      }
    }
    return best;
  }

  /// Adjacent words joined with no separator, for "waymaker" → Way Maker and
  /// "10000" → 10,000.
  static List<String>? _joinedMatch(String token, List<_Word> words) {
    for (var span = 2; span <= 3; span++) {
      for (var i = 0; i + span <= words.length; i++) {
        final joined = words
            .sublist(i, i + span)
            .map((word) => word.text)
            .join();
        if (joined == token) {
          return [for (final word in words.sublist(i, i + span)) word.text];
        }
      }
    }
    return null;
  }

  static String? _nearestSmallWord(
    String token,
    List<_Word> titleWords,
    List<_Word> artistWords,
  ) {
    for (final word in [...titleWords, ...artistWords]) {
      if (word.text.length <= 3 &&
          word.text.codeUnitAt(0) == token.codeUnitAt(0) &&
          withinOneEdit(token, word.text)) {
        return word.text;
      }
    }
    return null;
  }

  static int _phraseQuality(List<_Word> words, String phrase) {
    if (words.isEmpty || phrase.isEmpty) return 0;
    final text = words.map((word) => word.text).join(' ');
    if (text == phrase) return 3;
    if (text.startsWith('$phrase ')) return 2;
    if (text.length > phrase.length &&
        text.contains(RegExp('(^| )${RegExp.escape(phrase)}( |\$)'))) {
      return 1;
    }
    return 0;
  }

  static String _skeleton(String word) {
    final buffer = StringBuffer();
    for (var i = 0; i < word.length; i++) {
      final code = word.codeUnitAt(i);
      final isVowel =
          code == 0x61 || // a
          code == 0x65 || // e
          code == 0x69 || // i
          code == 0x6F || // o
          code == 0x75; // u
      if (!isVowel) buffer.writeCharCode(code);
    }
    return buffer.toString();
  }

  static int _compare(_Candidate a, _Candidate b) {
    var result = b.titleQuality.compareTo(a.titleQuality);
    if (result != 0) return result;
    result = b.artistQuality.compareTo(a.artistQuality);
    if (result != 0) return result;
    result = b.titleHits.compareTo(a.titleHits);
    if (result != 0) return result;
    result = a.levelSum.compareTo(b.levelSum);
    if (result != 0) return result;
    result = a.edits.compareTo(b.edits);
    if (result != 0) return result;
    result = a.titleLength.compareTo(b.titleLength);
    if (result != 0) return result;
    result = b.usage.compareTo(a.usage);
    if (result != 0) return result;
    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  }
}

class _Word {
  final String text;
  final String skeleton;

  const _Word(this.text, this.skeleton);
}

class _TokenMatch {
  final int level;
  final int edits;
  final List<String> words;
  final bool inTitle;

  const _TokenMatch(this.level, this.edits, this.words, this.inTitle);

  factory _TokenMatch.exact(String word, bool inTitle) =>
      _TokenMatch(0, 0, [word], inTitle);
}

class _Candidate {
  final String id;
  final String title;
  final int titleQuality;
  final int artistQuality;
  final int titleHits;
  final int levelSum;
  final int edits;
  int titleLength = 0;
  int usage = 0;

  _Candidate({
    required this.id,
    required this.title,
    required this.titleQuality,
    required this.artistQuality,
    required this.titleHits,
    required this.levelSum,
    required this.edits,
  });
}
