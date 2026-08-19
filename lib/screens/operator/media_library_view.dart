import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/display_sync.dart';
import '../../services/logo_photo_picker.dart';
import '../../services/media_engine.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass_widgets.dart';
import 'media/media_photos_grid.dart';
import 'media/media_tab_bar.dart';
import 'media/media_videos_grid.dart';

enum _MediaLibraryTab { photos, videos }

class MediaLibraryView extends StatefulWidget {
  final VoidCallback onRefresh;

  const MediaLibraryView({super.key, required this.onRefresh});

  @override
  State<MediaLibraryView> createState() => _MediaLibraryViewState();
}

class _MediaLibraryViewState extends State<MediaLibraryView> {
  _MediaLibraryTab _activeTab = _MediaLibraryTab.photos;

  Future<void> _pickPhoto() async {
    final path = await pickAndStoreLogoPhoto();
    if (path == null || !mounted) return;

    DisplaySyncService.instance.setLivePhoto(path);
    MediaEngine.instance.addPhoto(path);
    if (mounted) {
      GlassSnackbar.show(
        context,
        type: SnackType.success,
        title: 'Photo Broadcast',
        message: 'Displaying photo live on projector.',
      );
    }
  }

  Future<void> _pickAndPlayVideo() async {
    final file = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: 'Videos',
          extensions: ['mp4', 'mov', 'avi', 'mkv', 'webm', 'wmv'],
        ),
      ],
    );
    if (file != null && mounted) {
      MediaEngine.instance.addVideo(file.path);
      DisplaySyncService.instance.setLiveVideo(file.path);
      GlassSnackbar.show(
        context,
        type: SnackType.info,
        title: 'Playing Video',
        message: 'Broadcasting video to live display.',
      );
    }
  }

  void _triggerPrimaryAction() {
    switch (_activeTab) {
      case _MediaLibraryTab.photos:
        _pickPhoto();
        break;
      case _MediaLibraryTab.videos:
        _pickAndPlayVideo();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final (fabLabel, fabIcon, fabShortcut) = switch (_activeTab) {
      _MediaLibraryTab.photos => (
        'Add Photo',
        Icons.add_photo_alternate_outlined,
        'Ctrl+N',
      ),
      _MediaLibraryTab.videos => (
        'Import Video',
        Icons.video_call_outlined,
        'Ctrl+N',
      ),
    };

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true):
            _triggerPrimaryAction,
      },
      child: Focus(
        autofocus: false,
        child: Stack(
          children: [
            Column(
              children: [
                // ── Tab bar ───────────────────────────────────────────────────
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: colors.surface.withAlpha(context.isDark ? 80 : 120),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: colors.border.withAlpha(context.isDark ? 30 : 20),
                    ),
                  ),
                  child: Row(
                    children: [
                      MediaTabButton(
                        icon: Icons.photo_library_outlined,
                        label: 'Photos',
                        isActive: _activeTab == _MediaLibraryTab.photos,
                        onTap: () => setState(
                          () => _activeTab = _MediaLibraryTab.photos,
                        ),
                      ),
                      MediaTabButton(
                        icon: Icons.videocam_outlined,
                        label: 'Videos',
                        isActive: _activeTab == _MediaLibraryTab.videos,
                        onTap: () => setState(
                          () => _activeTab = _MediaLibraryTab.videos,
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Context Header ───────────────────────────────────────────
                if (_activeTab == _MediaLibraryTab.photos) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        Icons.photo_library_outlined,
                        size: 15,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Tap a photo to project it full-screen immediately',
                        style: GoogleFonts.outfit(
                          fontSize: 11.5,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ] else if (_activeTab == _MediaLibraryTab.videos) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        Icons.videocam_outlined,
                        size: 15,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Tap a video to broadcast full-screen with transport controls',
                        style: GoogleFonts.outfit(
                          fontSize: 11.5,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 10),

                // ── Content area ──────────────────────────────────────────────
                Expanded(
                  child: switch (_activeTab) {
                    _MediaLibraryTab.photos => const MediaPhotosGrid(),
                    _MediaLibraryTab.videos => const MediaVideosGrid(),
                  },
                ),
              ],
            ),

            // ── Floating Action Button (FAB) ─────────────────────────────────
            Positioned(
              right: 14,
              bottom: 14,
              child: _MediaLibraryFab(
                icon: fabIcon,
                label: fabLabel,
                shortcut: fabShortcut,
                onPressed: _triggerPrimaryAction,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MediaLibraryFab extends StatefulWidget {
  final IconData icon;
  final String label;
  final String shortcut;
  final VoidCallback onPressed;

  const _MediaLibraryFab({
    required this.icon,
    required this.label,
    required this.shortcut,
    required this.onPressed,
  });

  @override
  State<_MediaLibraryFab> createState() => _MediaLibraryFabState();
}

class _MediaLibraryFabState extends State<_MediaLibraryFab> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: _isHovered ? colors.textGold : colors.primary,
            borderRadius: BorderRadius.circular(21),
            border: Border.all(color: colors.primary, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: colors.goldGlow,
                blurRadius: _isHovered ? 16 : 10,
                offset: const Offset(0, 4),
              ),
              BoxShadow(
                color: Colors.black.withAlpha(90),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, size: 17, color: const Color(0xFF0A0A0A)),
              const SizedBox(width: 8),
              Text(
                widget.label,
                style: GoogleFonts.outfit(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0A0A0A),
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 2.5,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withAlpha(45),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: Colors.black.withAlpha(50),
                    width: 0.9,
                  ),
                ),
                child: Text(
                  widget.shortcut,
                  style: GoogleFonts.outfit(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0A0A0A),
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
