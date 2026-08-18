import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/media_engine.dart';
import '../../../services/theme_service.dart';
import '../../../services/video_thumbnail_manager.dart';

/// Studio-grade grid of saved videos with clean thumbnail rendering and transport controls.
class MediaVideosGrid extends StatefulWidget {
  const MediaVideosGrid({super.key});

  @override
  State<MediaVideosGrid> createState() => _MediaVideosGridState();
}

class _MediaVideosGridState extends State<MediaVideosGrid> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  final MediaEngine _mediaEngine = MediaEngine.instance;
  final VideoThumbnailManager _thumbnailManager =
      VideoThumbnailManager.instance;

  @override
  void initState() {
    super.initState();
    _displaySync.addListener(_onStateChanged);
    _thumbnailManager.addListener(_onThumbnailLoaded);
    _thumbnailManager.initCache(_mediaEngine.videoList);
    final activePath = _displaySync.state.activeVideoPath;
    if (activePath.isNotEmpty) {
      _mediaEngine.addVideo(activePath);
    }
  }

  @override
  void dispose() {
    _displaySync.removeListener(_onStateChanged);
    _thumbnailManager.removeListener(_onThumbnailLoaded);
    super.dispose();
  }

  void _onStateChanged() {
    final path = _displaySync.state.activeVideoPath;
    if (path.isNotEmpty && !_mediaEngine.videoList.contains(path)) {
      _mediaEngine.addVideo(path);
    }
    if (mounted) setState(() {});
  }

  void _onThumbnailLoaded() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final videos = _mediaEngine.videoList;
    final state = _displaySync.state;

    if (videos.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.videocam_outlined,
              size: 44,
              color: colors.textSecondary.withAlpha(70),
            ),
            const SizedBox(height: 12),
            Text(
              'No videos in library',
              style: GoogleFonts.outfit(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Click "Pick Video…" above to add videos to your deck',
              style: GoogleFonts.outfit(
                fontSize: 11,
                color: colors.textSecondary.withAlpha(140),
              ),
            ),
          ],
        ),
      );
    }

    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.48,
      ),
      itemCount: videos.length,
      itemBuilder: (ctx, idx) {
        final path = videos[idx];
        final isLive =
            state.isLive &&
            !state.isClear &&
            state.contentType == ContentType.video &&
            state.activeVideoPath == path;
        final fileName = path.split(Platform.pathSeparator).last;
        final extension = path.contains('.')
            ? path.split('.').last.toUpperCase()
            : 'VIDEO';
        final posMs = isLive ? state.videoPositionMs : 0;
        final durMs = isLive ? state.videoDurationMs : 0;
        final progress = durMs > 0 ? (posMs / durMs).clamp(0.0, 1.0) : 0.0;

        final thumbPath = _thumbnailManager.getCachedThumbnail(path);
        if (thumbPath == null) {
          _thumbnailManager.getOrGenerateThumbnail(path);
        }

        return _VideoCardItem(
          path: path,
          fileName: fileName,
          extension: extension,
          thumbPath: thumbPath,
          isLive: isLive,
          isPlaying: state.isVideoPlaying,
          posMs: posMs,
          durMs: durMs,
          progress: progress,
          onTap: () {
            if (isLive) {
              _displaySync.toggleVideoPlay();
            } else {
              _displaySync.setLiveVideo(path);
            }
          },
          onTogglePlay: _displaySync.toggleVideoPlay,
          onRestart: _displaySync.restartVideo,
          onStop: _displaySync.stopVideo,
          onDelete: () {
            if (isLive) {
              _displaySync.stopVideo();
            }
            setState(() {
              _mediaEngine.removeVideo(path);
            });
          },
        );
      },
    );
  }
}

class _VideoCardItem extends StatefulWidget {
  final String path;
  final String fileName;
  final String extension;
  final String? thumbPath;
  final bool isLive;
  final bool isPlaying;
  final int posMs;
  final int durMs;
  final double progress;
  final VoidCallback onTap;
  final VoidCallback onTogglePlay;
  final VoidCallback onRestart;
  final VoidCallback onStop;
  final VoidCallback onDelete;

  const _VideoCardItem({
    required this.path,
    required this.fileName,
    required this.extension,
    required this.thumbPath,
    required this.isLive,
    required this.isPlaying,
    required this.posMs,
    required this.durMs,
    required this.progress,
    required this.onTap,
    required this.onTogglePlay,
    required this.onRestart,
    required this.onStop,
    required this.onDelete,
  });

  @override
  State<_VideoCardItem> createState() => _VideoCardItemState();
}

