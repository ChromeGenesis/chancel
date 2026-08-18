import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/media_engine.dart';
import '../../../services/theme_service.dart';
import '../../../services/video_thumbnail_manager.dart';
import 'video_card_item.dart';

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

        return VideoCardItem(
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
