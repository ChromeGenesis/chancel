part of 'bible_engine.dart';

/// Owns the curated topic/concept → verses index used by search and by the
/// spoken-content citation pipeline.
class _BibleTopics {
  static Map<String, List<String>>? _topicIndex;

  static Future<void> _ensureTopicsLoaded() async {
    if (_topicIndex != null) return;
    try {
      final jsonStr = await rootBundle.loadString(AppAssets.bibleTopicsJson);
      final Map<String, dynamic> raw = json.decode(jsonStr);
      _topicIndex = raw.map(
        (k, v) => MapEntry(k.toLowerCase(), List<String>.from(v as List)),
      );
    } catch (e) {
      _topicIndex = {};
    }
  }

  static List<String> _findTopicVerses(String query) {
    return _findTopicVersesWithScore(query).$1;
  }

  /// Like [_findTopicVerses] but also returns the best match fraction
  /// (matched significant query words / total significant query words), used
  /// by the speech tier to rank strong curated-concept hits above the
  /// embedding model's guesses.
  static (List<String>, double) _findTopicVersesWithScore(String query) {
    if (_topicIndex == null || _topicIndex!.isEmpty) return (const [], 0.0);
    final clean = query.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    final List<String> results = [];
    var bestFraction = 0.0;

    // Exact topic match
    if (_topicIndex!.containsKey(clean)) {
      results.addAll(_topicIndex![clean]!);
      bestFraction = 1.0;
      return (results, bestFraction);
    }

    // Concept match: score how many significant query words strongly align
    // with a topic's words (shared root ≥ 4 chars — "persecuting" ~
    // "persecuted", "walking" ~ "walk"). Multi-word paraphrase queries
    // match when at least ceil(60%) of their words align (so "paul
    // persecuting christians" hits the curated "persecuting christians"
    // topic even though "paul" appears in none of its words).
    final queryWords = clean
        .split(' ')
        .where((w) => !_kStopWords.contains(w) && w.length > 2)
        .toList();
    if (queryWords.isEmpty) return (results, bestFraction);
    final minRequired = math.max(1, (queryWords.length * 0.6).ceil());

    for (final entry in _topicIndex!.entries) {
      final topicWords = entry.key.split(' ');
      var matched = 0;
      for (final qw in queryWords) {
        if (topicWords.any((tw) => _strongMatch(qw, tw))) matched++;
      }
      if (matched < minRequired) continue;
      final fraction = matched / queryWords.length;
      if (fraction > bestFraction) bestFraction = fraction;
      results.addAll(entry.value);
    }
    return (results, bestFraction);
  }

  /// True when [a] and [b] share a strong root (identical, or a shared
  /// prefix of at least 4 characters). "persecuting"/"persecuted" → true;
  /// "paul"/"persecuting" → false.
  static bool _strongMatch(String a, String b) {
    if (a == b) return true;
    var i = 0;
    while (i < a.length && i < b.length && a.codeUnitAt(i) == b.codeUnitAt(i)) {
      i++;
    }
    return i >= 4;
  }
}
