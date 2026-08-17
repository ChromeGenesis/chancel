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
      _topicIndex = raw.map((k, v) => MapEntry(k.toLowerCase(), List<String>.from(v as List)));
    } catch (e) {
      _topicIndex = {};
    }
  }

  static List<String> _findTopicVerses(String query) {
    if (_topicIndex == null || _topicIndex!.isEmpty) return [];
    final clean = query.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    final List<String> results = [];

    // Exact topic match
    if (_topicIndex!.containsKey(clean)) {
      results.addAll(_topicIndex![clean]!);
    } else {
      // Partial topic match (e.g. "walked on water" matches "walk on water")
      final queryWords = clean.split(' ').where((w) => !_kStopWords.contains(w) && w.length > 2).toList();
      for (final entry in _topicIndex!.entries) {
        final topicWords = entry.key.split(' ');
        if (queryWords.isNotEmpty && queryWords.every((qw) => topicWords.any((tw) => tw.startsWith(qw) || qw.startsWith(tw)))) {
          results.addAll(entry.value);
        }
      }
    }
    return results;
  }
}
