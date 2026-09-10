import 'package:flutter/foundation.dart';

import '../../models/models.dart';
import '../../services/bible_engine_interlinear.dart';

/// Owns the operator's KJV S interlinear cache: "book|chapter|verse" →
/// interlinear word list. Capped (every visited chapter used to accumulate
/// word lists forever); refreshes recency on re-read and evicts
/// oldest-inserted entries over the cap.
class InterlinearController extends ChangeNotifier {
  static const int _cacheCap = 2000;
  final Map<String, List<InterlinearWord>> _cache = {};

  /// Loads interlinear data for the given verses, batching ~16 queries in
  /// parallel — sequential awaits made long chapters (Psalm 119 = 176
  /// verses) render ~16× slower than necessary.
  Future<void> loadForVerses(List<VerseItem> verses) async {
    const batchSize = 16;
    for (var i = 0; i < verses.length; i += batchSize) {
      final batch = verses.skip(i).take(batchSize);
      await Future.wait(
        batch.map((v) async {
          final key = '${v.book}|${v.chapter}|${v.verse}';
          final cached = _cache.remove(key);
          if (cached != null) {
            _cache[key] = cached; // refresh recency
            return;
          }
          final words = await BibleInterlinear.getVerseInterlinear(
            v.book,
            v.chapter,
            v.verse,
          );
          _cacheInterlinear(key, words);
        }),
      );
    }
    notifyListeners();
  }

  /// Hydrates interlinear data for search results so the result tiles
  /// render Strong's numbers immediately — previously only the tapped
  /// verse got fetched, leaving every other result plain until tapped.
  Future<void> hydrateResults(List<VerseItem> verses) async {
    if (verses.isEmpty) return;
    final missing = verses
        .where((v) => !_cache.containsKey('${v.book}|${v.chapter}|${v.verse}'))
        .toList();
    if (missing.isEmpty) return;
    await loadForVerses(missing);
  }

  void cache(String key, List<InterlinearWord> words) =>
      _cacheInterlinear(key, words);

  void _cacheInterlinear(String key, List<InterlinearWord> words) {
    // Refresh recency, then evict oldest-inserted entries over the cap.
    _cache.remove(key);
    _cache[key] = words;
    while (_cache.length > _cacheCap) {
      _cache.remove(_cache.keys.first);
    }
  }

  List<InterlinearWord>? operator [](String key) => _cache[key];

  /// The raw cache map, handed to the scriptures view for tile rendering.
  Map<String, List<InterlinearWord>> get asMap => _cache;

  bool get isNotEmpty => _cache.isNotEmpty;
}
