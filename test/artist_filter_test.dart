// Protects the artist-filter logic, not the filter's chrome:
//   - ArtistDirectory.splitArtists collaborator splitting (feeds the counts)
//   - foldArtist diacritic-insensitive matching keys
//   - buildDirectory distinct-artist index with per-artist song counts and
//     real-names-before-generic-labels ordering
//   - songMatchesArtists filter predicate (a non-credited artist must not match)
//   - SongEngine.searchSongs artistKeys post-filtering (main-isolate path)
// Dropped deliberately: the dominantArtist suggestion-chip heuristic and the
// trivial split/fold edge cases (empty input, plain names, casing), which restate
// behaviour with no defect behind them.
import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/models/models.dart';
import 'package:chancel/services/artist_directory.dart';
import 'package:chancel/services/song_engine.dart';

SongItem _song(String id, String title, String artist) => SongItem(
      id: id,
      title: title,
      artist: artist,
      sections: const [],
    );

void main() {
  group('ArtistDirectory.splitArtists', () {
    test('splits on common collaborator separators', () {
      expect(
        ArtistDirectory.splitArtists('Kirk Franklin & Maverick City Music'),
        ['Kirk Franklin', 'Maverick City Music'],
      );
      expect(
        ArtistDirectory.splitArtists('Bobby Friga ft. Peterson Okopi'),
        ['Bobby Friga', 'Peterson Okopi'],
      );
      expect(
        ArtistDirectory.splitArtists('Sis. Mercy Idara Abasi / Traditional'),
        ['Sis. Mercy Idara Abasi', 'Traditional'],
      );
      expect(
        ArtistDirectory.splitArtists('Nathaniel Bassey, Joe Mettle'),
        ['Nathaniel Bassey', 'Joe Mettle'],
      );
      expect(
        ArtistDirectory.splitArtists('Dunsin Oyekan x Theophilus Sunday'),
        ['Dunsin Oyekan', 'Theophilus Sunday'],
      );
    });
  });

  group('ArtistDirectory.foldArtist', () {
    test('is diacritic-insensitive and case-insensitive', () {
      // Differently-accented/cased spellings fold to the same key.
      expect(ArtistDirectory.foldArtist('Sînäch'), 'sinach');
      expect(ArtistDirectory.foldArtist('SINACH'), 'sinach');
      expect(ArtistDirectory.foldArtist('Sinach'), 'sinach');
      // African diacritics fold too (ọ → o).
      expect(
        ArtistDirectory.foldArtist('Jowa Chinẹkemmadụ'),
        ArtistDirectory.foldArtist('jowa chinekemmadu'),
      );
    });
  });

  group('ArtistDirectory.buildDirectory', () {
    test('dedupes case variants and counts songs per artist', () {
      final directory = ArtistDirectory.buildDirectory([
        _song('1', 'A', 'Frank Edwards'),
        _song('2', 'B', 'frank edwards'),
        _song('3', 'C', 'Sinach'),
        _song('4', 'D', 'Kirk Franklin & Maverick City Music'),
      ]);

      final frank = directory.firstWhere((e) => e.matchKey == 'frank edwards');
      expect(frank.songCount, 2);
      // Display name comes from the first raw form seen.
      expect(frank.name, 'Frank Edwards');

      final maverick =
          directory.firstWhere((e) => e.matchKey == 'maverick city music');
      expect(maverick.songCount, 1);
    });

    test('sorts real names before generic labels', () {
      final directory = ArtistDirectory.buildDirectory([
        _song('1', 'A', 'Traditional'),
        _song('2', 'B', 'Sinach'),
      ]);
      expect(directory.first.matchKey, 'sinach');
      expect(
        directory.any((e) => e.matchKey == 'traditional'),
        isTrue,
        reason: 'generic labels stay matchable for filtering',
      );
    });
  });

  group('ArtistDirectory.songMatchesArtists', () {
    final song = _song('1', 'Good God', 'Minister GUC ft. Summisola Agbebi');

    test('matches any credited collaborator', () {
      expect(
        ArtistDirectory.songMatchesArtists(song, {'minister guc'}),
        isTrue,
      );
      expect(
        ArtistDirectory.songMatchesArtists(song, {'summisola agbebi'}),
        isTrue,
      );
    });

    test('rejects non-credited artists', () {
      expect(
        ArtistDirectory.songMatchesArtists(song, {'frank edwards'}),
        isFalse,
      );
    });
  });

  group('SongEngine.searchSongs artistKeys post-filter', () {
    test('intersects text query results with the artist filter', () {
      final engine = SongEngine.instance;
      engine.debugSetSongs([
        _song('1', 'Fire', 'Frank Edwards'),
        _song('2', 'Fire on My Altar', 'Lawrence Oyor'),
        _song('3', 'Spirit of Fire', 'Lawrence Oyor'),
      ]);

      final results = engine.searchSongs(
        'fire',
        artistKeys: {'lawrence oyor'},
      );
      expect(results.map((s) => s.id), unorderedEquals(['2', '3']));
    });
  });
}
