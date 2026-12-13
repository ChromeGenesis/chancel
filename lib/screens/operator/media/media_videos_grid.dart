import 'dart:async';

import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/media_engine.dart';
import '../../../services/video_duration_cache.dart';
import '../../../services/video_thumbnail_manager.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';
import '../../../widgets/shared/media_file_actions.dart';
import '../../../widgets/shared/media_grid_query.dart';
import '../../../widgets/shared/schedule_drag_feedback.dart';
import 'video_card_item.dart';

/// Studio-grade grid of saved videos with clean thumbnail rendering and transport controls.
class MediaVideosGrid extends StatefulWidget {
  final FocusNode? searchFocusNode;

  const MediaVideosGrid({super.key, this.searchFocusNode});

  @override
  State<MediaVideosGrid> createState() => _MediaVideosGridState();
}

class _MediaVideosGridState extends State<MediaVideosGrid> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  final MediaEngine _mediaEngine = MediaEngine.instance;
  final VideoThumbnailManager _thumbnailManager =
      VideoThumbnailManager.instance;
  final VideoDurationCache _durationCache = VideoDurationCache.instance;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _displaySync.addListener(_onStateChanged);
    _thumbnailManager.addListener(_onThumbnailLoaded);
    _durationCache.addListener(_onThumbnailLoaded);
    // One shared preparation pass (engine-owned), not a second full-library
    // stat/init run on every visit to this deck.
    unawaited(_mediaEngine.prepareVideoCaches());
    _lastRenderSignature = _renderSignature();
    final activePath = _displaySync.state.activeVideoPath;
    if (activePath.isNotEmpty) {
      _mediaEngine.addVideo(activePath);
    }
  }

  @override
  void dispose() {
    _thumbRefresh?.cancel();
    _searchController.dispose();
    _displaySync.removeListener(_onStateChanged);
    _thumbnailManager.removeListener(_onThumbnailLoaded);
    _durationCache.removeListener(_onThumbnailLoaded);
    super.dispose();
  }

  // Signature of the DisplayState fields this grid actually renders. The
  // display sync notifies far more often (state reloads, broadcast cycles)
  // than these change, and the live card's 4 Hz progress arrives via the
  // videoProgress notifier — so anything else skips the setState entirely.
  String _lastRenderSignature = '';

  String _renderSignature() {
    final s = _displaySync.state;
    return '${s.activeVideoPath}|${s.isLive}|${s.isClear}|'
        '${s.contentType}|${s.isVideoPlaying}|${s.mediaFit}|${s.imageZoom}';
  }

  void _onStateChanged() {
    final path = _displaySync.state.activeVideoPath;
    if (path.isNotEmpty && !_mediaEngine.videoList.contains(path)) {
      _mediaEngine.addVideo(path);
    }
    final sig = _renderSignature();
    if (sig != _lastRenderSignature) {
      _lastRenderSignature = sig;
      if (mounted) setState(() {});
    }
  }

  Timer? _thumbRefresh;

  void _onThumbnailLoaded() {
    // Thumbnails and probed durations land one at a time. Rebuilding the grid
    // per arrival produced an O(N) rebuild storm while the queue drained;
    // coalesce to one refresh per 120 ms.
    if (_thumbRefresh?.isActive ?? false) return;
    _thumbRefresh = Timer(const Duration(milliseconds: 120), () {
      if (mounted) setState(() {});
    });
  }

  String _sortBy = MediaGridSort.newest;
  String _filter = MediaGridFilter.all;
  String _searchQuery = '';

  String _queryKey = '';
  List<String> _queryResult = const [];

  /// Sort/filter once per real change, not once per rebuild (display ticks,
  /// hover, each thumbnail arrival).
  List<String> _videos() {
    final key = '${_mediaEngine.revision}|$_searchQuery|$_sortBy|$_filter';
    if (key == _queryKey) return _queryResult;
    _queryKey = key;
    _queryResult = queryMediaPaths(
      paths: List<String>.from(_mediaEngine.videoList),
      searchQuery: _searchQuery,
      sortBy: _sortBy,
      filter: _filter,
      metaFor: _mediaEngine.metaFor,
      missingPaths: _mediaEngine.missingPaths,
    );
    return _queryResult;
  }

  @override
  Widget build(BuildContext context) {
    final videos = _videos();
    final videoList = _mediaEngine.videoList;
    final missing = _mediaEngine.missingPaths;
    final state = _displaySync.state;
    final colors = context.colors;
    final favouriteCount = videoList.where(_mediaEngine.isFavourite).length;

    return Column(
      children: [
        // Search, filter and sort bar
        MediaGridToolbar(
          controller: _searchController,
          focusNode: widget.searchFocusNode,
          hintText: 'Filter videos by title...',
          sortBy: _sortBy,
          filter: _filter,
          availableTags: _mediaEngine.allTags,
          favouriteCount: favouriteCount,
          missingCount: videoList.where(missing.contains).length,
          onFilterChanged: (v) => setState(() => _filter = v),
          onSearchChanged: (v) => setState(() => _searchQuery = v),
          onSortChanged: (v) => setState(() => _sortBy = v),
        ),
        if (state.contentType == ContentType.video &&
            state.activeVideoPath.isNotEmpty) ...[
          const SizedBox(height: 8),
          LiveMediaDisplayBar(
            fit: state.mediaFit,
            zoom: state.imageZoom,
            isVideo: true,
            onFitChanged: _displaySync.setMediaFit,
            onZoomIn: () => _displaySync.zoomImage(0.1),
            onZoomOut: () => _displaySync.zoomImage(-0.1),
            onReset: _displaySync.resetImageZoom,
          ),
        ],
        const SizedBox(height: 10),

        Expanded(
          child: videos.isEmpty
              ? MediaEmptyState(
                  icon: _filter == MediaGridFilter.all
                      ? Icons.videocam_outlined
                      : Icons.filter_alt_off_outlined,
                  title: _filter == MediaGridFilter.all
                      ? 'No videos in library'
                      : 'Nothing matches this filter',
                  subtitle: _filter == MediaGridFilter.all
                      ? 'Click "Import Video" above to add videos to your deck'
                      : 'Clear the filter chips above to see the whole library',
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
                    final fileName = mediaFileName(path);
                    final extension = path.contains('.')
                        ? path.split('.').last.toUpperCase()
                        : 'VIDEO';
                    final thumbPath = _thumbnailManager.getCachedThumbnail(
                      path,
                    );
                    if (thumbPath == null) {
                      _thumbnailManager.getOrGenerateThumbnail(path);
                    }

                    final probedMs = _durationCache.getDurationMs(path);
                    if (probedMs == null) {
                      // Probe only cards the operator can see; the full
                      // library used to be probed at launch.
                      unawaited(_durationCache.probeDuration(path));
                    }
                    final probedDurMs = probedMs ?? 0;

                    final mediaItem = MediaItem(
                      id: 'video_${path.hashCode}',
                      title: fileName,
                      category: 'Video',
                      type: 'video',
                      imagePath: path,
                    );

                    // The live card's position/progress ticks at 4 Hz — listen
                    // to the progress notifier instead of rebuilding the grid.
                    Widget buildCard(VideoProgress vp) {
                      final posMs = isLive ? vp.positionMs : 0;
                      final durMs = isLive ? vp.durationMs : 0;
                      final progress = durMs > 0
                          ? (posMs / durMs).clamp(0.0, 1.0)
                          : 0.0;
                      return VideoCardItem(
                        path: path,
                        fileName: fileName,
                        extension: extension,
                        thumbPath: thumbPath,
                        isLive: isLive,
                        isMissing: missing.contains(path),
                        isFavourite: _mediaEngine.isFavourite(path),
                        isPlaying: state.isVideoPlaying,
                        posMs: posMs,
                        durMs: durMs,
                        probedDurMs: probedDurMs,
                        progress: progress,
                        onEditTags: () => showMediaTagsModal(context, path),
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
                    }

                    return Draggable<MediaItem>(
                      data: mediaItem,
                      dragAnchorStrategy:
                          ScheduleDragFeedback.anchorBelowPointer,
                      feedback: ScheduleDragFeedback(
                        icon: Icons.videocam_outlined,
                        title: fileName,
                        color: colors.primary,
                      ),
                      child: isLive
                          ? ValueListenableBuilder<VideoProgress>(
                              valueListenable: _displaySync.videoProgress,
                              builder: (context, vp, _) => buildCard(vp),
                            )
                          : buildCard(const VideoProgress()),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
