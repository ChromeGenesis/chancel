import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/logo_templates.dart';
import '../../../services/media_engine.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

/// Grid of saved photos with persistent library support. Tap to project full-screen.
class MediaPhotosGrid extends StatefulWidget {
  const MediaPhotosGrid({super.key});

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
    final store = LogoTemplateStore.instance;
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
    LogoTemplateStore.instance.removeListener(_onStateChanged);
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
                hintText: 'Filter photos by name...',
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
                    childAspectRatio: 1.2,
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
                  Image.file(
                    File(path),
                    fit: BoxFit.cover,
                    errorBuilder: (_, e, s) => Container(
                      color: colors.surface,
                      child: Icon(
                        Icons.broken_image,
                        color: colors.textSecondary,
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
