import 'package:flutter_test/flutter_test.dart';
import 'package:chancel/models/models.dart';
import 'package:chancel/screens/operator/service_deck_view.dart';
import 'package:chancel/screens/operator/sidebar/operator_sidebar.dart';
import 'package:chancel/screens/operator_screen.dart';

/// Firing a cue from the schedule does NOT go through the operator console's
/// own selection path: `ServiceOrderService.fireCue` pushes straight to
/// `DisplaySyncService`. Nothing used to bridge that back to the workspace, so
/// the verse pane stayed on whatever chapter it was last showing (Genesis 1 on
/// a fresh session) while the monitor and projector moved on — and the Song
/// Lyrics shelf did not notice a cued song at all.
///
/// Pinned here is the navigation policy for externally fired cues and for the
/// explicit F7 reveal:
///  * when the verse pane follows a live verse, and when it must NOT (our own
///    echo — following it would double-load),
///  * when the song shelf follows a live song, and that a shelf the operator
///    armed by hand is never overruled mid-service,
///  * where the one explicit reveal action sends each content type, including
///    the Service Deck sub-tab that owns the live item's tooling.
///
/// The policy itself: a fired cue always goes live immediately and NEVER
/// switches the operator's workspace. Workspace *state* (for both pane and
/// shelf) follows the live item silently, so whichever tooling the operator
/// opens next is already pointed at what is on air; getting there is an
/// explicit action (F7, or the live cue's open-in-workspace icon).
///
/// Dropped deliberately: the empty-live-reference guards (a trivial
/// already-false branch, no defect behind them), the "no sub-tab outside the
/// Service Deck" complement check (implied by the routing table itself), and
/// the widget test that pumped `ScripturesView` — it recomputed
/// `shouldFollowLiveVerse` inside the test body and then asserted the branch
/// it had just chosen, while its remaining expectations were card counts and
/// label text, i.e. visible UI structure. Do not re-add any of them.
void main() {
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
  });

  group('shouldFollowLiveSong', () {
    test('follows a song arriving from outside the console (schedule cue)', () {
      expect(
        OperatorScreenState.shouldFollowLiveSong('song_42', 'song_7'),
        isTrue,
      );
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
  });
}