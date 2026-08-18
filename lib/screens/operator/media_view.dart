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

import 'package:flutter/services.dart';
import '../../services/logo_photo_picker.dart';
import '../../services/media_engine.dart';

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

  /// Attaches a picked photo to the currently-applied template card or photos library.
  Future<void> _pickPhoto() async {
    final path = await pickAndStoreLogoPhoto();
    if (path == null || !mounted) return;

    if (_activeTab == _MediaTab.templates && _showLogos) {
      final store = LogoTemplateStore.instance;
      final displaySync = DisplaySyncService.instance;
      final active =
          store.byId(displaySync.state.churchLogo.id) ??
          (store.templates.isNotEmpty ? store.templates.first : null);
      if (active != null) {
        final updated = active.copyWith(imagePath: path);
        await store.updateTemplate(updated);
        displaySync.updateChurchLogo(updated);
        displaySync.showLogo();
      }
      MediaEngine.instance.addPhoto(path);
      if (mounted) {
        GlassSnackbar.show(
          context,
          type: SnackType.success,
          title: 'Emblem Photo Attached',
          message: 'Attached photo to active logo template.',
        );
      }
    } else {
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

  void _triggerPrimaryAction() {
    switch (_activeTab) {
      case _MediaTab.templates:
        if (_showLogos) {
          _pickPhoto();
        } else {
          SlideEditorModal.show(
            context,
            onSlideSaved: widget.onRefresh,
          );
        }
        break;
      case _MediaTab.photos:
        _pickPhoto();
        break;
      case _MediaTab.videos:
        _pickAndPlayVideo();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final (fabLabel, fabIcon, fabShortcut) = switch (_activeTab) {
      _MediaTab.templates => _showLogos
          ? ('Add Photo', Icons.add_photo_alternate_outlined, 'Ctrl+N')
          : ('New Slide', Icons.add, 'Ctrl+N'),
      _MediaTab.photos => ('Add Photo', Icons.add_photo_alternate_outlined, 'Ctrl+N'),
      _MediaTab.videos => ('Import Video', Icons.video_call_outlined, 'Ctrl+N'),
    };

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): _triggerPrimaryAction,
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
                        icon: Icons.dashboard_customize_outlined,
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

                // ── Context Header / Sub-toggles ──────────────────────────────
                if (_activeTab == _MediaTab.templates) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      MediaSubToggle(
                        showLogos: _showLogos,
                        onChanged: (v) => setState(() => _showLogos = v),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        _showLogos
                            ? 'Branded church identity & logo templates'
                            : 'Custom announcement and slide templates',
                        style: GoogleFonts.outfit(
                          fontSize: 11,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ] else if (_activeTab == _MediaTab.photos) ...[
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
                ] else if (_activeTab == _MediaTab.videos) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(Icons.videocam_outlined, size: 15, color: colors.primary),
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
                    _MediaTab.templates =>
                      _showLogos
                          ? const MediaLogoDeck()
                          : MediaLibraryGrid(onRefresh: widget.onRefresh),
                    _MediaTab.photos => const MediaPhotosGrid(),
                    _MediaTab.videos => const MediaVideosGrid(),
                  },
                ),
              ],
            ),

            // ── Floating Action Button (FAB) ─────────────────────────────────
            Positioned(
              right: 14,
              bottom: 14,
              child: _MediaFab(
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

/// Frosted Glass Floating Action Button with hover expansion, glow & shortcut badge
class _MediaFab extends StatefulWidget {
  final IconData icon;
  final String label;
  final String shortcut;
  final VoidCallback onPressed;

  const _MediaFab({
    required this.icon,
    required this.label,
    required this.shortcut,
    required this.onPressed,
  });

  @override
  State<_MediaFab> createState() => _MediaFabState();
}

class _MediaFabState extends State<_MediaFab> {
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
            color: _isHovered
                ? colors.textGold
                : colors.primary,
            borderRadius: BorderRadius.circular(21),
            border: Border.all(
              color: colors.primary,
              width: 1.2,
            ),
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
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                decoration: BoxDecoration(
                  color: Colors.black.withAlpha(45),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: Colors.black.withAlpha(50), width: 0.9),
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
