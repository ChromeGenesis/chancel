import 'package:chancel/models/models.dart';
import 'package:chancel/services/extension_cache.dart';
import 'package:chancel/services/song_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const bundled = SongItem(
    id: 'it-is-well-with-my-soul-hillsong',
    title: 'It Is Well With My Soul',
    artist: 'Hillsong Worship',
    sections: [],
  );

  Map<String, SongItem> library() => {
    ExtensionCache.lyricKey(bundled.title, bundled.artist): bundled,
  };

  test('a lyric hit hydrates the bundled metadata row', () {
    final merged = SongEngine.mergeLyricTextHits(
      base: const [],
      hits: const [
        (
          title: 'It Is Well With My Soul',
          artist: 'Hillsong Worship',
          text: '[Verse 1]\nWhen peace like a river attendeth my way',
        ),
      ],
      libraryByKey: library(),
    );

    expect(merged, hasLength(1));
    expect(merged.single.id, bundled.id);
    expect(merged.single.sections.single.name, 'Verse 1');
    expect(
      merged.single.sections.single.lines.single,
      'When peace like a river attendeth my way',
    );
  });

  test('title/artist matching ignores case and punctuation', () {
    final merged = SongEngine.mergeLyricTextHits(
      base: const [],
      hits: const [
        (
          title: 'IT IS WELL WITH MY SOUL!',
          artist: 'hillsong worship',
          text: 'When peace like a river',
        ),
      ],
      libraryByKey: library(),
    );

    expect(merged.single.id, bundled.id);
  });

  test(
    'duplicate hits and songs already in the results are not duplicated',
    () {
      const hit = (
        title: 'It Is Well With My Soul',
        artist: 'Hillsong Worship',
        text: 'When peace like a river',
      );

      expect(
        SongEngine.mergeLyricTextHits(
          base: const [],
          hits: const [hit, hit],
          libraryByKey: library(),
        ),
        hasLength(1),
      );
      expect(
        SongEngine.mergeLyricTextHits(
          base: const [bundled],
          hits: const [hit],
          libraryByKey: library(),
        ),
        isEmpty,
      );
    },
  );

  test('a hit that matches no library song is ignored', () {
    final merged = SongEngine.mergeLyricTextHits(
      base: const [],
      hits: const [
        (
          title: 'Unknown Song',
          artist: 'Unknown Artist',
          text: 'When peace like a river',
        ),
      ],
      libraryByKey: library(),
    );

    expect(merged, isEmpty);
  });

  test('a song that already has lyrics keeps them', () {
    const custom = SongItem(
      id: 'song-custom-1',
      title: 'It Is Well With My Soul',
      artist: 'Hillsong Worship',
      sections: [
        SongSection(name: 'Verse 1', lines: ['Custom lyric']),
      ],
    );
    final merged = SongEngine.mergeLyricTextHits(
      base: const [],
      hits: const [
        (
          title: 'It Is Well With My Soul',
          artist: 'Hillsong Worship',
          text: 'Extension lyric',
        ),
      ],
      libraryByKey: {
        ExtensionCache.lyricKey(custom.title, custom.artist): custom,
      },
    );

    expect(merged.single.sections.single.lines.single, 'Custom lyric');
  });
}
