import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../services/display_sync.dart';
import '../../../services/theme_service.dart';

/// Grid of recently-played videos with live scrubber & playback controls.
class MediaVideosGrid extends StatefulWidget {
  const MediaVideosGrid({super.key});

  @override
  State<MediaVideosGrid> createState() => _MediaVideosGridState();
}

class _MediaVideosGridState extends State<MediaVideosGrid> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  final List<String> _recentVideos = [];

  @override
  void initState() {
    super.initState();
    _displaySync.addListener(_onStateChanged);
    if (_displaySync.state.activeVideoPath.isNotEmpty) {
      _recentVideos.add(_displaySync.state.activeVideoPath);
    }
  }

  @override
  void dispose() {
    _displaySync.removeListener(_onStateChanged);
    super.dispose();
  }

  void _onStateChanged() {
    final path = _displaySync.state.activeVideoPath;
    if (path.isNotEmpty && !_recentVideos.contains(path)) {
      setState(() => _recentVideos.insert(0, path));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final currentVideo = _displaySync.state.activeVideoPath;

    if (_recentVideos.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.videocam_outlined,
              size: 48,
              color: colors.textSecondary.withAlpha(80),
            ),
            const SizedBox(height: 12),
            Text(
              'No videos yet',
              style: GoogleFonts.outfit(
                fontSize: 14,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Click "Pick Video" above to choose one',
              style: GoogleFonts.outfit(
                fontSize: 12,
                color: colors.textSecondary.withAlpha(150),
              ),
            ),
          ],
        ),
      );
    }

    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.5,
      ),
      itemCount: _recentVideos.length,
      itemBuilder: (ctx, idx) {
        final path = _recentVideos[idx];
        final isLive = currentVideo == path;
        final fileName = path.split(Platform.pathSeparator).last;
        final state = _displaySync.state;
        final posMs = isLive ? state.videoPositionMs : 0;
        final durMs = isLive ? state.videoDurationMs : 0;
        final progress = durMs > 0 ? (posMs / durMs).clamp(0.0, 1.0) : 0.0;

        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () {
              if (isLive) {
                _displaySync.toggleVideoPlay();
              } else {
                _displaySync.setLiveVideo(path);
              }
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.surface.withAlpha(context.isDark ? 120 : 180),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isLive
                      ? colors.primary
                      : colors.border.withAlpha(context.isDark ? 45 : 25),
                  width: isLive ? 2.0 : 1.0,
                ),
                boxShadow: isLive
                    ? [
                        BoxShadow(
                          color: colors.primary.withAlpha(90),
                          blurRadius: 12,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : [],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Top row: File name & Live Badge
                  Row(
                    children: [
                      Icon(
                        Icons.videocam,
                        size: 14,
                        color: isLive ? colors.primary : colors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          fileName,
                          style: GoogleFonts.outfit(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isLive) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: state.isVideoPlaying
                                ? const Color(0xFF10B981)
                                : Colors.amber,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            state.isVideoPlaying ? 'PLAYING' : 'PAUSED',
                            style: GoogleFonts.outfit(
                              fontSize: 7.5,
                              fontWeight: FontWeight.w900,
                              color: Colors.black,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),

                  // Center: Play / Pause & Controls
                  if (isLive)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.replay),
                          iconSize: 18,
                          tooltip: 'Restart from beginning',
                          color: colors.textSecondary,
                          onPressed: _displaySync.restartVideo,
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: _displaySync.toggleVideoPlay,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: colors.primary,
                              shape: BoxShape.circle,
                              boxShadow: state.isVideoPlaying
                                  ? [
                                      BoxShadow(
                                        color: colors.primary.withAlpha(120),
                                        blurRadius: 10,
                                        offset: const Offset(0, 2),
                                      ),
                                    ]
                                  : [],
                            ),
                            child: Icon(
                              state.isVideoPlaying
                                  ? Icons.pause
                                  : Icons.play_arrow,
                              size: 20,
                              color: Colors.black,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(Icons.stop),
                          iconSize: 18,
                          tooltip: 'Stop & Take off air',
                          color: colors.roseDanger,
                          onPressed: _displaySync.stopVideo,
                        ),
                      ],
                    )
                  else
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.play_circle_outline,
                          size: 36,
                          color: colors.textSecondary,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Click to Play',
                          style: GoogleFonts.outfit(
                            fontSize: 10,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),

                  // Bottom: Progress bar & duration (for live card) or spacer
                  if (isLive && durMs > 0)
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 3,
                            backgroundColor: colors.border.withAlpha(40),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              colors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              Duration(
                                milliseconds: posMs,
                              ).toString().split('.').first.substring(2),
                              style: GoogleFonts.firaCode(
                                fontSize: 8.5,
                                color: colors.textSecondary,
                              ),
                            ),
                            Text(
                              Duration(
                                milliseconds: durMs,
                              ).toString().split('.').first.substring(2),
                              style: GoogleFonts.firaCode(
                                fontSize: 8.5,
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    )
                  else
                    const SizedBox(height: 4),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
