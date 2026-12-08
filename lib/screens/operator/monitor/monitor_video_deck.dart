import 'package:flutter/material.dart';

import '../../../../models/models.dart';
import '../../../../services/display_sync.dart';
import '../../../../services/theme_service.dart';
import '../../../../widgets/glass_widgets.dart';

/// Active video playback controls deck for the operator monitor.
class MonitorVideoDeck extends StatefulWidget {
  final DisplaySyncService displaySync;
  final DisplayState state;

  const MonitorVideoDeck({
    super.key,
    required this.displaySync,
    required this.state,
  });

  @override
  State<MonitorVideoDeck> createState() => _MonitorVideoDeckState();
}

class _MonitorVideoDeckState extends State<MonitorVideoDeck> {
  /// Scrubber position while the user is dragging, as a 0..1 fraction.
  /// While set, the slider renders from this local value and the 4 Hz
  /// progress reports are ignored — otherwise every pointer tick would
  /// commit full display state and broadcast JSON over IPC.
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final displaySync = widget.displaySync;
    final state = widget.state;
    final playing = state.isVideoPlaying;

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header: Label + Duration
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.videocam, size: 13, color: colors.primary),
                const SizedBox(width: 5),
                const SectionLabel(
                  'VIDEO CONTROLS',
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ],
            ),
            // Position/duration move at 4 Hz — listen to the progress
            // notifier instead of rebuilding the whole monitor state tree.
            ValueListenableBuilder<VideoProgress>(
              valueListenable: displaySync.videoProgress,
              builder: (context, vp, _) => Text(
                '${formatDurationMs(vp.positionMs)} / ${formatDurationMs(vp.durationMs)}',
                style: FiraCodeStyle.get(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ],
        ),

        // Interactive Scrubber Bar
        ValueListenableBuilder<VideoProgress>(
          valueListenable: displaySync.videoProgress,
          builder: (context, vp, _) {
            final durMs = vp.durationMs;
            final progress =
                _dragValue ??
                (durMs > 0 ? (vp.positionMs / durMs).clamp(0.0, 1.0) : 0.0);
            return SliderTheme(
              data: SliderThemeData(
                trackHeight: 3.0,
                thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 5.0,
                ),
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
                        setState(() => _dragValue = val);
                        // Reflect the drag locally only; the projector keeps
                        // playing until the drag settles.
                        displaySync.videoProgress.value = VideoProgress(
                          positionMs: (val * durMs).round(),
                          durationMs: durMs,
                          isPlaying: vp.isPlaying,
                        );
                      }
                    : null,
                onChangeEnd: durMs > 0
                    ? (val) {
                        _dragValue = null;
                        displaySync.seekVideo(
                          Duration(milliseconds: (val * durMs).round()),
                        );
                      }
                    : null,
              ),
            );
          },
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
                final vp = displaySync.videoProgress.value;
                final target = (vp.positionMs - 5000).clamp(
                  0,
                  vp.durationMs > 0 ? vp.durationMs : 9999999,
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
                  boxShadow: playing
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
                  playing ? Icons.pause : Icons.play_arrow,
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
                final vp = displaySync.videoProgress.value;
                final target = (vp.positionMs + 5000).clamp(
                  0,
                  vp.durationMs > 0 ? vp.durationMs : 9999999,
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
}
