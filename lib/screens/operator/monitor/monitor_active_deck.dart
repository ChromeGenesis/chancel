import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/theme_service.dart';
import 'monitor_alert_deck.dart';
import 'monitor_countdown_deck.dart';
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

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    // Fixed height for every deck: the splash deck fits its style/amount
    // controls plus template steppers into the same single control row.
    return SizedBox(
      width: double.infinity,
      height: 116,
      child: GlassMorphicCard(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        borderRadius: 12,
        backgroundColor: colors.surface.withAlpha(context.isDark ? 90 : 130),
        borderColor: colors.primary.withAlpha(context.isDark ? 50 : 35),
        child: _buildContent(context),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    // 1. Alert Active & Live
    if (state.activeAlert != null &&
        (state.isLive || state.activeAlert!.isLive)) {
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