class _VideoCardItemState extends State<_VideoCardItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hasThumb =
        widget.thumbPath != null && File(widget.thumbPath!).existsSync();

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: widget.isLive
                  ? const Color(0xFF10B981)
                  : _isHovered
                  ? colors.border.withAlpha(context.isDark ? 80 : 50)
                  : colors.border.withAlpha(context.isDark ? 30 : 20),
              width: widget.isLive ? 1.5 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(widget.isLive ? 140 : 80),
                blurRadius: widget.isLive ? 10 : 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 1. Background Thumbnail Image
                if (hasThumb)
                  Image.file(
                    File(widget.thumbPath!),
                    fit: BoxFit.cover,
                    errorBuilder: (_, e, s) => _buildFallbackBg(colors),
                  )
                else
                  _buildFallbackBg(colors),

                // 2. Subtle Dark Gradient Vignette for crisp text contrast
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withAlpha(160),
                          Colors.transparent,
                          Colors.black.withAlpha(200),
                        ],
                        stops: const [0.0, 0.45, 1.0],
                      ),
                    ),
                  ),
                ),

                // 3. Top Row: Format badge, Filename & Live Badge / Delete Action
                Positioned(
                  top: 8,
                  left: 8,
                  right: 8,
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4.5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withAlpha(170),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: Colors.white.withAlpha(35),
                            width: 0.5,
                          ),
                        ),
                        child: Text(
                          widget.extension,
                          style: GoogleFonts.outfit(
                            fontSize: 8,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.3,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          widget.fileName,
                          style: GoogleFonts.outfit(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            shadows: const [
                              Shadow(color: Colors.black, blurRadius: 4),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (widget.isLive) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: widget.isPlaying
                                ? const Color(0xFF10B981)
                                : Colors.amber,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 4,
                                height: 4,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.black,
                                ),
                              ),
                              const SizedBox(width: 3.5),
                              Text(
                                widget.isPlaying ? 'ON AIR' : 'PAUSED',
                                style: GoogleFonts.outfit(
                                  fontSize: 8,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.black,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else if (_isHovered) ...[
                        const SizedBox(width: 4),
                        GestureDetector(
                          onTap: widget.onDelete,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: Colors.black.withAlpha(180),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.close,
                              size: 11,
                              color: colors.roseDanger,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // 4. Center Action: Sleek Transport Controls
                Center(
                  child: widget.isLive
                      ? Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withAlpha(160),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withAlpha(30),
                              width: 0.5,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.replay),
                                iconSize: 16,
                                tooltip: 'Restart',
                                color: Colors.white70,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 26,
                                  minHeight: 26,
                                ),
                                onPressed: widget.onRestart,
                              ),
                              const SizedBox(width: 4),
                              GestureDetector(
                                onTap: widget.onTogglePlay,
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: colors.primary,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    widget.isPlaying
                                        ? Icons.pause
                                        : Icons.play_arrow,
                                    size: 16,
                                    color: Colors.black,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              IconButton(
                                icon: const Icon(Icons.stop),
                                iconSize: 16,
                                tooltip: 'Stop',
                                color: colors.roseDanger,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 26,
                                  minHeight: 26,
                                ),
                                onPressed: widget.onStop,
                              ),
                            ],
                          ),
                        )
                      : AnimatedOpacity(
                          duration: const Duration(milliseconds: 140),
                          opacity: _isHovered ? 1.0 : 0.0,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withAlpha(170),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: Colors.white.withAlpha(40),
                                width: 0.5,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.play_arrow,
                                  size: 14,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Play on Air',
                                  style: GoogleFonts.outfit(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),

                // 5. Bottom Row: Progress Scrubber or Duration / Status
                Positioned(
                  bottom: 6,
                  left: 8,
                  right: 8,
                  child: widget.isLive && widget.durMs > 0
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: LinearProgressIndicator(
                                value: widget.progress,
                                minHeight: 2.5,
                                backgroundColor: Colors.white24,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  const Color(0xFF10B981),
                                ),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  formatDurationMs(widget.posMs),
                                  style: GoogleFonts.firaCode(
                                    fontSize: 8,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF10B981),
                                  ),
                                ),
                                Text(
                                  formatDurationMs(widget.durMs),
                                  style: GoogleFonts.firaCode(
                                    fontSize: 8,
                                    color: Colors.white70,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.ondemand_video,
                                  size: 10,
                                  color: Colors.white54,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Video Deck',
                                  style: GoogleFonts.outfit(
                                    fontSize: 8.5,
                                    color: Colors.white54,
                                  ),
                                ),
                              ],
                            ),
                            if (hasThumb)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withAlpha(120),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                                child: Text(
                                  'READY',
                                  style: GoogleFonts.outfit(
                                    fontSize: 7.5,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white60,
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFallbackBg(RhemaColors colors) {
    return Container(
      color: const Color(0xFF0B0F17),
      child: Center(
        child: Icon(Icons.videocam_outlined, size: 32, color: Colors.white24),
      ),
    );
  }
}
