import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';
import 'package:rhema/services/song_duplicate_finder.dart';

SongItem song(
  String id,
  String title,
  String artist, {
  List<String> lines = const ['line one', 'line two', 'line three'],
}) => SongItem(
  id: id,
  title: title,
  artist: artist,
  sections: [
    SongSection(name: 'Verse 1', lines: lines),
  ],
);

void main() {
  group('title folding', () {
    test('decorations, articles, punctuation and spacing all fold away', () {
      expect(
        SongDuplicateFinder.normalizeTitle('The Way Maker (Live)'),
        SongDuplicateFinder.normalizeTitle('Waymaker'),
      );
      expect(
        SongDuplicateFinder.normalizeTitle('How Great Is Our God!'),
        SongDuplicateFinder.normalizeTitle('HowGreatIsOurGod'),
      );
    });

    test('feature credits are not part of the artist identity', () {
      expect(
        SongDuplicateFinder.normalizeArtist('Joe Mettle ft. Sandra'),
        SongDuplicateFinder.normalizeArtist('Joe Mettle'),
      );
      expect(
        SongDuplicateFinder.normalizeArtist('Sinach & Friends'),
        'sinach and friends',
      );
    });
  });

  group('grouping', () {
    test('an exact copy is reported as identical', () {
      final groups = SongDuplicateFinder.find([
        song('a', 'Give Me Oil', 'Joe Mettle'),
        song('b', 'Give Me Oil', 'Joe Mettle'),
      ]);
      expect(groups.length, 1);
      expect(groups.first.strength, DuplicateStrength.identicalCopy);
      expect(groups.first.songs.length, 2);
    });

    test('same title and artist with different lyrics is a softer match', () {
      final groups = SongDuplicateFinder.find([
        song('a', 'Onise Iyanu', 'Frank Edwards', lines: ['verse one only']),
        song('b', 'Onise Iyanu', 'Frank Edwards', lines: ['different words']),
      ]);
      expect(groups.length, 1);
      expect(groups.first.strength, DuplicateStrength.sameTitleArtist);
    });

    test('the same lyrics under two titles are caught', () {
      // Long enough to clear the finder's short-lyric guard.
      final lyrics = [
        'i wanna burn for you jesus',
        'lord let me burn for you alone',
        'anoint my head with oil',
      ];
      final groups = SongDuplicateFinder.find([
        song('a', 'Give Me Oil', 'Joe Mettle', lines: lyrics),
        song('b', 'Oil In My Lamp', 'Joe Mettle', lines: lyrics),
      ]);
      expect(groups.length, 1);
      expect(groups.first.strength, DuplicateStrength.sameLyrics);
    });

    test('title-only groups need the operator\'s own rows to be reported', () {
      final rows = [
        song('a', 'Glory', 'Dunsin Oyekan', lines: ['aaaa bbbb cccc dddd']),
        song('b', 'Glory', 'Frank Edwards', lines: ['xxxx yyyy zzzz wwww']),
      ];
      // Two shipped rows sharing a common title are not a duplicate; the
      // library has hundreds of those and reporting them buries real finds.
      expect(SongDuplicateFinder.find(rows), isEmpty);

      final withCustomRows = SongDuplicateFinder.find(
        rows,
        customIds: {'a', 'b'},
      );
      expect(withCustomRows.length, 1);
      expect(withCustomRows.first.strength, DuplicateStrength.sameTitle);
    });

    test('one row reachable twice is not a duplicate of itself', () {
      // The library can surface the same id from two tables; that is one song.
      final groups = SongDuplicateFinder.find([
        song('same-id', 'Amanam', 'Progress'),
        song('same-id', 'Amanam', 'Progress'),
      ]);
      expect(groups, isEmpty);
    });

    test('distinct songs produce no groups', () {
      final groups = SongDuplicateFinder.find([
        song('a', 'Amanam', 'Progress Effiong', lines: ['one two three four']),
        song('b', 'Onye', 'Frank Edwards', lines: ['five six seven eight']),
      ]);
      expect(groups, isEmpty);
    });

    test('the suggested keeper is the row with the most lyrics', () {
      final groups = SongDuplicateFinder.find([
        song('b', 'Amanam', 'Progress', lines: ['short']),
        song('a', 'Amanam', 'Progress', lines: ['one', 'two', 'three', 'four']),
      ]);
      expect(groups.first.suggestedKeeper.id, 'a');
    });

    test('a one-song library is never a duplicate group', () {
      expect(SongDuplicateFinder.find([song('a', 'Alone', 'X')]), isEmpty);
      expect(SongDuplicateFinder.find(const []), isEmpty);
    });

    test('multiplier notation does not defeat the lyric comparison', () {
      final expanded = song('a', 'Fire', 'Y', lines: [
        'i wanna be on fire for you god',
        'burn',
        'burn',
        'burn',
        'burn',
        'burn',
        'burn',
      ]);
      final compressed = song('b', 'Fire', 'Y', lines: [
        'i wanna be on fire for you god',
        'burn x3',
        'burn x3',
      ]);
      expect(
        SongDuplicateFinder.lyricFingerprint(expanded),
        SongDuplicateFinder.lyricFingerprint(compressed),
      );
      final groups = SongDuplicateFinder.find([expanded, compressed]);
      expect(groups.length, 1);
      expect(groups.first.strength, DuplicateStrength.identicalCopy);
    });
  });
}
