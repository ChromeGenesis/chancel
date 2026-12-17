import 'package:chancel/models/models.dart';
import 'package:chancel/services/air_history.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DisplayState song(String title, {int slide = 0}) => DisplayState(
    contentType: ContentType.song,
    isLive: true,
    activeSongSlide: LiveSongSlidePayload(
      songId: title.toLowerCase(),
      songTitle: title,
      songArtist: '',
      sectionName: 'Verse 1',
      lines: const ['line'],
      slideIndex: slide,
      totalSlides: 3,
    ),
  );

  DisplayState verse(String reference) => DisplayState(
    contentType: ContentType.scripture,
    isLive: true,
    activeScripture: VerseItem(
      reference: reference,
      book: 'Genesis',
      chapter: 1,
      verse: 1,
      text: 'In the beginning',
    ),
  );

  DisplayState photo(String path) => DisplayState(
    contentType: ContentType.photo,
    isLive: true,
    activePhotoPath: path,
  );

  DisplayState countdown(String title) => DisplayState(
    contentType: ContentType.countdown,
    isLive: true,
    activeCountdown: CountdownItem(
      id: title.toLowerCase(),
      title: title,
      totalSeconds: 300,
      targetEpochMs: 1,
    ),
  );

  DisplayState splash(String name) => DisplayState(
    contentType: ContentType.splash,
    isLive: true,
    churchSplash: ChurchSplashInfo(name: name),
  );

  test('a new item becomes the previous target and reads back its name', () {
    final history = AirHistory();
    final previous = song('10,000 Reasons');
    history.remember(previous, verse('Genesis 1:1'));

    expect(history.canUndo, isTrue);
    expect(history.label, '10,000 Reasons');
    expect(history.takePrevious(), same(previous));
    expect(history.canUndo, isFalse);
  });

  test('re-firing the same item does not add an entry', () {
    final history = AirHistory();
    history.remember(song('Way Maker', slide: 1), song('Way Maker', slide: 1));
    expect(history.canUndo, isFalse);
  });

  test('a direct slide jump is undoable while a transport tick is not', () {
    final history = AirHistory();
    history.remember(song('Way Maker', slide: 1), song('Way Maker', slide: 2));
    expect(history.canUndo, isTrue);
    expect(history.length, 1);

    final tick = song('Way Maker', slide: 2).copyWith(imageZoom: 1.4);
    history.remember(song('Way Maker', slide: 2), tick);
    expect(history.length, 1);
  });

  test('the stack is bounded', () {
    final history = AirHistory(limit: 2);
    history.remember(song('One'), song('Two'));
    history.remember(song('Two'), song('Three'));
    history.remember(song('Three'), song('Four'));

    expect(history.length, 2);
    expect(history.label, 'Three');
    expect(history.takePrevious()?.activeSongSlide?.songTitle, 'Three');
    expect(history.takePrevious()?.activeSongSlide?.songTitle, 'Two');
    expect(history.canUndo, isFalse);
  });

  test('describes each kind of live item', () {
    expect(AirHistory.describe(verse('John 3:16')), 'John 3:16');
    expect(
      AirHistory.describe(photo('/media/easter/poster.jpg')),
      'poster.jpg',
    );
    expect(AirHistory.describe(countdown('Pre-Service')), 'Pre-Service');
    expect(AirHistory.describe(splash('Grace Chapel')), 'Grace Chapel');
  });

  test('stage agenda cues read as their title, not the media label', () {
    final state = DisplayState(
      contentType: ContentType.media,
      isLive: true,
      activeMedia: MediaItem(
        id: 'cue_stage_1',
        title: 'Opening Worship & Praise',
        category: 'Stage Agenda',
        type: 'slide',
        titleText: 'Opening Worship & Praise',
        subtitleText: 'Worship Ministration',
      ),
    );
    expect(AirHistory.describe(state), 'Opening Worship & Praise');
  });

  test('recent entries read newest first and restore jumps back', () {
    final history = AirHistory();
    history.remember(song('One'), song('Two'));
    history.remember(song('Two'), song('Three'));
    history.remember(song('Three'), song('Four'));

    final recent = history.entries;
    expect(recent.map((e) => e.label).toList(), ['Three', 'Two', 'One']);
    expect(recent.map((e) => e.stepsBack).toList(), [1, 2, 3]);
    expect(recent.first.detail, isNotEmpty);

    final jumped = history.restoreAt(2);
    expect(jumped?.activeSongSlide?.songTitle, 'Two');
    expect(history.label, 'One');
    expect(history.length, 1);
    expect(history.restoreAt(0), isNull);
    expect(history.restoreAt(2), isNull);
  });

  test('an empty history describes nothing', () {
    final history = AirHistory();
    expect(history.label, isEmpty);
    expect(history.takePrevious(), isNull);
    history.remember(song('One'), song('Two'));
    history.clear();
    expect(history.canUndo, isFalse);
  });
}
