import 'dart:convert';

import 'package:chancel/models/models.dart';
import 'package:chancel/services/song_arrangement_service.dart';
import 'package:flutter_test/flutter_test.dart';

SongItem _song() => SongItem(
  id: 'song-1',
  title: 'Test Song',
  artist: 'Tester',
  sections: const [
    SongSection(name: 'Verse 1', lines: ['one']),
    SongSection(name: 'Chorus', lines: ['two']),
    SongSection(name: 'Verse 2', lines: ['three']),
  ],
);

void main() {
  test('default arrangement follows canonical section order', () {
    final arrangement = SongArrangement.defaultFor(_song());
    expect(arrangement.entries.map((e) => e.sectionIndex).toList(), [0, 1, 2]);
  });

  test('arrangement reorders, repeats and skips hidden sections', () {
    final song = _song();
    final arrangement = SongArrangement(
      songId: song.id,
      entries: const [
        SongArrangementEntry(sectionIndex: 1, repeats: 2),
        SongArrangementEntry(sectionIndex: 0, hidden: true),
        SongArrangementEntry(sectionIndex: 2),
      ],
    );

    final slides = LiveSongSlidePayload.slidesForSong(
      song,
      maxLinesPerSlide: 5,
      arrangement: arrangement,
    );

    expect(slides.map((s) => s.sectionName).toList(), [
      'Chorus',
      'Chorus',
      'Verse 2',
    ]);
    expect(slides.first.partCount, 2);
  });

  test('paginated slides are reused until the song or line count changes', () {
    final service = SongArrangementService.instance;
    final song = _song();

    final first = service.slides(song, maxLinesPerSlide: 5);
    final again = service.slides(song, maxLinesPerSlide: 5);
    expect(identical(first, again), isTrue);

    final denser = service.slides(song, maxLinesPerSlide: 2);
    expect(identical(first, denser), isFalse);

    // A new song instance (an edit) is a cache miss, not a stale result.
    final edited = SongItem(
      id: song.id,
      title: song.title,
      artist: song.artist,
      sections: const [
        SongSection(name: 'Verse 1', lines: ['changed']),
      ],
    );
    final rebuilt = service.slides(edited, maxLinesPerSlide: 5);
    expect(identical(first, rebuilt), isFalse);
    expect(rebuilt.first.lines, ['changed']);
  });

  test('arrangement survives JSON round-trip', () {
    final arrangement = SongArrangement.defaultFor(_song());
    final restored = SongArrangement.fromJson(
      'song-1',
      json.decode(json.encode(arrangement.toJson())) as Map<String, dynamic>,
    );
    expect(restored.entries.length, 3);
    expect(restored.entries.last.sectionIndex, 2);
  });
}
