import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/logo_templates.dart';
import '../../../services/media_engine.dart';
import '../../../services/theme_service.dart';

/// Grid of saved photos with persistent library support. Tap to project full-screen.
class MediaPhotosGrid extends StatefulWidget {
  const MediaPhotosGrid({super.key});

  @override
  State<MediaPhotosGrid> createState() => _MediaPhotosGridState();
}

class _MediaPhotosGridState extends State<MediaPhotosGrid> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  final MediaEngine _mediaEngine = MediaEngine.instance;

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

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final photos = _mediaEngine.photoList;
    final state = _displaySync.state;

    if (photos.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.photo_library_outlined,
              size: 48,
              color: colors.textSecondary.withAlpha(80),
            ),
            const SizedBox(height: 12),
            Text(
              'No photos in library',
              style: GoogleFonts.outfit(
                fontSize: 14,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Click "Choose Photo" above to add one',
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
    );
  }
}

class _PhotoCardItem extends StatefulWidget {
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
  State<_PhotoCardItem> createState() => _PhotoCardItemState();
}

class _PhotoCardItemState extends State<_PhotoCardItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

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
                  ? colors.live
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
                Image.file(
                  File(widget.path),
                  fit: BoxFit.cover,
                  errorBuilder: (_, e, s) => Container(
                    color: colors.surface,
                    child: Icon(
                      Icons.broken_image,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                if (widget.isLive)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.live,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'LIVE',
                        style: GoogleFonts.outfit(
                          fontSize: 8,
                          fontWeight: FontWeight.w900,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  )
                else if (_isHovered)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: GestureDetector(
                      onTap: widget.onDelete,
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
      ),
    );
  }
}
