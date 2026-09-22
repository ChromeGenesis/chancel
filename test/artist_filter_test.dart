// Tests for the artist filter feature:
//   - ArtistDirectory.splitArtists collaborator splitting
//   - foldArtist diacritic-insensitive matching keys
//   - buildDirectory distinct-artist index with song counts
//   - songMatchesArtists filter predicate (empty set = no filter)
//   - dominantArtist suggestion-chip heuristic
//   - SongEngine.searchSongs artistKeys post-filtering (main-isolate path)
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';
import 'package:rhema/services/artist_directory.dart';
import 'package:rhema/services/song_engine.dart';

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

    test('keeps plain single-artist names intact', () {
      expect(ArtistDirectory.splitArtists('Sinach'), ['Sinach']);
      expect(
        ArtistDirectory.splitArtists('Frank Edwards'),
        ['Frank Edwards'],
      );
    });

    test('handles empty and whitespace-only input', () {
      expect(ArtistDirectory.splitArtists(''), isEmpty);
      expect(ArtistDirectory.splitArtists('   '), isEmpty);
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

    test('same fold for differently-cased collaborators', () {
      expect(
        ArtistDirectory.foldArtist('Frank Edwards'),
        ArtistDirectory.foldArtist('frank edwards'),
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

    test('counts a song once per credited collaborator', () {
      final directory = ArtistDirectory.buildDirectory([
        _song('1', 'A', 'Kirk Franklin & Maverick City Music'),
      ]);
      expect(
        directory.where((e) => e.matchKey == 'kirk franklin').single.songCount,
        1,
      );
      expect(
        directory
            .where((e) => e.matchKey == 'maverick city music')
            .single
            .songCount,
        1,
      );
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

    test('empty key set means no filter (matches everything)', () {
      expect(ArtistDirectory.songMatchesArtists(song, const {}), isTrue);
    });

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

  group('ArtistDirectory.dominantArtist', () {
    test('returns null below the minimum count', () {
      final head = [
        _song('1', 'A', 'Frank Edwards'),
        _song('2', 'B', 'Sinach'),
      ];
      expect(ArtistDirectory.dominantArtist(head), isNull);
    });

    test('returns the top song artist when dominant', () {
      final head = [
        _song('1', 'A', 'Frank Edwards'),
        _song('2', 'B', 'Frank Edwards'),
        _song('3', 'C', 'Frank Edwards'),
        _song('4', 'D', 'Sinach'),
      ];
      final suggestion = ArtistDirectory.dominantArtist(head);
      expect(suggestion, isNotNull);
      expect(suggestion!.matchKey, 'frank edwards');
      expect(suggestion.count, 3);
    });

    test('never suggests generic labels', () {
      final head = [
        _song('1', 'A', 'Traditional'),
        _song('2', 'B', 'Traditional'),
        _song('3', 'C', 'Traditional'),
      ];
      expect(ArtistDirectory.dominantArtist(head), isNull);
    });
  });

  group('SongEngine.searchSongs artistKeys post-filter', () {
    test('filters the empty-query library view by artist', () {
      final engine = SongEngine.instance;
      // Inject the test library directly (loadSongsAsync would hit SQLite).
      engine.debugSetSongs([
        _song('1', 'Only Yesu', 'Frank Edwards'),
        _song('2', 'Good God', 'Minister GUC'),
        _song('3', 'Bigger Everyday', 'Moeses Bliss'),
        _song('4', 'I See You', 'frank edwards'),
      ]);

      final all = engine.searchSongs('', artistKeys: const {});
      expect(all.length, 4);

      final frankOnly =
          engine.searchSongs('', artistKeys: {'frank edwards'});
      expect(frankOnly.map((s) => s.id), unorderedEquals(['1', '4']));
    });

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
