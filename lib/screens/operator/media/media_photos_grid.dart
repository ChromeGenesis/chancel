import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/media_engine.dart';
import '../../../services/splash_templates.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

import '../../../widgets/shared/media_file_actions.dart';
import '../../../widgets/shared/media_grid_query.dart';
import '../../../widgets/shared/schedule_drag_feedback.dart';

/// Grid of saved photos with persistent library support. Tap to project full-screen.
class MediaPhotosGrid extends StatefulWidget {
  final FocusNode? searchFocusNode;

  const MediaPhotosGrid({super.key, this.searchFocusNode});

  @override
  State<MediaPhotosGrid> createState() => _MediaPhotosGridState();
}

class _MediaPhotosGridState extends State<MediaPhotosGrid> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  final MediaEngine _mediaEngine = MediaEngine.instance;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _displaySync.addListener(_onStateChanged);
    _mediaEngine.addListener(_onStateChanged);
    final store = SplashTemplateStore.instance;
    store.addListener(_onStateChanged);
    for (final tpl in store.templates) {
      if (tpl.hasPhoto) {
        _mediaEngine.addPhoto(tpl.imagePath);
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _displaySync.removeListener(_onStateChanged);
    _mediaEngine.removeListener(_onStateChanged);
    SplashTemplateStore.instance.removeListener(_onStateChanged);
    super.dispose();
  }

  void _onStateChanged() {
    final path = _displaySync.state.activePhotoPath;
    if (path.isNotEmpty && !_mediaEngine.photoList.contains(path)) {
      _mediaEngine.addPhoto(path);
    }
    if (mounted) setState(() {});
  }

  String _sortBy = MediaGridSort.newest;
  String _filter = MediaGridFilter.all;
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    final photos = queryMediaPaths(
      paths: List<String>.from(_mediaEngine.photoList),
      searchQuery: _searchQuery,
      sortBy: _sortBy,
      filter: _filter,
      metaFor: _mediaEngine.metaFor,
      missingPaths: _mediaEngine.missingPaths,
    );
    final state = _displaySync.state;
    final colors = context.colors;
    final favouriteCount = _mediaEngine.photoList
        .where(_mediaEngine.isFavourite)
        .length;

    return Column(
      children: [
        // Search, filter and sort control bar
        MediaGridToolbar(
          controller: _searchController,
          focusNode: widget.searchFocusNode,
          hintText: 'Filter photos by name...',
          sortBy: _sortBy,
          filter: _filter,
          availableTags: _mediaEngine.allTags,
          favouriteCount: favouriteCount,
          missingCount: _mediaEngine.photoList
              .where(_mediaEngine.missingPaths.contains)
              .length,
          onFilterChanged: (v) => setState(() => _filter = v),
          onSearchChanged: (v) => setState(() => _searchQuery = v),
          onSortChanged: (v) => setState(() => _sortBy = v),
        ),
        if (state.contentType == ContentType.photo &&
            state.activePhotoPath.isNotEmpty) ...[
          const SizedBox(height: 8),
          LiveMediaDisplayBar(
            fit: state.mediaFit,
            zoom: state.imageZoom,
            isVideo: false,
            onFitChanged: _displaySync.setMediaFit,
            onZoomIn: () => _displaySync.zoomImage(0.1),
            onZoomOut: () => _displaySync.zoomImage(-0.1),
            onReset: _displaySync.resetImageZoom,
          ),
        ],
        const SizedBox(height: 10),

        Expanded(
          child: photos.isEmpty
              ? MediaEmptyState(
                  icon: _filter == MediaGridFilter.all
                      ? Icons.photo_library_outlined
                      : Icons.filter_alt_off_outlined,
                  title: _filter == MediaGridFilter.all
                      ? 'No photos in library'
                      : 'Nothing matches this filter',
                  subtitle: _filter == MediaGridFilter.all
                      ? 'Click "Add Photo" above to add one'
                      : 'Clear the filter chips above to see the whole library',
                )
              : GridView.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: 1.45,
                  ),
                  itemCount: photos.length,
                  itemBuilder: (ctx, idx) {
                    final path = photos[idx];
                    final fileName = mediaFileName(path);
                    final isLive =
                        state.isLive &&
                        !state.isClear &&
                        state.contentType == ContentType.photo &&
                        state.activePhotoPath == path;

                    final mediaItem = MediaItem(
                      id: 'photo_${path.hashCode}',
                      title: fileName,
                      category: 'Photo',
                      type: 'photo',
                      imagePath: path,
                    );

                    return Draggable<MediaItem>(
                      data: mediaItem,
                      dragAnchorStrategy:
                          ScheduleDragFeedback.anchorBelowPointer,
                      feedback: ScheduleDragFeedback(
                        icon: Icons.image_outlined,
                        title: fileName,
                        color: colors.primary,
                      ),
                      child: _PhotoCardItem(
                        path: path,
                        isLive: isLive,
                        isMissing: _mediaEngine.missingPaths.contains(path),
                        isFavourite: _mediaEngine.isFavourite(path),
                        onTap: () => _displaySync.setLivePhoto(path),
                        onEditTags: () => showMediaTagsModal(context, path),
                        onDelete: () {
                          setState(() {
                            _mediaEngine.removePhoto(path);
                          });
                        },
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _PhotoCardItem extends StatelessWidget {
  final String path;
  final bool isLive;
  final bool isMissing;
  final bool isFavourite;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onEditTags;

  const _PhotoCardItem({
    required this.path,
    required this.isLive,
    required this.isMissing,
    required this.isFavourite,
    required this.onTap,
    required this.onDelete,
    required this.onEditTags,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return HoverBuilder(
      builder: (context, isHovered) {
        return GestureDetector(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isLive
                    ? colors.live
                    : isMissing
                    ? colors.roseDanger.withAlpha(150)
                    : isHovered
                    ? colors.border.withAlpha(context.isDark ? 80 : 50)
                    : colors.border.withAlpha(context.isDark ? 30 : 20),
                width: isLive ? 1.5 : 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(isLive ? 140 : 80),
                  blurRadius: isLive ? 10 : 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (isMissing)
                    MediaMissingFileOverlay(path: path, mediaType: 'photo'),
                  // Ambient blurred backdrop so the container always matches the
                  // image tones. Decoded at 200 px — blurred past recognition,
                  // a thumbnail decode is visually identical to the 48 MB
                  // camera original but costs ~0.1% of the memory.
                  ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: Image.file(
                      File(path),
                      fit: BoxFit.cover,
                      cacheWidth: 200,
                      gaplessPlayback: true,
                      color: Colors.black.withAlpha(context.isDark ? 90 : 40),
                      colorBlendMode: BlendMode.darken,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                  // Foreground image centered and fully contained (never cropped/distorted)
                  Center(
                    child: Image.file(
                      File(path),
                      fit: BoxFit.contain,
                      cacheWidth: 800,
                      gaplessPlayback: true,
                      errorBuilder: (_, e, s) => Container(
                        color: colors.surface,
                        child: Icon(
                          Icons.broken_image,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  if (isLive)
                    const Positioned(top: 6, right: 6, child: LiveBadge.live())
                  else if (isHovered)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Row(
                        children: [
                          GestureDetector(
                            onTap: onEditTags,
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: Colors.black.withAlpha(160),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.sell_outlined,
                                size: 12,
                                color: Colors.white70,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          GestureDetector(
                            onTap: onDelete,
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: Colors.black.withAlpha(160),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.close,
                                size: 12,
                                color: colors.roseDanger,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  // Favourites stay visible without hover: the star is the
                  // only marker of a file the team relies on.
                  if (!isLive && (isHovered || isFavourite))
                    Positioned(
                      top: 6,
                      left: 6,
                      child: MediaFavouriteStar(path: path, size: 20),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
