import 'package:chancel/models/models.dart';
import 'package:chancel/services/song_engine.dart';
import 'package:flutter_test/flutter_test.dart';

SongItem _song(String id, {bool withLyrics = false}) => SongItem(
  id: id,
  title: 'Song $id',
  artist: 'Artist',
  sections: withLyrics
      ? const [
          SongSection(name: 'Verse 1', lines: ['Line one', 'Line two']),
        ]
      : const [],
);

void main() {
  group('SongEngine.shouldAdoptSelection', () {
    test('adopts the first selection', () {
      expect(
        SongEngine.shouldAdoptSelection(null, _song('a', withLyrics: true)),
        isTrue,
      );
    });

    test('adopts a different song even without lyrics', () {
      expect(
        SongEngine.shouldAdoptSelection(
          _song('a', withLyrics: true),
          _song('b'),
        ),
        isTrue,
      );
    });

    test('ignores the same instance', () {
      final song = _song('a', withLyrics: true);
      expect(SongEngine.shouldAdoptSelection(song, song), isFalse);
    });

    test('adopts resolved lyrics for the same song', () {
      expect(
        SongEngine.shouldAdoptSelection(
          _song('a'),
          _song('a', withLyrics: true),
        ),
        isTrue,
      );
    });

    test('never replaces loaded lyrics with a metadata-only row', () {
      expect(
        SongEngine.shouldAdoptSelection(
          _song('a', withLyrics: true),
          _song('a'),
        ),
        isFalse,
      );
    });

    test('adopts refreshed lyrics for the same song', () {
      expect(
        SongEngine.shouldAdoptSelection(
          _song('a', withLyrics: true),
          _song('a', withLyrics: true),
        ),
        isTrue,
      );
    });
  });
}
