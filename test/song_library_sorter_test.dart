// Ordering contract for the song library browse shelves:
//   - title order is case-insensitive and title wins over artist
//   - artist order groups by artist and parks blank artists at the tail
//   - usage orders keep the used head, then the never-used tail alphabetically
//   - zeros never outrank a real count/timestamp, and ties fall back to title
//   - the input list is never mutated

import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/models/models.dart';
import 'package:chancel/services/song_library_sorter.dart';

SongItem _song(String id, String title, {String artist = 'Artist'}) =>
    SongItem(id: id, title: title, artist: artist, sections: const []);

List<String> _ids(List<SongItem> songs) => [for (final s in songs) s.id];

List<SongItem> _sort(
  List<SongItem> songs,
  SongSortOrder order, {
  Map<String, int> counts = const {},
  Map<String, int> stamps = const {},
}) {
  return SongLibrarySorter.sort(
    songs: songs,
    order: order,
    usageCount: (id) => counts[id] ?? 0,
    lastUsedAt: (id) => stamps[id] ?? 0,
  );
}

void main() {
  // Deliberately shuffled; the sorter must never rely on input order except
  // for the never-used tail, which it re-sorts by title.
  final library = [
    _song('c', 'banana', artist: 'Zed'),
    _song('a', 'Apple', artist: 'zed'),
    _song('d', 'Cherry', artist: ''),
    _song('b', 'apple', artist: 'Amy'),
  ];

  group('title', () {
    test('case-insensitive A-Z, ties broken by artist', () {
      expect(_ids(_sort(library, SongSortOrder.title)), ['b', 'a', 'c', 'd']);
    });

    test('does not mutate the caller list', () {
      final before = _ids(library);
      _sort(library, SongSortOrder.title);
      expect(_ids(library), before);
    });
  });

  group('artist', () {
    test('groups by artist and puts blanks last', () {
      expect(_ids(_sort(library, SongSortOrder.artist)), ['b', 'a', 'c', 'd']);
    });
  });

  group('most used', () {
    test('used songs lead by count, unused tail stays alphabetical', () {
      final sorted = _sort(
        library,
        SongSortOrder.mostUsed,
        counts: {'a': 2, 'b': 9, 'd': 1},
      );
      expect(_ids(sorted), ['b', 'a', 'd', 'c']);
    });

    test('equal counts fall back to title order', () {
      final sorted = _sort(
        library,
        SongSortOrder.mostUsed,
        counts: {'c': 3, 'd': 3},
      );
      expect(_ids(sorted).take(2), ['c', 'd']);
    });
  });

  group('last sung', () {
    test('recent songs lead by stamp, unused tail stays alphabetical', () {
      final sorted = _sort(
        library,
        SongSortOrder.lastSung,
        stamps: {'a': 100, 'b': 300, 'd': 200},
      );
      expect(_ids(sorted), ['b', 'd', 'a', 'c']);
    });

    test('equal stamps fall back to title order', () {
      final sorted = _sort(
        library,
        SongSortOrder.lastSung,
        stamps: {'a': 5, 'd': 5},
      );
      expect(_ids(sorted).take(2), ['a', 'd']);
    });
  });

  group('shared title ids', () {
    test('flags every song whose title another song also uses', () {
      final songs = [
        _song('p1', 'Praise', artist: 'Elevation Worship'),
        _song('p2', '  praise ', artist: 'Maverick City Music'),
        _song('w', 'Way Maker', artist: 'Sinach'),
      ];
      expect(SongLibrarySorter.sharedTitleSongIds(songs), {'p1', 'p2'});
    });

    test('returns an empty set when every title is unique', () {
      final songs = [_song('a', 'Alive'), _song('b', 'Abide')];
      expect(SongLibrarySorter.sharedTitleSongIds(songs), isEmpty);
    });
  });

  group('storage', () {
    test('unknown and null values fall back to title', () {
      expect(SongSortOrder.fromString(null), SongSortOrder.title);
      expect(SongSortOrder.fromString('nonsense'), SongSortOrder.title);
    });

    test('every order round-trips through its id', () {
      for (final order in SongSortOrder.values) {
        expect(SongSortOrder.fromString(order.id), order);
      }
    });
  });
}
