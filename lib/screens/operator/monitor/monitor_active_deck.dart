import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/alert_editor_modal.dart';
import '../../../widgets/glass_widgets.dart';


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

    return Container(
      height: 116,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surface.withAlpha(context.isDark ? 90 : 130),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colors.primary.withAlpha(context.isDark ? 50 : 35),
        ),
      ),
      child: _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    // 1. Alert Active & Live
    if (state.activeAlert != null &&
        (state.isLive || state.activeAlert!.isLive)) {
      return _buildAlertDeck(context, state.activeAlert!);
    }

    // 2. Video Active
    if (state.contentType == ContentType.video &&
        state.activeVideoPath.isNotEmpty) {
      return _buildVideoDeck(context);
    }

    // 3. Scripture Active
    if (state.contentType == ContentType.scripture &&
        state.activeScripture != null) {
      return _buildScriptureDeck(context);
    }

    // 4. Song Active
    if (state.contentType == ContentType.song &&
        state.activeSongSlide != null) {
      return _buildSongDeck(context);
    }

    // 5. Countdown Active
    if (state.contentType == ContentType.countdown &&
        state.activeCountdown != null) {
      return _buildCountdownDeck(context);
    }

    // 6. Standby / Photo / Logo / Idle
    return _buildStandbyDeck(context);
  }

  // ── 1. Video Transport ───────────────────────────────────────────────────
  Widget _buildVideoDeck(BuildContext context) {
    final colors = context.colors;
    final posMs = state.videoPositionMs;
    final durMs = state.videoDurationMs;
    final progress = durMs > 0 ? (posMs / durMs).clamp(0.0, 1.0) : 0.0;

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header: Label + Duration
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _DeckSectionHeader(
              icon: Icons.videocam,
              label: 'VIDEO CONTROLS',
              color: colors.primary,
            ),
            Text(
              '${formatDurationMs(posMs)} / ${formatDurationMs(durMs)}',
              style: GoogleFonts.firaCode(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
              ),
            ),
          ],
        ),

        // Interactive Scrubber Bar
        SliderTheme(
          data: SliderThemeData(
            trackHeight: 3.0,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.0),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 8),
            activeTrackColor: colors.primary,
            inactiveTrackColor: colors.border.withAlpha(70),
            thumbColor: colors.primary,
            overlayColor: colors.primary.withAlpha(40),
          ),
          child: Slider(
            value: progress,
            onChanged: durMs > 0
                ? (val) {
                    final targetMs = (val * durMs).round();
                    displaySync.seekVideo(Duration(milliseconds: targetMs));
                  }
                : null,
          ),
        ),

        // Action Buttons
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            IconButton(
              icon: const Icon(Icons.replay),
              iconSize: 14,
              tooltip: 'Restart',
              color: colors.textSecondary,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
              onPressed: displaySync.restartVideo,
            ),
            IconButton(
              icon: const Icon(Icons.replay_5),
              iconSize: 14,
              tooltip: 'Seek -5s (Left Arrow)',
              color: colors.textSecondary,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
              onPressed: () {
                final target = (posMs - 5000).clamp(
                  0,
                  durMs > 0 ? durMs : 9999999,
                );
                displaySync.seekVideo(Duration(milliseconds: target));
              },
            ),
            GestureDetector(
              onTap: displaySync.toggleVideoPlay,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                  boxShadow: state.isVideoPlaying
                      ? [
                          BoxShadow(
                            color: colors.primary.withAlpha(120),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Icon(
                  state.isVideoPlaying ? Icons.pause : Icons.play_arrow,
                  size: 15,
                  color: Colors.black,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.forward_5),
              iconSize: 14,
              tooltip: 'Seek +5s (Right Arrow)',
              color: colors.textSecondary,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
              onPressed: () {
                final target = (posMs + 5000).clamp(
                  0,
                  durMs > 0 ? durMs : 9999999,
                );
                displaySync.seekVideo(Duration(milliseconds: target));
              },
            ),
            IconButton(
              icon: Icon(
                state.isVideoLooping ? Icons.repeat_one : Icons.repeat,
              ),
              iconSize: 14,
              tooltip: state.isVideoLooping ? 'Loop: ON' : 'Loop: OFF',
              color: state.isVideoLooping ? colors.primary : colors.textMuted,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
              onPressed: displaySync.toggleVideoLoop,
            ),
            IconButton(
              icon: Icon(
                state.isVideoMuted ? Icons.volume_off : Icons.volume_up,
              ),
              iconSize: 14,
              tooltip: state.isVideoMuted ? 'Unmute' : 'Mute',
              color: state.isVideoMuted
                  ? colors.roseDanger
                  : colors.textSecondary,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
              onPressed: displaySync.toggleVideoMute,
            ),
            IconButton(
              icon: const Icon(Icons.stop),
              iconSize: 14,
              tooltip: 'Stop & Take off air',
              color: colors.roseDanger,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
              onPressed: displaySync.stopVideo,
            ),
          ],
        ),
      ],
    );
  }

  // ── 2. Scripture Transport ───────────────────────────────────────────────
  Widget _buildScriptureDeck(BuildContext context) {
    final colors = context.colors;
    final verse = state.activeScripture!;

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _DeckSectionHeader(
              icon: Icons.menu_book,
              label: 'SCRIPTURE CUE',
              color: colors.primary,
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: colors.primary.withAlpha(25),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: colors.primary.withAlpha(80)),
              ),
              child: Text(
                verse.reference,
                style: GoogleFonts.outfit(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: colors.primary,
                ),
              ),
            ),
          ],
        ),

        // Verse preview snippet
        Text(
          verse.text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.outfit(
            fontSize: 10,
            color: colors.textMuted,
            fontStyle: FontStyle.italic,
          ),
        ),

        // Stepper Buttons
        Row(
          children: [
            Expanded(
              child: GlassButton(
                icon: const Icon(Icons.arrow_back, size: 13),
                label: 'Prev Verse (◄)',
                padding: const EdgeInsets.symmetric(vertical: 6),
                fontSize: 10,
                onPressed: onPrevVerse,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: GlassButton(
                icon: const Icon(Icons.arrow_forward, size: 13),
                label: 'Next Verse (►)',
                padding: const EdgeInsets.symmetric(vertical: 6),
                fontSize: 10,
                isPrimary: true,
                onPressed: onNextVerse,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── 3. Song Transport ────────────────────────────────────────────────────
  Widget _buildSongDeck(BuildContext context) {
    final colors = context.colors;
    final song = state.activeSongSlide!;

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _DeckSectionHeader(
              icon: Icons.music_note,
              label: 'SONG LYRICS',
              color: colors.goldPrimary,
            ),
            Flexible(
              child: Text(
                song.songTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.outfit(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: colors.goldPrimary,
                ),
              ),
            ),
          ],
        ),
        Text(
          song.lines.join(' '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.outfit(
            fontSize: 10,
            color: colors.textMuted,
            fontStyle: FontStyle.italic,
          ),
        ),
        Row(
          children: [
            Expanded(
              child: GlassButton(
                icon: const Icon(Icons.arrow_back, size: 13),
                label: 'Prev Slide',
                padding: const EdgeInsets.symmetric(vertical: 6),
                fontSize: 10,
                onPressed: displaySync.prevSongSlide,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                '${song.slideIndex + 1}/${song.totalSlides}',
                style: GoogleFonts.firaCode(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: colors.goldPrimary,
                ),
              ),
            ),
            Expanded(
              child: GlassButton(
                icon: const Icon(Icons.arrow_forward, size: 13),
                label: 'Next Slide',
                padding: const EdgeInsets.symmetric(vertical: 6),
                fontSize: 10,
                isPrimary: true,
                onPressed: displaySync.nextSongSlide,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── 4. Countdown Transport ───────────────────────────────────────────────
  Widget _buildCountdownDeck(BuildContext context) {
    final colors = context.colors;
    final cd = state.activeCountdown!;
    final remSec = cd.calculateRemainingSeconds();
    final minutes = (remSec ~/ 60).toString().padLeft(2, '0');
    final seconds = (remSec % 60).toString().padLeft(2, '0');

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _DeckSectionHeader(
              icon: Icons.timer,
              label: 'COUNTDOWN TIMER',
              color: Colors.orange,
            ),
            Text(
              '$minutes:$seconds',
              style: GoogleFonts.firaCode(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.orange,
              ),
            ),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            IconButton(
              icon: Icon(cd.isRunning ? Icons.pause : Icons.play_arrow),
              iconSize: 16,
              tooltip: cd.isRunning ? 'Pause' : 'Start',
              color: Colors.orange,
              onPressed: displaySync.toggleCountdownPlay,
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              iconSize: 16,
              tooltip: 'Reset',
              color: colors.textSecondary,
              onPressed: displaySync.resetCountdown,
            ),
            IconButton(
              icon: const Icon(Icons.remove),
              iconSize: 16,
              tooltip: '-1 min',
              color: colors.textSecondary,
              onPressed: () => displaySync.adjustCountdownSeconds(-60),
            ),
            IconButton(
              icon: const Icon(Icons.add),
              iconSize: 16,
              tooltip: '+1 min',
              color: colors.textSecondary,
              onPressed: () => displaySync.adjustCountdownSeconds(60),
            ),
          ],
        ),
      ],
    );
  }

  // ── 0. Active Alert Controls ─────────────────────────────────────────────
  Widget _buildAlertDeck(BuildContext context, AlertItem alert) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header: Badge + Speed/Loop Indicators
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.goldPrimary,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 5,
                        height: 5,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'ALERT LIVE',
                        style: GoogleFonts.outfit(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w900,
                          color: Colors.black,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  alert.category.toUpperCase(),
                  style: GoogleFonts.outfit(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: colors.primary,
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surface.withAlpha(isDark ? 100 : 150),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: colors.border.withAlpha(isDark ? 40 : 25),
                    ),
                  ),
                  child: Text(
                    alert.speed.toUpperCase(),
                    style: GoogleFonts.outfit(
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surface.withAlpha(isDark ? 100 : 150),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: colors.border.withAlpha(isDark ? 40 : 25),
                    ),
                  ),
                  child: Text(
                    alert.loopCount == 0 ? '∞ LOOP' : '${alert.loopCount}X',
                    style: GoogleFonts.outfit(
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),

        // Live text preview snippet
        Text(
          alert.text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.outfit(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: colors.textPrimary,
          ),
        ),

        // Action Transport Buttons
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Edit Alert button
            GestureDetector(
              onTap: () {
                AlertEditorModal.show(
                  context,
                  initial: alert,
                  onSaveAndBroadcast: (updated) {
                    displaySync.setLiveAlert(updated);
                  },
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: colors.primary.withAlpha(30),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: colors.primary.withAlpha(90),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.edit_outlined,
                      size: 11,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Edit Alert',
                      style: GoogleFonts.outfit(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: colors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Dismiss button
            GestureDetector(
              onTap: displaySync.dismissAlert,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: colors.roseDanger.withAlpha(35),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: colors.roseDanger.withAlpha(120),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.stop_circle_outlined,
                      size: 11,
                      color: colors.roseDanger,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Dismiss',
                      style: GoogleFonts.outfit(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: colors.roseDanger,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── 5. Standby / Ready Status ────────────────────────────────────────────
  Widget _buildStandbyDeck(BuildContext context) {
    final colors = context.colors;

    // Data-driven: each state maps title + subtitle + icon + iconColor.
    final isLogo = state.contentType == ContentType.logo;
    final isPhoto = state.contentType == ContentType.photo;

    final String title;
    final String subtitle;
    final IconData icon;
    final Color iconColor;

    if (isLogo) {
      title = 'CHURCH LOGO LIVE';
      subtitle = 'Branding overlay broadcasting';
      icon = Icons.church;
      iconColor = colors.goldPrimary;
    } else if (isPhoto) {
      title = 'PHOTO DISPLAY LIVE';
      subtitle = state.activePhotoPath.split(r'[\/]').last;
      icon = Icons.image;
      iconColor = colors.primary;
    } else {
      title = 'LIVE FEED READY';
      subtitle = 'Standby for cue or presentation';
      icon = Icons.sensors;
      iconColor = colors.emeraldLive;
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: iconColor),
            const SizedBox(width: 6),
            Text(
              title,
              style: GoogleFonts.outfit(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
                color: iconColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.outfit(fontSize: 10, color: colors.textMuted),
        ),
      ],
    );
  }
}

/// Compact deck-section header: small icon + uppercase label in a single Row.
/// Used inside [MonitorActiveDeck] to title each content-type transport panel.
class _DeckSectionHeader extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _DeckSectionHeader({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 5),
        Text(
          label,
          style: GoogleFonts.outfit(
            fontSize: 9,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
            color: context.colors.textSecondary,
          ),
        ),
      ],
    );
  }
}
