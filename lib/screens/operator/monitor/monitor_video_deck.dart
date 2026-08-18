import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/theme_service.dart';

class MonitorVideoDeck extends StatelessWidget {
  final DisplaySyncService displaySync;
  final DisplayState state;

  const MonitorVideoDeck({
    super.key,
    required this.displaySync,
    required this.state,
  });

  String _formatDuration(int ms) {
    if (ms <= 0) return '00:00';
    final d = Duration(milliseconds: ms);
    final min = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final sec = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (d.inHours > 0) {
      return '${d.inHours}:$min:$sec';
    }
    return '$min:$sec';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final posMs = state.videoPositionMs;
    final durMs = state.videoDurationMs;
    final progress = durMs > 0 ? (posMs / durMs).clamp(0.0, 1.0) : 0.0;

    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surface.withAlpha(context.isDark ? 90 : 130),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colors.primary.withAlpha(context.isDark ? 50 : 35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Label + Duration
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.videocam, size: 13, color: colors.primary),
                  const SizedBox(width: 4),
                  Text(
                    'VIDEO CONTROLS',
                    style: GoogleFonts.outfit(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
              Text(
                '${_formatDuration(posMs)} / ${_formatDuration(durMs)}',
                style: GoogleFonts.firaCode(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),

          // Interactive Scrubber Bar
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 3.5,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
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

          // Action Buttons: Restart, Seek -5, Play/Pause, Seek +5, Loop, Mute, Stop
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                icon: const Icon(Icons.replay),
                iconSize: 15,
                tooltip: 'Restart (R)',
                color: colors.textSecondary,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: displaySync.restartVideo,
              ),
              IconButton(
                icon: const Icon(Icons.replay_5),
                iconSize: 15,
                tooltip: 'Seek -5s (Left Arrow)',
                color: colors.textSecondary,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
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
                  padding: const EdgeInsets.all(7),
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
                        : [],
                  ),
                  child: Icon(
                    state.isVideoPlaying ? Icons.pause : Icons.play_arrow,
                    size: 16,
                    color: Colors.black,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.forward_5),
                iconSize: 15,
                tooltip: 'Seek +5s (Right Arrow)',
                color: colors.textSecondary,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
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
                iconSize: 15,
                tooltip: state.isVideoLooping ? 'Loop: ON' : 'Loop: OFF',
                color: state.isVideoLooping ? colors.primary : colors.textMuted,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: displaySync.toggleVideoLoop,
              ),
              IconButton(
                icon: Icon(
                  state.isVideoMuted ? Icons.volume_off : Icons.volume_up,
                ),
                iconSize: 15,
                tooltip: state.isVideoMuted ? 'Unmute' : 'Mute',
                color: state.isVideoMuted
                    ? colors.roseDanger
                    : colors.textSecondary,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: displaySync.toggleVideoMute,
              ),
              IconButton(
                icon: const Icon(Icons.stop),
                iconSize: 15,
                tooltip: 'Stop & Take off air',
                color: colors.roseDanger,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: displaySync.stopVideo,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
