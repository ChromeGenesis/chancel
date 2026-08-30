import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/display_sync.dart';
import '../../services/media_engine.dart';
import '../../services/splash_photo_picker.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass_widgets.dart';
import 'media/media_photos_grid.dart';
import 'media/media_tab_bar.dart';
import 'media/media_videos_grid.dart';

enum _MediaLibraryTab { photos, videos }

class MediaLibraryView extends StatefulWidget {
  final VoidCallback onRefresh;
  final FocusNode? searchFocusNode;

  const MediaLibraryView({
    super.key,
    required this.onRefresh,
    this.searchFocusNode,
  });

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

                // ── Context Header / Sub-toggles ──────────────────────────────
                if (_activeTab == _MediaLibraryTab.photos) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        Icons.photo_outlined,
                        size: 15,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Saved photos & imported slides library. Tap to display live.',
                        style: OutfitStyle.get(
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
                        style: OutfitStyle.get(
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
                  child: IndexedStack(
                    index: _activeTab.index,
                    children: [
                      MediaPhotosGrid(
                        searchFocusNode: widget.searchFocusNode,
                      ),
                      MediaVideosGrid(
                        searchFocusNode: widget.searchFocusNode,
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // ── Floating Action Button (FAB) ─────────────────────────────────
            Positioned(
              right: 16,
              bottom: 16,
              child: DeckFab(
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
