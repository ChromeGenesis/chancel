import 'package:chancel/models/models.dart';
import 'package:chancel/screens/tv/tv_song_render.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

DisplayState _state(String alignment) => DisplayState(
  contentType: ContentType.song,
  isLive: true,
  activeSongSlide: LiveSongSlidePayload(
    songId: 'song-1',
    songTitle: 'Amazing Grace',
    songArtist: 'John Newton',
    sectionName: 'Verse 1',
    lines: const [
      'Amazing grace, how sweet the sound',
      'That saved a wretch like me',
      'Amazing grace // Amazing grace meaning',
    ],
    slideIndex: 0,
    totalSlides: 1,
  ),
  theme: DisplayThemeConfig(lyricAlignment: alignment, showTranslation: true),
);

Future<void> _pump(WidgetTester tester, DisplayState state) async {
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: TvSongRender(
          state: state,
          calculatedHeaderSize: 50,
          calculatedSubSize: 20,
          calculatedBodySize: 80,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('lyric alignment survives theme serialization', () {
    final restored = DisplayThemeConfig.fromJson(
      DisplayThemeConfig(lyricAlignment: 'left').toJson(),
    );
    expect(restored.textAlignmentEnum, DisplayTextAlignment.left);
  });

  test('right alignment survives theme serialization', () {
    final restored = DisplayThemeConfig.fromJson(
      DisplayThemeConfig(lyricAlignment: 'right').toJson(),
    );
    expect(restored.textAlignmentEnum, DisplayTextAlignment.right);
  });

  testWidgets('centered is the default', (tester) async {
    await _pump(tester, _state('center'));
    final text = tester.widget<Text>(
      find.text('Amazing grace, how sweet the sound'),
    );
    expect(text.textAlign, TextAlign.center);
  });

  testWidgets('left aligns lyrics and translation', (tester) async {
    await _pump(tester, _state('left'));
    final primary = tester.widget<Text>(
      find.text('Amazing grace, how sweet the sound'),
    );
    final translation = tester.widget<Text>(
      find.text('(Amazing grace meaning)'),
    );
    expect(primary.textAlign, TextAlign.left);
    expect(translation.textAlign, TextAlign.left);
  });

  testWidgets('right aligns lyrics and translation', (tester) async {
    await _pump(tester, _state('right'));
    final primary = tester.widget<Text>(
      find.text('Amazing grace, how sweet the sound'),
    );
    final translation = tester.widget<Text>(
      find.text('(Amazing grace meaning)'),
    );
    expect(primary.textAlign, TextAlign.right);
    expect(translation.textAlign, TextAlign.right);
  });
}
