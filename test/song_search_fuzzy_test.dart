import 'package:chancel/services/song_search_fuzzy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const library = <SongSearchMeta>[
    (
      id: 'great',
      title: 'Great Is Thy Faithfulness',
      artist: 'Thomas Chisholm',
    ),
    (id: 'grace', title: 'Amazing Grace', artist: 'John Newton'),
    (id: 'worship-medley', title: 'Worship Medley', artist: 'Gateway Worship'),
    (id: 'worship-moment', title: 'A Worship Moment', artist: 'Planetshakers'),
    (id: 'way-maker', title: 'Way Maker', artist: 'Sinach'),
    (id: 'way-cross', title: 'Way Of The Cross', artist: 'Hillsong'),
    (id: 'kings', title: 'King Of Kings', artist: 'Hillsong Worship'),
    (id: 'glory', title: 'King Of Glory', artist: 'Passion'),
    (id: 'king-all', title: 'King Of All', artist: 'Planetshakers'),
    (id: 'god-is-good', title: 'God Is Good', artist: 'Don Moen'),
    (
      id: 'hallelujah',
      title: 'Hallelujah To The King Of Kings',
      artist: 'Ron Kenoly',
    ),
    (
      id: 'ten-thousand',
      title: '10,000 Reasons (Bless The Lord)',
      artist: 'Matt Redman',
    ),
    (
      id: 'beautiful',
      title: 'What A Beautiful Name',
      artist: 'Hillsong Worship',
    ),
    (id: 'hosanna', title: 'Hosanna', artist: 'Hillsong UNITED'),
    (id: 'love-lord', title: 'I Love You Lord', artist: 'Laurie Klein'),
    (id: 'goodness', title: 'Goodness Of God', artist: 'Bethel Music'),
    (id: 'blessed', title: 'Blessed Be Your Name', artist: 'Matt Redman'),
    (id: 'jingle', title: 'Jingle Bells', artist: 'Traditional'),
    (id: 'quantum', title: 'Quantum Physics', artist: 'Nobody'),
  ];

  List<String> rank(String query, {int limit = 12}) =>
      SongSearchFuzzy.rankIds(library, query, limit: limit);

  test('a transposed character still finds the song', () {
    final ids = rank('wroship');
    expect(ids, isNotEmpty);
    expect(ids.take(2), contains(anyOf('worship-medley', 'worship-moment')));
    expect(ids, isNot(contains('jingle')));
  });

  test('a vowel swap is corrected without dragging Grace in', () {
    expect(rank('grate is thy faithfulness'), ['great']);
    expect(rank('grate is thy faithfulness'), isNot(contains('grace')));
  });

  test('joined words match a spaced title', () {
    expect(rank('waymaker').first, 'way-maker');
  });

  test('number punctuation is ignored', () {
    expect(rank('10000 reasons').first, 'ten-thousand');
  });

  test('a tiny mistyped connective does not block the title', () {
    expect(rank('king og glory').first, 'glory');
    expect(rank('kign of kings').first, 'kings');
    expect(rank('kign of kings'), isNot(contains('king-all')));
  });

  test('a single typo token prefers the consonant spelling', () {
    final ids = rank('grate');
    expect(ids.indexOf('great'), lessThan(ids.indexOf('grace')));
  });

  test('missing and extra letters are tolerated', () {
    expect(rank('hosana').first, 'hosanna');
    expect(rank('beutiful name').first, 'beautiful');
  });

  test('short words tolerate a transposition in a phrase', () {
    expect(rank('gdo is good').first, 'god-is-good');
    // A lone three-letter token is too ambiguous to guess.
    expect(rank('gdo'), isEmpty);
  });

  test('every significant token must match', () {
    expect(rank('lord of the rings'), isEmpty);
    expect(rank('quantum worship'), isEmpty);
    expect(rank('zzzz'), isEmpty);
  });

  test('single short tokens do not guess', () {
    expect(rank('zz'), isEmpty);
  });

  test('older spelling typo still finds the exact title', () {
    expect(rank('blessd be your name').first, 'blessed');
  });

  test('limit is respected', () {
    final ids = rank('wroship', limit: 1);
    expect(ids, hasLength(1));
  });

  test('one-edit helper is precise about swaps', () {
    expect(SongSearchFuzzy.withinOneEdit('wroship', 'worship'), isTrue);
    expect(SongSearchFuzzy.withinOneEdit('hosana', 'hosanna'), isTrue);
    expect(SongSearchFuzzy.withinOneEdit('grate', 'great'), isFalse);
    expect(SongSearchFuzzy.withinOneEdit('grace', 'great'), isFalse);
  });
}
