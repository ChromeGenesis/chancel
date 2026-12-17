import 'package:chancel/services/recent_song_searches.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('recent searches dedupe, keep newest first, and cap', () {
    final recent = RecentSongSearches.instance;
    recent.clear();
    recent.remember('  way   maker ');
    recent.remember('goodness');
    recent.remember('WAY MAKER');
    expect(recent.queries, ['WAY MAKER', 'goodness']);

    for (var i = 0; i < 10; i++) {
      recent.remember('query $i');
    }
    expect(recent.queries.length, RecentSongSearches.maxEntries);
    expect(recent.queries.first, 'query 9');

    recent.remember('a');
    expect(recent.queries.contains('a'), isFalse);
    recent.clear();
    expect(recent.queries, isEmpty);
  });
}
