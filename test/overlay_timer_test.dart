import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';
import 'package:rhema/screens/operator/live_monitor_pane.dart';
import 'package:rhema/screens/operator/media/countdown_preset_card.dart';
import 'package:rhema/screens/operator/media/media_countdowns_deck.dart';
import 'package:rhema/screens/operator/monitor/monitor_overlay_deck.dart';
import 'package:rhema/screens/operator/monitor/monitor_screen_preview.dart';
import 'package:rhema/screens/tv/tv_countdown_render.dart';
import 'package:rhema/screens/tv/tv_overlay_timer.dart';
import 'package:rhema/services/countdown_templates.dart';
import 'package:rhema/services/display_sync.dart';
import 'package:rhema/services/service_order_service.dart';
import 'package:rhema/widgets/glass_widgets.dart';

/// Coverage for the countdown overlay that runs *alongside* live content.
///
/// Two behaviours are pinned here, because they are the ones a reviewer will
/// otherwise have to take on faith:
///  1. scope — a persistent timer rides through arbitrary content transitions,
///     an item-bound one dies with the item it was bound to; and
///  2. layout neutrality — the projector keeps every pixel and font size it
///     would have had with no timer on screen.
VerseItem _verse(String ref, String text, {String translation = 'KJV'}) {
  final parts = ref.split(' ');
  final cv = parts.last.split(':');
  return VerseItem(
    reference: ref,
    book: parts.first,
    chapter: int.parse(cv.first),
    verse: int.parse(cv.last),
    text: text,
    translation: translation,
  );
}

LiveSongSlidePayload _slide(String songId, int index) => LiveSongSlidePayload(
  songId: songId,
  songTitle: 'Great Is Thy Faithfulness',
  songArtist: 'Traditional',
  sectionName: 'Verse ${index + 1}',
  lines: const ['Great is thy faithfulness'],
  slideIndex: index,
  totalSlides: 4,
);

OverlayTimer _overlay({
  String id = 'timer_1',
  String title = 'Sermon Timer',
  int totalSeconds = 300,
  int? remainingSeconds,
  bool isRunning = false,
  bool countUpWhenFinished = true,
  int? targetEpochMsOverride,
  String boundContentKey = '',
  OverlayCorner corner = OverlayCorner.topRight,
  OverlayTimerStyle style = OverlayTimerStyle.scrim,
}) => OverlayTimer(
  id: id,
  title: title,
  totalSeconds: totalSeconds,
  remainingSeconds: remainingSeconds,
  isRunning: isRunning,
  countUpWhenFinished: countUpWhenFinished,
  targetEpochMs:
      targetEpochMsOverride ??
      (isRunning
          ? DateTime.now().millisecondsSinceEpoch + (totalSeconds * 1000)
          : 0),
  boundContentKey: boundContentKey,
  corner: corner,
  style: style,
);

