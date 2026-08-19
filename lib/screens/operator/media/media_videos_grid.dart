import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/media_engine.dart';
import '../../../services/theme_service.dart';
import '../../../services/video_thumbnail_manager.dart';
import '../../../widgets/glass_widgets.dart';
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
  final TextEditingController _searchController = TextEditingController();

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
    _searchController.dispose();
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

  String _sortBy = 'newest'; // 'newest', 'oldest', 'name'
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    var videos = List<String>.from(_mediaEngine.videoList);
    final state = _displaySync.state;

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      videos = videos.where((p) {
        final name = p.split(Platform.pathSeparator).last.toLowerCase();
        return name.contains(q);
      }).toList();
    }

    if (_sortBy == 'oldest') {
      videos = videos.reversed.toList();
    } else if (_sortBy == 'name') {
      videos.sort((a, b) {
        final nameA = a.split(Platform.pathSeparator).last.toLowerCase();
        final nameB = b.split(Platform.pathSeparator).last.toLowerCase();
        return nameA.compareTo(nameB);
      });
    }

    return Column(
      children: [
        // Search & Sort Bar
        Row(
          children: [
            Expanded(
              child: GlassSearchField(
                controller: _searchController,
                hintText: 'Filter videos by title...',
                fontSize: 11,
                onChanged: (v) => setState(() => _searchQuery = v.trim()),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: colors.surface.withAlpha(context.isDark ? 60 : 100),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: colors.border.withAlpha(context.isDark ? 40 : 25),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.sort, size: 13, color: colors.primary),
                  const SizedBox(width: 4),
                  DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _sortBy,
                      dropdownColor: context.isDark ? const Color(0xFF1E2430) : Colors.white,
                      style: GoogleFonts.outfit(
                        fontSize: 11,
                        color: colors.foreground,
                        fontWeight: FontWeight.w600,
                      ),
                      icon: Icon(Icons.arrow_drop_down, size: 16, color: colors.textSecondary),
                      isDense: true,
                      items: const [
                        DropdownMenuItem(value: 'newest', child: Text('Recently Added')),
                        DropdownMenuItem(value: 'oldest', child: Text('Oldest First')),
                        DropdownMenuItem(value: 'name', child: Text('Name (A-Z)')),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _sortBy = val);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        Expanded(
          child: videos.isEmpty
              ? const MediaEmptyState(
                  icon: Icons.videocam_outlined,
                  title: 'No videos in library',
                  subtitle: 'Click "Import Video" above to add videos to your deck',
                )
              : GridView.builder(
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
                      onRestart: () => _displaySync.restartVideo(),
                      onStop: () => _displaySync.stopVideo(),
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
                ),
        ),
      ],
    );
  }
}
