import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/theme_service.dart';
import 'monitor_alert_deck.dart';
import 'monitor_countdown_deck.dart';
import 'monitor_overlay_deck.dart';
import 'monitor_scripture_deck.dart';
import 'monitor_song_deck.dart';
import 'monitor_splash_deck.dart';
import 'monitor_standby_deck.dart';
import 'monitor_video_deck.dart';

import '../../../widgets/glass_widgets.dart';

/// Active presentation monitor transport deck displaying controls and cues
/// based on the current broadcasting / armed content type.
class MonitorActiveDeck extends StatelessWidget {
  final DisplaySyncService displaySync;
  final DisplayState state;
  final VoidCallback onPrevVerse;
  final VoidCallback onNextVerse;

  const MonitorActiveDeck({
    super.key,
    required this.displaySync,
    required this.state,
    required this.onPrevVerse,
    required this.onNextVerse,
  });

  /// Fixed height of the content slot shared by every deck: the splash deck
  /// fits its style/amount controls plus template steppers into the same
  /// single control row, so switching content never moves the controls the
  /// operator is reaching for.
  static const double contentHeight = 116.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    // Overlays are not content, but they are transported from here anyway:
    // a corner countdown rides in the SAME card as the verse/slide deck rather
    // than in a strip of its own. The operator's clock, the buttons that
    // govern it and the transport they drive from are one block, and nothing
    // has to be hunted for while a service is running.
    final overlays = activeMonitorOverlays(
      state: state,
      displaySync: displaySync,
    );

    return SizedBox(
      width: double.infinity,
      // The card grows by exactly the room the overlay controls reserve, so the
      // content slot keeps its full height and no deck has to reflow — the
      // card's height is fixed per overlay count, never elastic.
      height: MonitorOverlayDeck.heightWith(
        count: overlays.length,
        baseHeight: contentHeight,
      ),
      child: GlassMorphicCard(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        borderRadius: 12,
        backgroundColor: colors.surface.withAlpha(context.isDark ? 90 : 130),
        borderColor: colors.primary.withAlpha(context.isDark ? 50 : 35),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (overlays.isNotEmpty) ...[
              MonitorOverlayDeck(overlays: overlays),
              const SizedBox(height: MonitorOverlayDeck.gap),
            ],
            Expanded(child: _buildContent(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    // 1. Alert Active & Live
    if (state.isAlertOnAir) {
      return MonitorAlertDeck(
        displaySync: displaySync,
        alert: state.activeAlert!,
      );
    }

    // 2. Video Active
    if (state.contentType == ContentType.video &&
        state.activeVideoPath.isNotEmpty) {
      return MonitorVideoDeck(
        displaySync: displaySync,
        state: state,
      );
    }

    // 3. Scripture Active
    if (state.contentType == ContentType.scripture &&
        state.activeScripture != null) {
      return MonitorScriptureDeck(
        state: state,
        onPrevVerse: onPrevVerse,
        onNextVerse: onNextVerse,
      );
    }

    // 4. Song Active
    if (state.contentType == ContentType.song &&
        state.activeSongSlide != null) {
      return MonitorSongDeck(
        displaySync: displaySync,
        state: state,
      );
    }

    // 5. Countdown Active
    if (state.contentType == ContentType.countdown &&
        state.activeCountdown != null) {
      return MonitorCountdownDeck(
        displaySync: displaySync,
        state: state,
      );
    }

    // 6. Splash Active
    if (state.contentType == ContentType.splash) {
      return MonitorSplashDeck(
        displaySync: displaySync,
        state: state,
      );
    }

    // 7. Standby / Photo / Idle
    return MonitorStandbyDeck(state: state);
  }
}