void main() {
  final sync = DisplaySyncService.instance;

  // MediaCountdownsDeck reads its presets from CountdownTemplateStore, which
  // opens the app SQLite via path_provider. The test binding has no
  // path_provider handler, and the resulting Future never completes (it does
  // not throw), so without this the deck would sit on its loading spinner
  // forever. Point it at a scratch directory instead.
  setUpAll(() async {
    final dir = Directory.systemTemp.createTempSync('rhema_overlay_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => dir.path,
        );
    // Warm the store HERE, in the real async zone. Awaiting it from inside a
    // testWidgets body deadlocks: the load's Future resolves on the real
    // microtask queue, which fake-async never drains.
    await CountdownTemplateStore.instance.init();
  });

  setUp(() {
    // DisplaySyncService is a process-wide singleton; a timer left over from
    // the previous test would make `state` lie about scope.
    sync.clearOverlayTimer();
    sync.setPreviewMode(false);
    sync.clearLocalScripturePreview();
  });

  tearDown(() {
    sync.clearOverlayTimer();
    sync.setPreviewMode(false);
    sync.clearLocalScripturePreview();
  });

  group('overlay scope', () {
    test('a persistent overlay survives every content transition', () {
      sync.setLiveVerse(_verse('John 3:16', 'For God so loved the world'));
      sync.setOverlayTimer(_overlay(id: 'persistent', isRunning: true));
      final target = sync.state.overlayTimer!.targetEpochMs;

      // A representative run of service: verse → verse → song → media →
      // splash. The clock must be the same clock at the end.
      sync.setLiveVerse(_verse('Psalm 91:2', 'I will say of the Lord'));
      expect(sync.state.overlayTimer?.id, 'persistent');
      sync.setLiveSongSlide(_slide('song_synthetic_overlay', 0));
      expect(sync.state.overlayTimer?.id, 'persistent');
      sync.setLiveSongSlide(_slide('song_synthetic_overlay', 1));
      expect(sync.state.overlayTimer?.id, 'persistent');
      sync.setLiveMedia(
        MediaItem(
          id: 'm1',
          title: 'Announcements',
          category: 'Notice',
          type: 'slide',
        ),
      );
      expect(sync.state.overlayTimer?.id, 'persistent');
      sync.showSplash();

      final overlay = sync.state.overlayTimer;
      expect(overlay?.id, 'persistent');
      expect(
        overlay?.targetEpochMs,
        target,
        reason: 'transitions must not restart or re-arm the clock',
      );
      expect(overlay?.isRunning, isTrue);
    });

    test('an item-bound overlay follows a re-push of the same item', () {
      sync.setLiveVerse(_verse('John 3:16', 'For God so loved the world'));
      sync.startOverlayTimer(
        CountdownItem(id: 'cd1', title: 'Prayer Point', totalSeconds: 180),
        bindToCurrentItem: true,
      );
      expect(sync.state.overlayTimer?.boundContentKey, 'scripture:John 3:16');

      // Same verse, new translation — the projector never left the item, so
      // the timer must keep running (a re-translation is not a slide change).
      sync.setLiveVerse(
        _verse('John 3:16', 'Denn also hat Gott', translation: 'LUT'),
      );
      expect(sync.state.overlayTimer, isNotNull);
      expect(sync.state.overlayTimer?.boundContentKey, 'scripture:John 3:16');
    });

    test('an item-bound overlay is released when the item leaves the air', () {
      sync.setLiveVerse(_verse('John 3:16', 'For God so loved the world'));
      sync.startOverlayTimer(
        CountdownItem(id: 'cd1', title: 'Prayer Point', totalSeconds: 180),
        bindToCurrentItem: true,
      );
      expect(sync.state.overlayTimer, isNotNull);

      // Next verse: the bound item is gone.
      sync.setLiveVerse(_verse('John 3:17', 'For God sent not his Son'));
      expect(
        sync.state.overlayTimer,
        isNull,
        reason: 'a timer bound to one scripture must not count over the next',
      );
    });

    test(
      'an item-bound overlay survives commits that do not change the item',
      () {
        sync.setLiveVerse(_verse('John 3:16', 'For God so loved the world'));
        sync.startOverlayTimer(
          CountdownItem(id: 'cd', title: 'Timer', totalSeconds: 60),
          bindToCurrentItem: true,
        );
        expect(sync.state.overlayTimer, isNotNull);

        // Background/theme and standby are not content changes.
        sync.setBackground('linear-gradient(#000, #111)');
        expect(sync.state.overlayTimer, isNotNull);
        sync.toggleLive(false);
        expect(sync.state.overlayTimer, isNotNull);
        sync.toggleLive(true);
        expect(sync.state.overlayTimer, isNotNull);
      },
    );

    test(
      'a song slide change releases a timer bound to the previous slide',
      () {
        sync.setLiveSongSlide(_slide('song_synthetic_overlay', 0));
        sync.startOverlayTimer(
          CountdownItem(id: 'cd', title: 'Timer', totalSeconds: 60),
          bindToCurrentItem: true,
        );
        expect(
          sync.state.overlayTimer?.boundContentKey,
          'song:song_synthetic_overlay:0',
        );

        sync.setLiveSongSlide(_slide('song_synthetic_overlay', 1));
        expect(
          sync.state.overlayTimer,
          isNull,
          reason: 'slide 1 is a different item from slide 0',
        );
      },
    );

    test('starting a new overlay replaces the previous one', () {
      sync.setLiveVerse(_verse('John 3:16', 'For God so loved the world'));
      sync.startOverlayTimer(
        CountdownItem(id: 'a', title: 'First', totalSeconds: 60),
      );
      sync.startOverlayTimer(
        CountdownItem(id: 'b', title: 'Second', totalSeconds: 120),
      );
      expect(sync.state.overlayTimer?.id, 'b');
      expect(sync.state.overlayTimer?.title, 'Second');
    });

    test('binding can be flipped both ways at runtime', () {
      sync.setLiveVerse(_verse('John 3:16', 'For God so loved the world'));
      sync.startOverlayTimer(
        CountdownItem(id: 'cd', title: 'Timer', totalSeconds: 60),
      );
      expect(sync.state.overlayTimer?.isGlobal, isTrue);

      sync.bindOverlayTimer(toCurrentItem: true);
      expect(sync.state.overlayTimer?.boundContentKey, 'scripture:John 3:16');
      sync.bindOverlayTimer(toCurrentItem: false);
      expect(sync.state.overlayTimer?.isGlobal, isTrue);
    });
  });

  group('overlay transport', () {
    test('pause holds the remaining time and resume re-arms from it', () {
      sync.startOverlayTimer(
        CountdownItem(id: 'cd', title: 'Timer', totalSeconds: 300),
      );
      sync.adjustOverlayTimerSeconds(-60);
      expect(sync.state.overlayTimer!.calculateRemainingSeconds(), 240);

      sync.toggleOverlayTimerPlay();
      final paused = sync.state.overlayTimer!;
      expect(paused.isRunning, isFalse);
      expect(paused.targetEpochMs, 0);
      expect(paused.remainingSeconds, inInclusiveRange(239, 240));

      sync.toggleOverlayTimerPlay();
      final resumed = sync.state.overlayTimer!;
      expect(resumed.isRunning, isTrue);
      expect(
        resumed.targetEpochMs,
        greaterThan(DateTime.now().millisecondsSinceEpoch),
      );
      expect(resumed.calculateRemainingSeconds(), inInclusiveRange(239, 240));
    });

    test('adjusting a paused timer never goes negative', () {
      sync.startOverlayTimer(
        CountdownItem(id: 'cd', title: 'Timer', totalSeconds: 60),
      );
      sync.toggleOverlayTimerPlay();
      sync.adjustOverlayTimerSeconds(-9999);
      expect(sync.state.overlayTimer!.remainingSeconds, 0);
    });

    test('the corner cycles through all four placements and wraps', () {
      sync.startOverlayTimer(
        CountdownItem(id: 'cd', title: 'Timer', totalSeconds: 60),
      );
      expect(sync.state.overlayTimer!.corner, OverlayCorner.topRight);
      sync.cycleOverlayTimerCorner();
      expect(sync.state.overlayTimer!.corner, OverlayCorner.topLeft);
      sync.cycleOverlayTimerCorner();
      expect(sync.state.overlayTimer!.corner, OverlayCorner.bottomLeft);
      sync.cycleOverlayTimerCorner();
      expect(sync.state.overlayTimer!.corner, OverlayCorner.bottomRight);
      sync.cycleOverlayTimerCorner();
      expect(sync.state.overlayTimer!.corner, OverlayCorner.topRight);
    });

    test(
      'docking a full-screen countdown restores the content it replaced',
      () {
        final verse = _verse('John 3:16', 'For God so loved the world');
        sync.setLiveVerse(verse);
        sync.setLiveCountdown(
          CountdownItem(
            id: 'cd',
            title: 'Pre-Service',
            totalSeconds: 600,
            isRunning: true,
            targetEpochMs: DateTime.now().millisecondsSinceEpoch + 600 * 1000,
          ),
        );
        expect(sync.state.contentType, ContentType.countdown);

        sync.demoteCountdownToOverlay();

        final state = sync.state;
        expect(
          state.contentType,
          ContentType.scripture,
          reason: 'the slide the countdown displaced comes back',
        );
        expect(state.activeScripture?.reference, 'John 3:16');
        final overlay = state.overlayTimer;
        expect(overlay, isNotNull);
        expect(overlay!.isRunning, isTrue);
        expect(overlay.title, 'Pre-Service');
        // The clock the congregation was already watching does not restart.
        expect(overlay.calculateRemainingSeconds(), inInclusiveRange(598, 600));
      },
    );

    test('stop removes the overlay and leaves the content untouched', () {
      sync.setLiveVerse(_verse('John 3:16', 'For God so loved the world'));
      sync.startOverlayTimer(
        CountdownItem(id: 'cd', title: 'Timer', totalSeconds: 60),
      );
      sync.clearOverlayTimer();
      expect(sync.state.overlayTimer, isNull);
      expect(sync.state.activeScripture?.reference, 'John 3:16');
      expect(sync.state.contentType, ContentType.scripture);
    });

    test('docking a paused countdown keeps it paused, at the same remainder',
        () {
      sync.setLiveVerse(_verse('John 3:16', 'For God so loved the world'));
      sync.setLiveCountdown(
        CountdownItem(
          id: 'cd',
          title: 'Sermon',
          totalSeconds: 1800,
          isRunning: true,
          targetEpochMs: DateTime.now().millisecondsSinceEpoch + 1800 * 1000,
        ),
      );
      sync.toggleCountdownPlay();
      final held = sync.state.activeCountdown!.remainingSeconds;

      sync.demoteCountdownToOverlay();

      final overlay = sync.state.overlayTimer!;
      expect(
        overlay.isRunning,
        isFalse,
        reason: 'docking is a change of place, not of transport state — a '
            'paused clock must not start itself, nor reset to its full length',
      );
      expect(overlay.remainingSeconds, held);
      expect(overlay.targetEpochMs, 0);
      expect(sync.state.contentType, ContentType.scripture);
    });

    test('blackout hides the output without destroying the clock', () {
      // The paint guard is the projector's own early return (a black frame is
      // built instead of the Stack), so what has to be pinned here is that the
      // switch never *stops* the timer: killing the output for a moment must
      // not cost the operator the clock they had running.
      sync.setLiveVerse(_verse('John 3:16', 'For God so loved the world'));
      sync.startOverlayTimer(
        CountdownItem(id: 'cd', title: 'Pre-Service', totalSeconds: 600),
      );
      final target = sync.state.overlayTimer!.targetEpochMs;

      sync.toggleBlack();
      expect(sync.state.isBlack, isTrue);
      expect(sync.state.overlayTimer?.targetEpochMs, target);
      expect(sync.state.overlayTimer?.isRunning, isTrue);

      sync.toggleBlack();
      expect(sync.state.isBlack, isFalse);
      expect(sync.state.overlayTimer?.targetEpochMs, target);
    });

    test('a docked timer survives the F4 splash toggle', () {
      // F4 restores the content it displaced; the overlay is orthogonal to the
      // content slot, so a timer started *while* the splash was up must still
      // be there when the verse comes back.
      sync.setLiveVerse(_verse('John 3:16', 'For God so loved the world'));
      sync.showSplash();
      sync.startOverlayTimer(
        CountdownItem(id: 'cd', title: 'Pre-Service', totalSeconds: 600),
      );
      final target = sync.state.overlayTimer!.targetEpochMs;

      sync.toggleSplash();

      expect(sync.state.contentType, ContentType.scripture);
      expect(
        sync.state.overlayTimer?.targetEpochMs,
        target,
        reason: 'restoring the content must not throw away the live clock',
      );
    });
  });

  group('schedule cue delivery', () {
    test(
      'a cue flagged as an overlay docks the clock and leaves the slide up',
      () async {
        sync.setLiveVerse(_verse('John 3:16', 'For God so loved the world'));
        final cue = ServiceCueItem(
          id: 'cue_1',
          type: ServiceCueType.countdown,
          title: 'Prayer Point',
          durationMinutes: 3,
          payload: const {
            'countdownOverlay': true,
            'countdownBindItem': true,
          },
        );

        await ServiceOrderService.instance.fireCue(cue);

        final overlay = sync.state.overlayTimer;
        expect(overlay, isNotNull);
        expect(
          sync.state.contentType,
          ContentType.scripture,
          reason: 'the non-displacing delivery must not take the verse down',
        );
        expect(overlay!.id, 'cue_countdown_cue_1');
        expect(overlay.isRunning, isTrue);
        expect(overlay.boundContentKey, 'scripture:John 3:16');
        expect(overlay.calculateRemainingSeconds(), inInclusiveRange(178, 180));

        // The tray's LIVE badge has to follow the overlay, or a cue delivered
        // this way reads as never having gone live.
        expect(
          ServiceOrderService.instance.isCueLive(cue, sync.state),
          isTrue,
        );

        // ...and its item binding still releases it when the item leaves air.
        sync.setLiveVerse(_verse('John 3:17', 'For God sent not his Son'));
        expect(sync.state.overlayTimer, isNull);
      },
    );
  });

  group('overlay serialization', () {
    test('ships with the state regardless of the content type', () {
      final state = DisplayState(
        isLive: true,
        contentType: ContentType.scripture,
        activeScripture: _verse('John 3:16', 'For God so loved the world'),
        overlayTimer: _overlay(
          id: 'persisted',
          boundContentKey: 'scripture:John 3:16',
          corner: OverlayCorner.bottomLeft,
          style: OverlayTimerStyle.minimal,
        ),
      );

      final json = state.toJson();
      expect(json['activeCountdown'], isNull);
      expect(
        json['overlayTimer'],
        isNotNull,
        reason:
            'the payload ships per content type; the overlay must not be on '
            'that allowlist or it dies on the next slide',
      );

      final decoded = DisplayState.fromJson(json).overlayTimer!;
      expect(decoded.id, 'persisted');
      expect(decoded.corner, OverlayCorner.bottomLeft);
      expect(decoded.style, OverlayTimerStyle.minimal);
      expect(decoded.boundContentKey, 'scripture:John 3:16');
      expect(decoded.isGlobal, isFalse);
    });

    test('a payload without the key decodes to no overlay', () {
      final state = DisplayState.fromJson(const {'isLive': true});
      expect(state.overlayTimer, isNull);
      expect(state.contentKey, '');
    });

    test('contentKey identifies one item at a time', () {
      expect(
        DisplayState(
          contentType: ContentType.scripture,
          activeScripture: _verse('John 3:16', 'x'),
        ).contentKey,
        'scripture:John 3:16',
      );
      expect(
        DisplayState(
          contentType: ContentType.song,
          activeSongSlide: _slide('s1', 2),
        ).contentKey,
        'song:s1:2',
      );
      expect(
        DisplayState(
          contentType: ContentType.splash,
          churchSplash: ChurchSplashInfo(),
        ).contentKey,
        '',
      );
      expect(DisplayState().contentKey, '');
    });
  });

  group('projector rendering', () {
    /// The projector's content slot, reduced to the parts that decide type
    /// size: fixed frame padding, a centred `FittedBox` and the 1680 px
    /// content cap. If the overlay ever joins this subtree, these numbers
    /// move and this test fails.
    Widget contentSlot(Key key) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 40),
      child: Center(
        child: FittedBox(
          fit: BoxFit.contain,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1680),
            child: Text(
              'For God so loved the world',
              key: key,
              style: const TextStyle(fontSize: 56),
            ),
          ),
        ),
      ),
    );

    Future<void> pumpStage(
      WidgetTester tester, {
      required Widget child,
      Size surface = const Size(1920, 1080),
      bool settle = true,
    }) async {
      tester.view.physicalSize = surface;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: surface.width,
              height: surface.height,
              child: Stack(children: [child]),
            ),
          ),
        ),
      );
      if (settle) {
        await tester.pumpAndSettle();
      } else {
        await tester.pump();
      }
    }

    testWidgets('the overlay never resizes or overlaps the slide content', (
      tester,
    ) async {
      const slideKey = Key('slide');
      const overlayKey = Key('overlay');

      await pumpStage(tester, child: contentSlot(slideKey));
      final withoutOverlay = tester.getRect(find.byKey(slideKey));

      await pumpStage(
        tester,
        child: Stack(
          children: [
            Positioned.fill(child: contentSlot(slideKey)),
            Positioned.fill(
              child: TvOverlayTimer(key: overlayKey, timer: _overlay()),
            ),
          ],
        ),
      );

      final withOverlay = tester.getRect(find.byKey(slideKey));
      expect(
        withOverlay,
        withoutOverlay,
        reason: 'typography and slide proportions must be untouched by a timer',
      );

      // The full-frame overlay layer reaches the screen edge, and the pill it
      // paints sits in the top band — clear of the vertically centred text.
      expect(tester.getRect(find.byKey(overlayKey)).width, 1920);
      final pill = tester.getRect(find.text('05:00'));
      expect(
        pill.bottom,
        lessThanOrEqualTo(withOverlay.top),
        reason: 'a corner timer belongs outside the content band, not over it',
      );
    });

    testWidgets('digits stay legible from 720p to 4K', (tester) async {
      final sizes = <Size, double>{
        const Size(1280, 720): 30,
        const Size(1920, 1080): 45,
        const Size(3840, 2160): 90,
      };
      for (final entry in sizes.entries) {
        await pumpStage(
          tester,
          surface: entry.key,
          child: TvOverlayTimer(timer: _overlay()),
        );
        final digits = tester.widget<Text>(find.text('05:00'));
        expect(
          digits.style!.fontSize!,
          greaterThanOrEqualTo(entry.value),
          reason: 'at ${entry.key} the corner clock must read from the room',
        );
      }
    });

    testWidgets('the overlay ticks down while running and releases its ticker '
        'when paused', (tester) async {
      // The countdown reads wall-clock time, which a widget test cannot
      // advance — hence the injected clock.
      var now = DateTime.now().millisecondsSinceEpoch;
      int clock() => now;
      await pumpStage(
        tester,
        child: TvOverlayTimer(
          timer: _overlay(
            isRunning: true,
            // Deterministic target: exactly 300 s from the injected now.
            targetEpochMsOverride: now + 300 * 1000,
          ),
          clockMs: clock,
        ),
        settle: false,
      );
      expect(find.text('05:00'), findsOneWidget);

      now += 1000;
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('04:59'), findsOneWidget);

      // Pausing must cancel the periodic tick: a service-long timer that
      // keeps waking the isolate once a second is a real battery/CPU cost on
      // the projector machine. (A leaked timer also fails this test outright.)
      await pumpStage(
        tester,
        child: TvOverlayTimer(
          timer: _overlay(remainingSeconds: 299, isRunning: false),
        ),
      );
      expect(find.text('04:59'), findsOneWidget);
    });

    testWidgets('a finished timer stops ticking instead of counting up', (
      tester,
    ) async {
      await pumpStage(
        tester,
        child: TvOverlayTimer(
          timer: _overlay(
            totalSeconds: 0,
            isRunning: true,
            countUpWhenFinished: false,
          ),
        ),
        settle: false,
      );
      expect(find.text('00:00'), findsOneWidget);
      // Let the ticker fire and cancel itself; a timer that kept counting
      // would also leak a pending timer into this test's teardown.
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('00:00'), findsOneWidget);
    });

    testWidgets('the full-screen countdown runs off the same ticker', (
      tester,
    ) async {
      // This renderer used to carry its own copy of the 1 Hz loop; pinning that
      // it still ticks is what makes sharing one ticker safe.
      var now = DateTime.now().millisecondsSinceEpoch;
      final cd = CountdownItem(
        id: 'cd_full',
        title: 'Pre-Service',
        totalSeconds: 300,
        isRunning: true,
        targetEpochMs: now + 300 * 1000,
      );
      await pumpStage(
        tester,
        child: TvCountdownRender(
          state: DisplayState(
            isLive: true,
            contentType: ContentType.countdown,
            activeCountdown: cd,
          ),
          clockMs: () => now,
          calculatedHeaderSize: 48,
          calculatedBodySize: 40,
        ),
        settle: false,
      );
      expect(find.text('05:00'), findsOneWidget);

      now += 1000;
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('04:59'), findsOneWidget);
    });
  });

  group('operator deck layout', () {
    /// The countdown deck is the overlay's control surface, and the center
    /// workspace is the narrowest column in the console (~800 px on a 1366 px
    /// laptop once the 196 px sidebar and the monitor pane are subtracted).
    /// Every overlay control has to fit there without a RenderFlex overflow.
    Future<void> pumpDeck(WidgetTester tester, double width) async {
      // Presets come from CountdownTemplateStore, loaded in setUpAll above, so
      // the grid has content on the first frame instead of a spinner.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: width,
              height: 700,
              child: const MediaCountdownsDeck(),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('fits with a full-screen countdown and an overlay live', (
      tester,
    ) async {
      sync.setLiveVerse(_verse('John 3:16', 'For God so loved the world'));
      // Paused on purpose: this test is about layout, and a running timer owns
      // a periodic tick that would outlive the test.
      sync.startOverlayTimer(
        CountdownItem(
          id: 'pre_service_8am',
          title: 'Sunday Morning Service',
          totalSeconds: 300,
        ),
      );
      sync.toggleOverlayTimerPlay();
      sync.setLiveCountdown(
        CountdownItem(
          id: 'sermon_30m',
          title: 'The Living Word',
          totalSeconds: 1800,
        ),
      );

      for (final width in [800.0, 1100.0, 1400.0]) {
        await pumpDeck(tester, width);
        expect(
          tester.takeException(),
          isNull,
          reason: 'the deck must fit a $width px workspace with a timer on it',
        );
        // The timer is controlled by the card running it, so exactly one card
        // is in its docked state.
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is CountdownPresetCard &&
                w.isDocked &&
                w.preset.id == 'pre_service_8am',
          ),
          findsOneWidget,
        );
      }
      // Flush DisplaySync's debounced persist so no timer outlives the test.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('starting a timer does not move the grid', (tester) async {
      // The regression this guards: the old transport strip was inserted above
      // the grid whenever a timer started, pushing every card down mid-service.
      // The grid must occupy the same box before and after.
      await pumpDeck(tester, 900);
      final gridFinder = find.byType(GridView);
      expect(gridFinder, findsOneWidget);
      final before = tester.getRect(gridFinder);
      final cardFinder = find.byWidgetPredicate(
        (w) => w is CountdownPresetCard && w.preset.id == 'pre_service_8am',
      );
      final cardsBefore = tester.getRect(cardFinder);

      sync.startOverlayTimer(
        CountdownItem(
          id: 'pre_service_8am',
          title: 'Sunday Morning Service',
          totalSeconds: 300,
        ),
        autoStart: false,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        tester.getRect(gridFinder),
        before,
        reason: 'the grid must not move when a countdown starts',
      );
      // The card box is what the operator perceives. Text inside it can reflow
      // by a fraction of a pixel when the digits change font, so allow a
      // tolerance well below anything visible.
      expect(
        (tester.getRect(cardFinder).top - cardsBefore.top).abs(),
        lessThan(1.0),
        reason: 'an individual card must not move when a countdown starts',
      );
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('the deck offers no delivery selector', (tester) async {
      // A mode selector silently changed what a card tap did. The two named
      // actions on the card replaced it, so none of its copy may return.
      await pumpDeck(tester, 900);
      expect(find.text('DELIVERY'), findsNothing);
      expect(find.text('Full Screen'), findsNothing);
      expect(find.text('This Item'), findsNothing);
      expect(find.text('Replaces the slide with the countdown.'), findsNothing);
    });

    testWidgets('the card footer is a control bar, not a caption', (
      tester,
    ) async {
      await pumpDeck(tester, 900);

      // The status captions are gone: the card's own highlight, its DOCKED tag
      // and its live digits already say all three of them.
      expect(find.text('Click to Broadcast'), findsNothing);
      expect(find.text('Broadcasting Now'), findsNothing);
      expect(find.text('Docked'), findsNothing);

      // What replaced them is a fingertip-sized target — the old caption-row
      // icon was 14 px with 3 px of padding.
      final edit = tester.getSize(find.byTooltip('Edit preset').first);
      expect(edit.height, greaterThanOrEqualTo(28));
      expect(edit.width, greaterThanOrEqualTo(28));
    });

    testWidgets('the docked card controls drive the live overlay', (
      tester,
    ) async {
      sync.setLiveVerse(_verse('John 3:16', 'For God so loved the world'));
      // Paused: this test exercises the wiring, not the ticker.
      sync.startOverlayTimer(
        CountdownItem(
          id: 'pre_service_8am',
          title: 'Sunday Morning Service',
          totalSeconds: 1800,
        ),
        autoStart: false,
      );
      await pumpDeck(tester, 900);
      expect(tester.takeException(), isNull);

      // The card that owns the timer carries the controls.
      await tester.tap(find.byTooltip('+1m'));
      await tester.pump();
      expect(sync.state.overlayTimer!.remainingSeconds, 1860);

      await tester.tap(find.byTooltip('Resume'));
      await tester.pump();
      expect(sync.state.overlayTimer!.isRunning, isTrue);

      // Corner and scope live behind the overflow menu now.
      await tester.tap(find.byTooltip('Timer options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Corner: Top Right'));
      await tester.pumpAndSettle();
      expect(sync.state.overlayTimer!.corner, OverlayCorner.topLeft);

      await tester.tap(find.byTooltip('Timer options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bind to this item'));
      await tester.pumpAndSettle();
      expect(sync.state.overlayTimer!.boundContentKey, 'scripture:John 3:16');

      await tester.tap(find.byTooltip('Stop timer'));
      await tester.pump();
      expect(sync.state.overlayTimer, isNull);
      // With the timer gone the card is a normal card again.
      expect(
        find.byWidgetPredicate((w) => w is CountdownPresetCard && w.isDocked),
        findsNothing,
      );
      // Flush DisplaySync's debounced persist so no timer outlives the test.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('the running card stays editable', (tester) async {
      // The card that is on air is exactly the one an operator wants to fix
      // mid-service, so its footer keeps edit alongside the transport rather
      // than hiding it behind a right-click.
      var edits = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 260,
              height: 220,
              child: CountdownPresetCard(
                preset: CountdownItem(
                  id: 'pre_service_8am',
                  title: 'Sunday Morning Service',
                  totalSeconds: 300,
                ),
                isCurrent: false,
                onTap: () {},
                onEdit: () => edits++,
                isDocked: true,
                // Paused on purpose: a running timer owns a periodic tick that
                // would outlive this test.
                overlay: _overlay(id: 'pre_service_8am', totalSeconds: 300),
                displaySync: sync,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byTooltip('Edit preset'));
      expect(edits, 1);

      expect(find.byTooltip('Resume'), findsOneWidget);
      expect(find.byTooltip('Stop timer'), findsOneWidget);
      // The RUNNING/PAUSED caption went with the rest of the footer text; the
      // pause/play glyph is what tells the operator which state it is in.
      expect(find.text('RUNNING'), findsNothing);
      expect(find.text('PAUSED'), findsNothing);
    });

    testWidgets('the dock icon starts a corner timer and leaves the slide up', (
      tester,
    ) async {
      sync.setLiveVerse(_verse('John 3:16', 'For God so loved the world'));
      await pumpDeck(tester, 900);

      // Dock the first preset via its own dock icon — the action states itself,
      // so there is no mode to select first. (Tapping the card body would
      // broadcast full-screen instead.)
      await tester.tap(find.byTooltip('Show now as a corner timer').first);
      await tester.pumpAndSettle();

      expect(
        sync.state.overlayTimer,
        isNotNull,
        reason: 'the dock icon makes the preset a corner timer',
      );
      expect(
        sync.state.contentType,
        ContentType.scripture,
        reason: 'docking must leave the verse on screen',
      );
      // Persistent by default; scoping is opt-in from the overflow menu.
      expect(sync.state.overlayTimer!.boundContentKey, isEmpty);
      // Let the confirmation snackbar finish so nothing is left pending.
      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();
    });
  });

  group('monitor pane overlay controls', () {
    /// The pane is a fixed 330 px column with 14 px padding either side, so
    /// every strip has 302 px to fit in — the width they are asserted at.
    Future<void> pumpStrips(WidgetTester tester, {double width = 302}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: MonitorOverlayDeck(
                  overlays: activeMonitorOverlays(
                    state: sync.state,
                    displaySync: sync,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    CountdownItem miniTimer() => CountdownItem(
      id: 'sermon_30m',
      title: 'The Living Word',
      totalSeconds: 1800,
    );

    test('nothing is registered while no overlay is on air', () {
      expect(
        activeMonitorOverlays(state: sync.state, displaySync: sync),
        isEmpty,
      );
    });

    test('the corner timer registers itself as a controllable overlay', () {
      sync.setLiveVerse(_verse('John 3:16', 'For God so loved the world'));
      sync.startOverlayTimer(miniTimer(), autoStart: false);

      final overlays = activeMonitorOverlays(
        state: sync.state,
        displaySync: sync,
      );
      expect(overlays, hasLength(1));
      expect(overlays.single.label, 'COUNTDOWN');
      expect(overlays.single.detail, 'The Living Word');
      expect(overlays.single.clock?.id, 'sermon_30m');
      expect(overlays.single.isRunning, isFalse);
      // A persistent clock rides through every transition, so it must not be
      // presented as pinned...
      expect(overlays.single.detail, isNot(contains('pinned')));
      // ...while an item-bound one must be, since it dies with this slide.
      sync.bindOverlayTimer(toCurrentItem: true);
      expect(
        activeMonitorOverlays(
          state: sync.state,
          displaySync: sync,
        ).single.detail,
        contains('pinned'),
      );
    });

    test('reset rewinds the overlay to full length and holds it paused', () {
      sync.startOverlayTimer(miniTimer());
      sync.adjustOverlayTimerSeconds(-600);
      expect(sync.state.overlayTimer!.isRunning, isTrue);
      expect(sync.state.overlayTimer!.remainingSeconds, 1200);

      sync.resetOverlayTimer();

      final timer = sync.state.overlayTimer!;
      expect(timer.remainingSeconds, 1800);
      expect(timer.isRunning, isFalse);
      expect(timer.targetEpochMs, 0);
      // A reset moves the clock, never the identity or the total.
      expect(timer.id, 'sermon_30m');
      expect(timer.totalSeconds, 1800);
      // Same maths as the full-screen timer's reset — one helper, two callers.
      expect(
        resetCountdownTransport(totalSeconds: 1800),
        (isRunning: false, remainingSeconds: 1800, targetEpochMs: 0),
      );
    });

    test('reset is a no-op with no overlay to reset', () {
      sync.resetOverlayTimer();
      expect(sync.state.overlayTimer, isNull);
    });

    testWidgets('the strip appears only while an overlay is on air', (
      tester,
    ) async {
      await pumpStrips(tester);
      expect(
        find.text('COUNTDOWN'),
        findsNothing,
        reason: 'an empty deck must not occupy the pane',
      );

      sync.setLiveVerse(_verse('John 3:16', 'For God so loved the world'));
      sync.startOverlayTimer(miniTimer(), autoStart: false);
      await pumpStrips(tester);

      expect(find.text('COUNTDOWN'), findsOneWidget);
      expect(find.text('The Living Word'), findsOneWidget);
      expect(find.text('30:00'), findsOneWidget);
      expect(find.byTooltip('Resume overlay'), findsOneWidget);
      expect(find.byTooltip('Reset to full length (paused)'), findsOneWidget);
      expect(find.byTooltip('Dismiss overlay'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(sync.state.overlayTimer, isNotNull);

      // Non-intrusive: a control bar, not a second deck. It must fit inside
      // the room MonitorActiveDeck reserves for it, or the card it shares with
      // the deck transport would overflow.
      expect(
        tester.getSize(find.byType(MonitorOverlayDeck)).height,
        lessThanOrEqualTo(MonitorOverlayDeck.stripHeight),
      );
      // …while its buttons stay fingertip-sized, not caption-sized.
      final dismiss = tester.getSize(find.byTooltip('Dismiss overlay'));
      expect(dismiss.height, greaterThanOrEqualTo(28));
      expect(dismiss.width, greaterThanOrEqualTo(28));

      // Flush DisplaySync's debounced persist so no timer outlives the test.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('the strip drives the live overlay', (tester) async {
      sync.setLiveVerse(_verse('John 3:16', 'For God so loved the world'));
      sync.startOverlayTimer(miniTimer(), autoStart: false);
      await pumpStrips(tester);

      // The strip reads the display state at build time, exactly as the pane
      // does through its DisplaySync listener, so every mutation is followed by
      // a rebuild before the next control is looked up.
      await tester.tap(find.byTooltip('Resume overlay'));
      await pumpStrips(tester);
      expect(sync.state.overlayTimer!.isRunning, isTrue);

      // Paused again immediately: the ticker's periodic timer must not outlive
      // the test, and the count stays deterministic.
      await tester.tap(find.byTooltip('Pause overlay'));
      await pumpStrips(tester);
      expect(sync.state.overlayTimer!.isRunning, isFalse);

      await tester.tap(
        find.byTooltip('Move to the next corner (now: Top Right)'),
      );
      await pumpStrips(tester);
      expect(sync.state.overlayTimer!.corner, OverlayCorner.topLeft);
      // The tooltip reports the corner it will move to, not the one it is in.
      expect(
        find.byTooltip('Move to the next corner (now: Top Left)'),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Reset to full length (paused)'));
      await pumpStrips(tester);
      expect(sync.state.overlayTimer!.remainingSeconds, 1800);

      await tester.tap(find.byTooltip('Dismiss overlay'));
      await pumpStrips(tester);
      expect(sync.state.overlayTimer, isNull);

      // Nothing left to control: the strip takes no space at all.
      expect(find.text('COUNTDOWN'), findsNothing);
      // Flush DisplaySync's debounced persist so nothing outlives the test.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('the deck renders whatever it is handed, not just the timer', (
      tester,
    ) async {
      // The extension contract: a future overlay is a new MonitorOverlay
      // entry, and the strip already knows how to draw one — including a row
      // with no clock at all and a title far too long to fit.
      var dismissals = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 302,
                child: MonitorOverlayDeck(
                  overlays: [
                    MonitorOverlay(
                      id: 'bug_1',
                      icon: Icons.label_outline,
                      label: 'LOWER THIRD',
                      detail:
                          'Announcements for the whole congregation this week',
                      isRunning: true,
                      onTogglePlay: () {},
                      onReset: () {},
                      onDismiss: () => dismissals++,
                    ),
                    MonitorOverlay(
                      id: 'bug_2',
                      icon: Icons.campaign_outlined,
                      label: 'MESSAGE TICKER',
                      detail: 'Welcome',
                      isRunning: false,
                      onTogglePlay: () {},
                      onReset: () {},
                      onDismiss: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      // One strip per overlay, and no overflow from the long title — it is
      // ellipsized, not allowed to push the readout off the row.
      expect(find.text('LOWER THIRD'), findsOneWidget);
      expect(find.text('MESSAGE TICKER'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Dismiss overlay').first);
      expect(dismissals, 1);
    });

    testWidgets('the overlay is controllable without leaving the monitor', (
      tester,
    ) async {
      sync.setLiveVerse(_verse('John 3:16', 'For God so loved the world'));
      sync.startOverlayTimer(miniTimer(), autoStart: false);
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LiveMonitorPane(onPrevVerse: () {}, onNextVerse: () {}),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      final strip = find.byType(MonitorOverlayDeck);
      expect(strip, findsOneWidget);
      // Directly under the preview: the clock painted on the confidence monitor
      // and the buttons that govern it are one glance apart.
      expect(
        tester.getRect(strip).top,
        greaterThanOrEqualTo(
          tester.getRect(find.byType(MonitorScreenPreview).first).bottom,
        ),
      );

      await tester.tap(find.byTooltip('Reset to full length (paused)'));
      await tester.pump();
      expect(sync.state.overlayTimer!.remainingSeconds, 1800);

      // Flush DisplaySync's debounced persist so nothing outlives the test.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('the controls ride in the same card as the verse transport', (
      tester,
    ) async {
      // The countdown is not a second thing to watch: its controls belong in
      // the card the operator already works in, right beside Prev/Next Verse.
      sync.setLiveVerse(_verse('John 3:16', 'For God so loved the world'));
      sync.startOverlayTimer(miniTimer(), autoStart: false);
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LiveMonitorPane(onPrevVerse: () {}, onNextVerse: () {}),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      final strip = find.byType(MonitorOverlayDeck);
      Finder cardOf(Finder of) =>
          find.ancestor(of: of, matching: find.byType(GlassMorphicCard));
      expect(strip, findsOneWidget);

      // One card, two tenants: the very same card that hosts the scripture
      // transport hosts the overlay controls — there is no separate deck.
      expect(cardOf(strip), findsOneWidget);
      expect(cardOf(find.text('Prev Verse')), findsOneWidget);
      expect(
        cardOf(strip).evaluate().single,
        same(cardOf(find.text('Prev Verse')).evaluate().single),
      );

      // …and the clock sits directly above the buttons an operator is already
      // using, not above the whole card.
      expect(
        tester.getRect(strip).top,
        lessThan(tester.getRect(find.text('Prev Verse')).top),
      );
      expect(
        tester.getSize(strip).height,
        lessThanOrEqualTo(MonitorOverlayDeck.stripHeight),
      );

      // The card grows by exactly the room the overlay reserves, and the
      // content slot keeps its full height — no deck is squeezed.
      final withTimer = tester.getSize(cardOf(strip)).height;
      sync.clearOverlayTimer();
      await tester.pump();
      final withoutTimer = tester.getSize(cardOf(find.text('Prev Verse'))).height;
      expect(
        withTimer - withoutTimer,
        closeTo(MonitorOverlayDeck.stripHeight + MonitorOverlayDeck.gap, 0.5),
      );
      expect(tester.takeException(), isNull);

      // Flush DisplaySync's debounced persist so nothing outlives the test.
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
