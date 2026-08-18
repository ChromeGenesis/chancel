import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/display_sync.dart';
import '../../services/logo_templates.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass_widgets.dart';
import '../../widgets/slide_editor_modal.dart';
import 'media/media_library_grid.dart';
import 'media/media_logo_deck.dart';
import 'media/media_photos_grid.dart';
import 'media/media_tab_bar.dart';
import 'media/media_videos_grid.dart';

enum _MediaTab { templates, photos, videos }

class MediaView extends StatefulWidget {
  final VoidCallback onRefresh;

  const MediaView({super.key, required this.onRefresh});

  @override
  State<MediaView> createState() => _MediaViewState();
}

class _MediaViewState extends State<MediaView> {
  _MediaTab _activeTab = _MediaTab.templates;

  /// Sub-toggle inside Templates: logos vs slides.
  bool _showLogos = true;

  /// Attaches a picked photo to the currently-applied template card.
  Future<void> _attachPhotoToActive(String path) async {
    final store = LogoTemplateStore.instance;
    final displaySync = DisplaySyncService.instance;
    final active =
        store.byId(displaySync.state.churchLogo.id) ??
        (store.templates.isNotEmpty ? store.templates.first : null);
    if (active == null) return;
    final updated = active.copyWith(imagePath: path);
    await store.updateTemplate(updated);
    displaySync.updateChurchLogo(updated);
    displaySync.showLogo();
    if (mounted) {
      GlassSnackbar.show(
        context,
        type: SnackType.success,
        title: 'Emblem Updated',
        message: 'Attached photo to active logo template.',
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
      DisplaySyncService.instance.setLiveVideo(file.path);
      GlassSnackbar.show(
        context,
        type: SnackType.info,
        title: 'Playing Video',
        message: 'Broadcasting video to live display.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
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
                icon: Icons.dashboard_outlined,
                label: 'Templates',
                isActive: _activeTab == _MediaTab.templates,
                onTap: () => setState(() => _activeTab = _MediaTab.templates),
              ),
              MediaTabButton(
                icon: Icons.photo_library_outlined,
                label: 'Photos',
                isActive: _activeTab == _MediaTab.photos,
                onTap: () => setState(() => _activeTab = _MediaTab.photos),
              ),
              MediaTabButton(
                icon: Icons.videocam_outlined,
                label: 'Videos',
                isActive: _activeTab == _MediaTab.videos,
                onTap: () => setState(() => _activeTab = _MediaTab.videos),
              ),
            ],
          ),
        ),

        // ── Action bar (context-sensitive) ────────────────────────────
        if (_activeTab == _MediaTab.templates) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              MediaSubToggle(
                showLogos: _showLogos,
                onChanged: (v) => setState(() => _showLogos = v),
              ),
              const Spacer(),
              if (_showLogos)
                MediaPickPhotoButton(onPhotoPicked: _attachPhotoToActive)
              else
                GlassButton(
                  icon: const Icon(Icons.add, size: 14),
                  label: 'New Slide',
                  isPrimary: true,
                  onPressed: () {
                    SlideEditorModal.show(
                      context,
                      onSlideSaved: widget.onRefresh,
                    );
                  },
                ),
            ],
          ),
        ] else if (_activeTab == _MediaTab.photos) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                Icons.photo_library_outlined,
                size: 16,
                color: colors.primary,
              ),
              const SizedBox(width: 6),
              Text(
                'Tap a photo to show it full-screen',
                style: GoogleFonts.outfit(
                  fontSize: 12,
                  color: colors.textSecondary,
                ),
              ),
              const Spacer(),
              MediaPickPhotoButton(
                onPhotoPicked: (path) {
                  DisplaySyncService.instance.setLivePhoto(path);
                },
              ),
            ],
          ),
        ] else if (_activeTab == _MediaTab.videos) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.videocam_outlined, size: 16, color: colors.primary),
              const SizedBox(width: 6),
              Text(
                'Tap a video to play it full-screen',
                style: GoogleFonts.outfit(
                  fontSize: 12,
                  color: colors.textSecondary,
                ),
              ),
              const Spacer(),
              GlassButton(
                icon: const Icon(Icons.video_library_outlined, size: 14),
                label: 'Pick Video…',
                isPrimary: true,
                onPressed: _pickAndPlayVideo,
              ),
            ],
          ),
        ],

        const SizedBox(height: 10),

        // ── Content area ──────────────────────────────────────────────
        Expanded(
          child: switch (_activeTab) {
            _MediaTab.templates =>
              _showLogos
                  ? const MediaLogoDeck()
                  : MediaLibraryGrid(onRefresh: widget.onRefresh),
            _MediaTab.photos => const MediaPhotosGrid(),
            _MediaTab.videos => const MediaVideosGrid(),
          },
        ),
      ],
    );
  }
}
