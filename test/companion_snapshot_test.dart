import 'package:chancel/models/models.dart';
import 'package:chancel/services/companion_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

SongItem _song() => const SongItem(
  id: 'song-1',
  title: 'Amazing Grace',
  artist: 'John Newton',
  key: 'G',
  sections: [
    SongSection(name: 'Verse 1', lines: ['Amazing grace']),
    SongSection(name: 'Chorus', lines: ['How sweet the sound']),
  ],
);

LiveSongSlidePayload _slide({
  required int index,
  required String section,
  required List<String> lines,
}) => LiveSongSlidePayload(
  songId: 'song-1',
  songTitle: 'Amazing Grace',
  songArtist: 'John Newton',
  sectionName: section,
  lines: lines,
  slideIndex: index,
  totalSlides: 2,
  sectionIndex: index,
);

void main() {
  test('song snapshot carries parsed lines, next slide and key', () {
    final slides = [
      _slide(
        index: 0,
        section: 'Verse 1',
        lines: [
          'Amazing grace // Amazing grace meaning',
          'Amazing grace // Amazing grace meaning',
        ],
      ),
      _slide(index: 1, section: 'Chorus', lines: ['How sweet the sound']),
    ];

    final snapshot = buildCompanionSnapshot(
      DisplayState(
        isLive: true,
        contentType: ContentType.song,
        activeSongSlide: slides.first,
      ),
      song: _song(),
      songSlides: slides,
      now: DateTime.fromMillisecondsSinceEpoch(1000000),
    );

    expect(snapshot['contentType'], 'song');
    expect(snapshot['title'], 'Amazing Grace');
    expect(snapshot['section'], 'Verse 1');
    expect(snapshot['key'], 'G');
    expect(snapshot['isLive'], isTrue);
    expect(snapshot['totalSlides'], 2);

    final lines = snapshot['lines'] as List<Map<String, dynamic>>;
    expect(lines, hasLength(1));
    expect(lines.first['text'], 'Amazing grace');
    expect(lines.first['translation'], 'Amazing grace meaning');
    expect(lines.first['repeat'], 2);

    final next = snapshot['nextLines'] as List<Map<String, dynamic>>;
    expect(next, hasLength(1));
    expect(next.first['text'], 'How sweet the sound');
    expect(snapshot['nextSection'], 'Chorus');

    final slideSummaries = snapshot['songSlides'] as List<Map<String, dynamic>>;
    expect(slideSummaries, hasLength(2));
    expect(slideSummaries.first['section'], 'Verse 1');
    expect(slideSummaries.first['text'], 'Amazing grace');
    expect(slideSummaries.last['section'], 'Chorus');
  });

  test('scripture snapshot uses the live verse and translation', () {
    final snapshot = buildCompanionSnapshot(
      DisplayState(
        isLive: true,
        contentType: ContentType.scripture,
        activeScripture: VerseItem(
          reference: 'John 3:16',
          book: 'John',
          chapter: 3,
          verse: 16,
          text: 'For God so loved the world',
          translation: 'KJV',
        ),
      ),
    );

    expect(snapshot['contentType'], 'scripture');
    expect(snapshot['title'], 'John 3:16');
    expect(snapshot['subtitle'], 'KJV');
    expect(snapshot['section'], 'SCRIPTURE');
    expect(snapshot['book'], 'John');
    expect(snapshot['chapter'], 3);
    expect(snapshot['verse'], 16);
    final lines = snapshot['lines'] as List<Map<String, dynamic>>;
    expect(lines.single['text'], 'For God so loved the world');
  });

  test(
    'scripture snapshot hides the internal extension translation suffix',
    () {
      final snapshot = buildCompanionSnapshot(
        DisplayState(
          isLive: true,
          contentType: ContentType.scripture,
          activeScripture: VerseItem(
            reference: 'John 3:16',
            book: 'John',
            chapter: 3,
            verse: 16,
            text: 'For God so loved the world',
            translation: 'NIVX',
          ),
        ),
      );

      expect(snapshot['subtitle'], 'NIV');
    },
  );

  test('countdown snapshot exposes the target for local ticking', () {
    final now = DateTime.fromMillisecondsSinceEpoch(1000000);
    final countdown = CountdownItem(
      id: 'countdown-1',
      title: 'Service starts',
      subtitle: 'Welcome',
      totalSeconds: 600,
      remainingSeconds: 600,
      isRunning: true,
      targetEpochMs: now.millisecondsSinceEpoch + 300000,
    );

    final snapshot = buildCompanionSnapshot(
      DisplayState(
        isLive: true,
        contentType: ContentType.countdown,
        activeCountdown: countdown,
      ),
      now: now,
    );

    expect(snapshot['contentType'], 'countdown');
    expect(snapshot['title'], 'Service starts');
    expect(snapshot['countdownRemainingSeconds'], 300);
    expect(
      snapshot['countdownTargetEpochMs'],
      now.millisecondsSinceEpoch + 300000,
    );
  });

  test('black and clear flags survive the snapshot', () {
    final snapshot = buildCompanionSnapshot(
      DisplayState(
        isLive: true,
        isBlack: true,
        contentType: ContentType.song,
        activeSongSlide: _slide(index: 0, section: 'Verse 1', lines: ['One']),
      ),
    );

    expect(snapshot['isBlack'], isTrue);
    expect(snapshot['isClear'], isFalse);
  });
}
