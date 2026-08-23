import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/media_engine.dart';
import '../../../services/splash_templates.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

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

  String _sortBy = 'newest'; // 'newest', 'oldest', 'name'
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    var photos = List<String>.from(_mediaEngine.photoList);
    final state = _displaySync.state;

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      photos = photos.where((p) {
        final name = p.split(Platform.pathSeparator).last.toLowerCase();
        return name.contains(q);
      }).toList();
    }

    if (_sortBy == 'oldest') {
      photos = photos.reversed.toList();
    } else if (_sortBy == 'name') {
      photos.sort((a, b) {
        final nameA = a.split(Platform.pathSeparator).last.toLowerCase();
        final nameB = b.split(Platform.pathSeparator).last.toLowerCase();
        return nameA.compareTo(nameB);
      });
    }

    return Column(
      children: [
        // Search and Sort Control Bar
        Row(
          children: [
            Expanded(
              child: GlassSearchField(
                controller: _searchController,
                focusNode: widget.searchFocusNode,
                hintText: 'Filter photos by name...',
                fontSize: 11,
                onChanged: (v) => setState(() => _searchQuery = v.trim()),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 165,
              child: GlassSelect<String>(
                value: _sortBy,
                prefixIcon: Icon(Icons.sort, size: 14, color: colors.primary),
                items: const [
                  GlassSelectItem(value: 'newest', label: 'Recently Added'),
                  GlassSelectItem(value: 'oldest', label: 'Oldest First'),
                  GlassSelectItem(value: 'name', label: 'Name (A-Z)'),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _sortBy = val);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        Expanded(
          child: photos.isEmpty
              ? const MediaEmptyState(
                  icon: Icons.photo_library_outlined,
                  title: 'No photos in library',
                  subtitle: 'Click "Add Photo" above to add one',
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
                    final isLive =
                        state.isLive &&
                        !state.isClear &&
                        state.contentType == ContentType.photo &&
                        state.activePhotoPath == path;

                    return _PhotoCardItem(
                      path: path,
                      isLive: isLive,
                      onTap: () => _displaySync.setLivePhoto(path),
                      onDelete: () {
                        setState(() {
                          _mediaEngine.removePhoto(path);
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

class _PhotoCardItem extends StatelessWidget {
  final String path;
  final bool isLive;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _PhotoCardItem({
    required this.path,
    required this.isLive,
    required this.onTap,
    required this.onDelete,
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
                  // Ambient blurred backdrop so the container always matches the image tones
                  ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: Image.file(
                      File(path),
                      fit: BoxFit.cover,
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
                    const Positioned(
                      top: 6,
                      right: 6,
                      child: LiveBadge.live(),
                    )
                  else if (isHovered)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: GestureDetector(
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
