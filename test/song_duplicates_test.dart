// Protects the duplicate-finder's folding rules and grouping tiers — the parts
// that decide whether two songs are the same song:
//   - title folding: decorations, articles, punctuation and spacing collapse
//   - artist folding: "ft." feature credits are not part of the identity
//   - the same lyrics under two titles are still caught (sameLyrics tier)
//   - a title-only match is reported ONLY for the operator's own custom rows,
//     never for the hundreds of shipped songs that share a common title
//   - "x2"/"x3" multiplier notation is expanded before the lyric fingerprint,
//     so a repeated chorus does not hide a duplicate
// Dropped deliberately: the obvious identical-copy case (its strength tier is
// still asserted by the multiplier test), the sameTitleArtist tier, the
// empty-result cases, and the "suggested keeper" ranking.

import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/models/models.dart';
import 'package:chancel/services/song_duplicate_finder.dart';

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
