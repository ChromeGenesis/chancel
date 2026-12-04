import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:chancel/models/models.dart';
import 'package:chancel/screens/operator/media/countdown_preset_card.dart';
import 'package:chancel/screens/operator/media/media_countdowns_deck.dart';
import 'package:chancel/screens/operator/monitor/monitor_overlay_deck.dart';
import 'package:chancel/screens/tv/tv_overlay_timer.dart';
import 'package:chancel/services/countdown_templates.dart';
import 'package:chancel/services/display_sync.dart';
import 'package:chancel/services/service_order_service.dart';

/// Coverage for the countdown overlay that runs *alongside* live content.
///
/// What is pinned here is the behaviour that can actually break the product:
///  1. SCOPE — a persistent timer rides through arbitrary content transitions,
///     while an item-bound one rides through a re-push of its own item and dies
///     with the item the moment that item leaves the air;
///  2. TRANSPORT — pause/resume and reset arithmetic, and docking a countdown
///     onto the overlay never restarts or un-pauses the clock the congregation
///     was already watching;
///  3. SERIALIZATION — the overlay rides in the state payload per content type
///     and decodes back out; and
///  4. TICKERS — the 1 Hz widget ticker is cancelled on pause/finish, because a
///     leaked periodic timer on the projector machine is a real battery cost.
///
/// UI-structure assertions (grid does not move, footer is a control bar, deck
/// offers no delivery selector, card fits a 800 px column, overlay strip rides
/// in the same card as the verse transport) were dropped deliberately: they are
/// re-screenshots of a cosmetic layout, break on any redesign, and catch no
/// defect. Do not re-add them.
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
    // DisplaySyncService writes state on a debounce during tests; without a
    // mock the late write hits the real platform channel after the test ends.
    SharedPreferences.setMockInitialValues({});
    final dir = Directory.systemTemp.createTempSync('chancel_overlay_test');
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
  });

  group('operator deck wiring', () {
    /// The countdown deck is the overlay's control surface.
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
  });

  group('monitor pane overlay controls', () {
    /// The pane is a fixed 330 px column with 14 px padding either side, so
    /// every strip has 302 px to fit in — the width it is asserted at.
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
  });
}
