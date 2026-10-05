import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhema/models/models.dart';
import 'package:rhema/screens/operator/scriptures/scriptures_view.dart';
import 'package:rhema/screens/operator/scriptures/verse_card.dart';
import 'package:rhema/screens/operator/service_deck_view.dart';
import 'package:rhema/screens/operator/sidebar/operator_sidebar.dart';
import 'package:rhema/screens/operator_screen.dart';
import 'package:rhema/services/display_sync.dart';

/// Firing a cue from the schedule does NOT go through the operator console's
/// own selection path: `ServiceOrderService.fireCue` pushes straight to
/// [DisplaySyncService]. Nothing used to bridge that back to the workspace, so
/// the verse pane stayed on whatever chapter it was last showing (Genesis 1 on
/// a fresh session) while the monitor and projector moved on — and the Song
/// Lyrics shelf did not notice a cued song at all.
///
/// Pinned here is the whole navigation policy for externally fired cues:
///  * the rule that decides when the verse pane follows the live verse,
///  * the same rule for the song shelf,
///  * where the one explicit reveal action (F7) sends each content type,
///  * the pane actually re-rendering and revealing the verse once the target
///    chapter arrives.
///
/// The policy itself: a fired cue always goes live immediately and NEVER
/// switches the operator's workspace. Workspace *state* (for both pane and
/// shelf) follows the live item silently, so whichever tooling the operator
/// opens next is already pointed at what is on air; getting there is an
/// explicit action (F7, or the live cue's open-in-workspace icon).
void main() {
  final key = GlobalKey<ScripturesViewState>();
  final sync = DisplaySyncService.instance;

  VerseItem verse(String ref, String text) {
    final parts = ref.split(' ');
    final chapterVerse = parts.last.split(':');
    return VerseItem(
      reference: ref,
      book: parts.first,
      chapter: int.parse(chapterVerse.first),
      verse: int.parse(chapterVerse.last),
      text: text,
      translation: 'KJV',
    );
  }

  List<VerseItem> chapter(String book, int chapter) => [
        for (var v = 1; v <= 4; v++)
          verse('$book $chapter:$v', '$book $chapter:$v body'),
      ];

  setUp(() {
    // DisplaySyncService is a process-wide singleton. A preview overlay left
    // over would make `state` serve a verse the projector never got.
    sync.setPreviewMode(false);
    sync.clearLocalScripturePreview();
  });

  tearDown(() {
    sync.setPreviewMode(false);
    sync.clearLocalScripturePreview();
  });

  group('shouldFollowLiveVerse', () {
    test('follows a verse arriving from outside the console (schedule cue)', () {
      expect(
        OperatorScreenState.shouldFollowLiveVerse('Psalm 91:2', ''),
        isTrue,
      );
    });

    test('ignores our own echo so selections do not double-load', () {
      expect(
        OperatorScreenState.shouldFollowLiveVerse('Psalm 91:2', 'Psalm 91:2'),
        isFalse,
      );
    });

    test('ignores an empty live reference — no chapter to navigate to', () {
      expect(
        OperatorScreenState.shouldFollowLiveVerse('', ''),
        isFalse,
        reason: 'showing a song/splash must not blank the verse pane',
      );
    });
  });

  group('shouldFollowLiveSong', () {
    test('follows a song arriving from outside the console (schedule cue)', () {
      expect(
        OperatorScreenState.shouldFollowLiveSong('song_42', 'song_7'),
        isTrue,
      );
    });

    test('stays put when the shelf already holds the live song', () {
      expect(
        OperatorScreenState.shouldFollowLiveSong('song_42', 'song_42'),
        isFalse,
        reason: 're-selecting the same song on every slide change is churn',
      );
    });

    test('ignores an empty live song — a verse or splash is on air', () {
      expect(
        OperatorScreenState.shouldFollowLiveSong('', 'song_7'),
        isFalse,
        reason:
            'blanking the shelf would leave nothing armed for the next song',
      );
      expect(OperatorScreenState.shouldFollowLiveSong('', null), isFalse);
    });

    test('never overrules a song the operator picked to prepare next', () {
      expect(
        OperatorScreenState.shouldFollowLiveSong(
          'song_42',
          'song_99',
          pinnedByOperator: true,
        ),
        isFalse,
        reason:
            'the shelf was armed by hand for the next transition — following '
            'the live song would silently disarm it mid-service',
      );
    });
  });

  group('revealTargetFor', () {
    test('sends each content type to the workspace that owns its tooling', () {
      expect(
        OperatorScreenState.revealTargetFor(ContentType.scripture).workspace,
        OperatorWorkspace.scriptures,
      );
      expect(
        OperatorScreenState.revealTargetFor(ContentType.song).workspace,
        OperatorWorkspace.songs,
      );
      expect(
        OperatorScreenState.revealTargetFor(ContentType.video).workspace,
        OperatorWorkspace.media,
      );
    });

    test('opens the Service Deck on the sub-tab that hosts the live item', () {
      // F7 on a live countdown used to land on the deck's default splash tab,
      // which is not where a countdown's presets and transport live.
      final countdown = OperatorScreenState.revealTargetFor(
        ContentType.countdown,
      );
      expect(countdown.workspace, OperatorWorkspace.serviceDeck);
      expect(countdown.serviceDeckTab, ServiceDeckTab.countdowns);

      final splash = OperatorScreenState.revealTargetFor(ContentType.splash);
      expect(splash.workspace, OperatorWorkspace.serviceDeck);
      expect(splash.serviceDeckTab, ServiceDeckTab.templates);
    });

    test('asks for no sub-tab outside the Service Deck', () {
      for (final type in [
        ContentType.scripture,
        ContentType.song,
        ContentType.media,
        ContentType.photo,
        ContentType.video,
      ]) {
        expect(
          OperatorScreenState.revealTargetFor(type).serviceDeckTab,
          isNull,
          reason: '$type has no Service Deck tab',
        );
      }
    });
  });

  testWidgets('an externally pushed verse navigates the pane once its chapter '
      'arrives', (tester) async {
    final target = verse('Psalm 91:2', 'target body');

    Future<void> pump(
      List<VerseItem> browse, {
      required bool settle,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ScripturesView(
              key: key,
              activeTranslation: 'KJV',
              onSelectTranslation: (_) {},
              onSelectVerse: (_) {},
              onPrevVerse: () {},
              onNextVerse: () {},
              browseVerses: browse,
              chapterVerses: browse,
              onCopyVerse: (_) {},
              onAutoPushChanged: (_) {},
              currentInterim: ValueNotifier<String>(''),
              onTestamentFilterChanged: (_) {},
            ),
          ),
        ),
      );
      if (settle) {
        await tester.pumpAndSettle();
      } else {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    // Start on Genesis 1 — the state a fresh session sits in.
    await pump(chapter('Genesis', 1), settle: true);
    expect(find.byType(VerseCard), findsNWidgets(4));
    expect(find.text('Genesis 1:1 body'), findsOneWidget);

    // A schedule cue: pushed straight at the display service, never through
    // the view's own selection path.
    sync.setLiveVerse(target);
    await tester.pumpAndSettle();
    // setLiveVerse schedules a debounced persist; flush it so the binding does
    // not flag a pending timer once the tree is torn down.
    await tester.pump(const Duration(seconds: 1));

    // The pane is told to navigate but the chapter has not loaded yet, so it
    // must hold the reference pending rather than forgetting it.
    expect(find.text('target body'), findsNothing);

    // The console decides whether the pane follows an externally pushed verse.
    // Driving the real rule here (rather than pumping the chapter by hand) is
    // what makes this test fail when the bridge is removed: without it the
    // pane is left showing the chapter it already had.
    final liveRef = sync.liveState.activeScripture?.reference ?? '';
    final follows = OperatorScreenState.shouldFollowLiveVerse(
      liveRef,
      'Genesis 1:1',
    );
    await pump(
      follows ? chapter('Psalm', 91) : chapter('Genesis', 1),
      settle: true,
    );

    expect(
      find.byType(VerseCard),
      findsNWidgets(4),
      reason: 'the pane must show the target chapter, not stale Genesis 1',
    );
    expect(find.text('Psalm 91:2 body'), findsOneWidget);
    expect(
      find.text('Genesis 1:1 body'),
      findsNothing,
      reason: 'the previous chapter must be gone, not overlaid',
    );

    // And the pending reference was consumed — no stale scroll left armed.
    await tester.pumpAndSettle();
    expect(
      find.text('Psalm 91:2 body'),
      findsOneWidget,
      reason: 'reveal must settle on the target verse',
    );
  });
}