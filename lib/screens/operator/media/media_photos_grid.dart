import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../services/display_sync.dart';
import '../../../services/logo_templates.dart';
import '../../../services/theme_service.dart';

/// Grid of recently-used photos. Tap to project full-screen.
class MediaPhotosGrid extends StatefulWidget {
  const MediaPhotosGrid({super.key});

  @override
  State<MediaPhotosGrid> createState() => _MediaPhotosGridState();
}

class _MediaPhotosGridState extends State<MediaPhotosGrid> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;

  /// Recently-used photo paths (in-memory for the session).
  final List<String> _recentPhotos = [];

  @override
  void initState() {
    super.initState();
    _displaySync.addListener(_onStateChanged);
    final store = LogoTemplateStore.instance;
    for (final tpl in store.templates) {
      if (tpl.hasPhoto && !_recentPhotos.contains(tpl.imagePath)) {
        _recentPhotos.add(tpl.imagePath);
      }
    }
  }

  @override
  void dispose() {
    _displaySync.removeListener(_onStateChanged);
    super.dispose();
  }

  void _onStateChanged() {
    final path = _displaySync.state.activePhotoPath;
    if (path.isNotEmpty && !_recentPhotos.contains(path)) {
      setState(() => _recentPhotos.insert(0, path));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final currentPhoto = _displaySync.state.activePhotoPath;

    if (_recentPhotos.isEmpty) {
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
              'No photos yet',
              style: GoogleFonts.outfit(
                fontSize: 14,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Click "Choose Photo" above to pick one',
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
      itemCount: _recentPhotos.length,
      itemBuilder: (ctx, idx) {
        final path = _recentPhotos[idx];
        final isLive = currentPhoto == path;
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => _displaySync.setLivePhoto(path),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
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
              clipBehavior: Clip.antiAlias,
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
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981),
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
