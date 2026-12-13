import 'package:chancel/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

SongWishlistEntry _entry(String query, {int id = 1, String context = ''}) {
  return SongWishlistEntry(
    id: id,
    query: query,
    normalized: SongWishlistEntry.normalizeQuery(query),
    context: context,
  );
}

void main() {
  group('wishlist dedupe key', () {
    test('folds case, trims, and collapses whitespace', () {
      expect(SongWishlistEntry.normalizeQuery('  Way   Maker \n'), 'way maker');
      expect(
        SongWishlistEntry.normalizeQuery('WAY MAKER'),
        SongWishlistEntry.normalizeQuery('way maker'),
      );
    });

    test('leaves punctuation alone', () {
      expect(
        SongWishlistEntry.normalizeQuery("What A Beautiful Name"),
        'what a beautiful name',
      );
    });
  });

  group('wishlist copy', () {
    test('a bare query copies as itself', () {
      expect(_entry('Way Maker').copyLine, 'Way Maker');
    });

    test('an artist context rides along after a dash', () {
      expect(
        _entry('You Are Good', context: 'Frank Edwards').copyLine,
        'You Are Good — Frank Edwards',
      );
    });

    test('copy all numbers every line without a trailing newline', () {
      final text = SongWishlistEntry.copyAllText([
        _entry('Way Maker', id: 1),
        _entry('You Are Good', id: 2, context: 'Frank Edwards'),
      ]);

      expect(text, '1. Way Maker\n2. You Are Good — Frank Edwards');
    });

    test('an empty list copies as an empty string', () {
      expect(SongWishlistEntry.copyAllText(const []), '');
    });
  });

  group('wishlist web search', () {
    test('a bare query asks for lyrics', () {
      final uri = _entry('Way Maker').searchUri;

      expect(uri.host, 'www.google.com');
      expect(uri.queryParameters['q'], 'Way Maker lyrics');
    });

    test('the artist context stays in the search', () {
      final uri = _entry('You Are Good', context: 'Frank Edwards').searchUri;

      expect(uri.queryParameters['q'], 'You Are Good Frank Edwards lyrics');
    });
  });
}
