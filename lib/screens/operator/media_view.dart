import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/models.dart';
import '../../services/display_sync.dart';
import '../../services/display_theme_renderer.dart';
import '../../services/logo_photo_picker.dart';
import '../../services/logo_templates.dart';
import '../../services/media_engine.dart';
import '../../services/theme_service.dart';
import '../../widgets/church_logo_view.dart';
import '../../widgets/glass_widgets.dart';
import '../../widgets/logo_editor_modal.dart';
import '../../widgets/slide_editor_modal.dart';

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

  /// Attaches a picked photo to the currently-applied template card — and
  /// only that card. Every template owns its own photo, so a photo chosen
  /// while on Blank stays on Blank (it never leaks onto Church Photo).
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
              _TabBtn(
                icon: Icons.dashboard_outlined,
                label: 'Templates',
                isActive: _activeTab == _MediaTab.templates,
                onTap: () => setState(() => _activeTab = _MediaTab.templates),
              ),
              _TabBtn(
                icon: Icons.photo_library_outlined,
                label: 'Photos',
                isActive: _activeTab == _MediaTab.photos,
                onTap: () => setState(() => _activeTab = _MediaTab.photos),
              ),
              _TabBtn(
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
              // Internal sub-toggle for Logos / Slides
              _SubToggle(
                showLogos: _showLogos,
                onChanged: (v) => setState(() => _showLogos = v),
              ),
              const Spacer(),
              if (_showLogos)
                _PickPhotoButton(onPhotoPicked: _attachPhotoToActive)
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
              _PickPhotoButton(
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
                  ? const _LogoDeck()
                  : _MediaLibraryGrid(onRefresh: widget.onRefresh),
            _MediaTab.photos => const _PhotosGrid(),
            _MediaTab.videos => const _VideosGrid(),
          },
        ),
      ],
    );
  }

  Future<void> _pickAndPlayVideo() async {
    final file = await openFile(
      acceptedTypeGroups: [
        XTypeGroup(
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
}

// ── Tab button (used in the top bar) ──────────────────────────────────────

class _TabBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _TabBtn({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isActive
                ? colors.primary.withAlpha(context.isDark ? 40 : 50)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isActive
                  ? colors.primary.withAlpha(120)
                  : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: isActive ? colors.primary : colors.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: GoogleFonts.outfit(
                  fontSize: 13,
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                  color: isActive ? colors.primary : colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Sub-toggle for Logos / Slides inside Templates tab ────────────────────

class _SubToggle extends StatelessWidget {
  final bool showLogos;
  final ValueChanged<bool> onChanged;

  const _SubToggle({required this.showLogos, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.surface.withAlpha(context.isDark ? 60 : 90),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _SubToggleBtn(
            icon: Icons.auto_awesome,
            label: 'Logos',
            isActive: showLogos,
            onTap: () => onChanged(true),
          ),
          _SubToggleBtn(
            icon: Icons.slideshow,
            label: 'Slides',
            isActive: !showLogos,
            onTap: () => onChanged(false),
          ),
        ],
      ),
    );
  }
}

class _SubToggleBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _SubToggleBtn({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? colors.primary.withAlpha(30) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: isActive ? colors.primary : colors.textSecondary,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: GoogleFonts.outfit(
                fontSize: 12,
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                color: isActive ? colors.primary : colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small button that opens the native image picker for the church photo.
class _PickPhotoButton extends StatelessWidget {
  final ValueChanged<String> onPhotoPicked;

  const _PickPhotoButton({required this.onPhotoPicked});

  @override
  Widget build(BuildContext context) {
    return GlassButton(
      icon: const Icon(Icons.photo_library_outlined, size: 14),
      label: 'Choose Photo…',
      isPrimary: true,
      onPressed: () async {
        final path = await pickAndStoreLogoPhoto();
        if (path != null) onPhotoPicked(path);
      },
    );
  }
}

// ── Photos Grid ───────────────────────────────────────────────────────────

/// Simple grid that picks a photo and sends it straight to the projector.
class _PhotosGrid extends StatefulWidget {
  const _PhotosGrid();

  @override
  State<_PhotosGrid> createState() => _PhotosGridState();
}

class _PhotosGridState extends State<_PhotosGrid> {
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

// ── Videos Grid ───────────────────────────────────────────────────────────

/// Grid of recently-played videos. Tap to send to the projector.
class _VideosGrid extends StatefulWidget {
  const _VideosGrid();

  @override
  State<_VideosGrid> createState() => _VideosGridState();
}

class _VideosGridState extends State<_VideosGrid> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  final List<String> _recentVideos = [];

  @override
  void initState() {
    super.initState();
    _displaySync.addListener(_onStateChanged);
    if (_displaySync.state.activeVideoPath.isNotEmpty) {
      _recentVideos.add(_displaySync.state.activeVideoPath);
    }
  }

  @override
  void dispose() {
    _displaySync.removeListener(_onStateChanged);
    super.dispose();
  }

  void _onStateChanged() {
    final path = _displaySync.state.activeVideoPath;
    if (path.isNotEmpty && !_recentVideos.contains(path)) {
      setState(() => _recentVideos.insert(0, path));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final currentVideo = _displaySync.state.activeVideoPath;

    if (_recentVideos.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.videocam_outlined,
              size: 48,
              color: colors.textSecondary.withAlpha(80),
            ),
            const SizedBox(height: 12),
            Text(
              'No videos yet',
              style: GoogleFonts.outfit(
                fontSize: 14,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Click "Pick Video" above to choose one',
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
        crossAxisCount: 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.5,
      ),
      itemCount: _recentVideos.length,
      itemBuilder: (ctx, idx) {
        final path = _recentVideos[idx];
        final isLive = currentVideo == path;
        final fileName = path.split(Platform.pathSeparator).last;
        final state = _displaySync.state;
        final posMs = isLive ? state.videoPositionMs : 0;
        final durMs = isLive ? state.videoDurationMs : 0;
        final progress = durMs > 0 ? (posMs / durMs).clamp(0.0, 1.0) : 0.0;

        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () {
              if (isLive) {
                _displaySync.toggleVideoPlay();
              } else {
                _displaySync.setLiveVideo(path);
              }
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.surface.withAlpha(context.isDark ? 120 : 180),
                borderRadius: BorderRadius.circular(12),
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
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Top row: File name & Live Badge
                  Row(
                    children: [
                      Icon(
                        Icons.videocam,
                        size: 14,
                        color: isLive ? colors.primary : colors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          fileName,
                          style: GoogleFonts.outfit(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isLive) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: state.isVideoPlaying
                                ? const Color(0xFF10B981)
                                : Colors.amber,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            state.isVideoPlaying ? 'PLAYING' : 'PAUSED',
                            style: GoogleFonts.outfit(
                              fontSize: 7.5,
                              fontWeight: FontWeight.w900,
                              color: Colors.black,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),

                  // Center: Play / Pause & Controls
                  if (isLive)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.replay),
                          iconSize: 18,
                          tooltip: 'Restart from beginning',
                          color: colors.textSecondary,
                          onPressed: _displaySync.restartVideo,
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: _displaySync.toggleVideoPlay,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: colors.primary,
                              shape: BoxShape.circle,
                              boxShadow: state.isVideoPlaying
                                  ? [
                                      BoxShadow(
                                        color: colors.primary.withAlpha(120),
                                        blurRadius: 10,
                                        offset: const Offset(0, 2),
                                      ),
                                    ]
                                  : [],
                            ),
                            child: Icon(
                              state.isVideoPlaying
                                  ? Icons.pause
                                  : Icons.play_arrow,
                              size: 20,
                              color: Colors.black,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(Icons.stop),
                          iconSize: 18,
                          tooltip: 'Stop & Take off air',
                          color: colors.roseDanger,
                          onPressed: _displaySync.stopVideo,
                        ),
                      ],
                    )
                  else
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.play_circle_outline,
                          size: 36,
                          color: colors.textSecondary,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Click to Play',
                          style: GoogleFonts.outfit(
                            fontSize: 10,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),

                  // Bottom: Progress bar & duration (for live card) or spacer
                  if (isLive && durMs > 0)
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 3,
                            backgroundColor: colors.border.withAlpha(40),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              colors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              Duration(
                                milliseconds: posMs,
                              ).toString().split('.').first.substring(2),
                              style: GoogleFonts.firaCode(
                                fontSize: 8.5,
                                color: colors.textSecondary,
                              ),
                            ),
                            Text(
                              Duration(
                                milliseconds: durMs,
                              ).toString().split('.').first.substring(2),
                              style: GoogleFonts.firaCode(
                                fontSize: 8.5,
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    )
                  else
                    const SizedBox(height: 4),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ── Logo Deck ─────────────────────────────────────────────────────────────

class _LogoDeck extends StatefulWidget {
  const _LogoDeck();

  @override
  State<_LogoDeck> createState() => _LogoDeckState();
}

class _LogoDeckState extends State<_LogoDeck> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  final LogoTemplateStore _store = LogoTemplateStore.instance;

  @override
  void initState() {
    super.initState();
    _displaySync.addListener(_onSyncChanged);
    _store.addListener(_onSyncChanged);
  }

  @override
  void dispose() {
    _displaySync.removeListener(_onSyncChanged);
    _store.removeListener(_onSyncChanged);
    super.dispose();
  }

  void _onSyncChanged() {
    if (mounted) setState(() {});
  }

  bool get _isLogoLive {
    final state = _displaySync.state;
    return state.isLive &&
        state.contentType == ContentType.logo &&
        !state.isBlack &&
        !state.isClear;
  }

  void _apply(ChurchLogoInfo logo) {
    _displaySync.updateChurchLogo(logo);
    _displaySync.showLogo();
  }

  Future<void> _edit(ChurchLogoInfo logo) async {
    final isBuiltIn = logo.id.startsWith('tpl-');
    final style = logoTemplateById(logo.template);
    await LogoEditorModal.show(
      context,
      initialLogo: logo,
      title: isBuiltIn ? 'Edit ${style.label}' : 'Edit ${logo.name}',
      onSave: (edited) async {
        await _store.updateTemplate(edited);
        _apply(edited);
      },
    );
  }

  Future<void> _delete(ChurchLogoInfo logo) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withAlpha(180),
      builder: (ctx) => AlertDialog(
        backgroundColor: ctx.colors.surface,
        title: Text(
          'Delete "${logo.name}"?',
          style: GoogleFonts.outfit(fontSize: 15, color: ctx.colors.foreground),
        ),
        content: Text(
          'This saved logo template will be removed. This cannot be undone.',
          style: GoogleFonts.outfit(
            fontSize: 12,
            color: ctx.colors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: GoogleFonts.outfit(fontSize: 12)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Delete',
              style: GoogleFonts.outfit(
                fontSize: 12,
                color: ctx.colors.roseDanger,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _store.deleteTemplate(logo.id);
    if (_displaySync.state.churchLogo.id == logo.id) {
      final next = _store.templates.isNotEmpty ? _store.templates.first : null;
      if (next != null) _apply(next);
    }
  }

  Future<void> _createNewTemplate() async {
    final active =
        _store.byId(_displaySync.state.churchLogo.id) ??
        (_store.templates.isNotEmpty ? _store.templates.first : null);
    await LogoEditorModal.show(
      context,
      initialLogo: active ?? ChurchLogoInfo(),
      title: 'New Logo Template',
      onSave: (logo) async {
        final saved = await _store.addTemplate(logo);
        _apply(saved);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_store.isLoaded) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    final state = _displaySync.state;
    final templates = _store.templates;
    final isLogoLive = _isLogoLive;

    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.0,
      ),
      itemCount: templates.length + 1,
      itemBuilder: (ctx, idx) {
        if (idx < templates.length) {
          final tpl = templates[idx];
          final style = logoTemplateById(tpl.template);
          final isActive = state.churchLogo.id == tpl.id && isLogoLive;
          final isBuiltIn = tpl.id.startsWith('tpl-');
          final noPhoto = tpl.template == 'photo' && !tpl.hasPhoto;
          final blankWithPhoto = tpl.template == 'blank' && tpl.hasPhoto;
          return _TemplateCard(
            label: isBuiltIn ? style.label : tpl.name,
            icon: style.icon,
            description: noPhoto
                ? 'No photo'
                : blankWithPhoto
                ? 'Photo, no text'
                : style.description,
            noPhoto: noPhoto,
            isActive: isActive,
            badge: isBuiltIn ? null : 'CUSTOM',
            preview: ChurchLogoView(
              logo: tpl,
              fontFamily: state.theme.fontFamily,
              nameFontSize: 14,
              taglineFontSize: 5.5,
              emblemSize: 26,
            ),
            onTap: () => _apply(tpl),
            onEdit: () => _edit(tpl),
            onDelete: isBuiltIn ? null : () => _delete(tpl),
          );
        }

        return _NewTemplateCard(onTap: _createNewTemplate);
      },
    );
  }
}

// ── Template card (compact) ───────────────────────────────────────────────

class _TemplateCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final String description;
  final bool noPhoto;
  final bool isActive;
  final Widget preview;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;
  final String? badge;

  const _TemplateCard({
    required this.label,
    required this.icon,
    required this.description,
    required this.isActive,
    required this.preview,
    required this.onTap,
    required this.onEdit,
    this.onDelete,
    this.noPhoto = false,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: colors.surface.withAlpha(context.isDark ? 120 : 180),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isActive
                  ? colors.primary
                  : colors.border.withAlpha(context.isDark ? 45 : 25),
              width: isActive ? 2.0 : 1.0,
            ),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: colors.primary.withAlpha(90),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : [],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header row: icon, label, badges, actions
              Row(
                children: [
                  Icon(icon, size: 12, color: colors.goldPrimary),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      label.toUpperCase(),
                      style: GoogleFonts.outfit(
                        fontWeight: FontWeight.bold,
                        fontSize: 9,
                        letterSpacing: 0.3,
                        color: Colors.white,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (badge != null) _Badge(text: badge!),
                  if (isActive) const _LiveBadge(),
                  GestureDetector(
                    onTap: onEdit,
                    child: Icon(
                      Icons.edit_outlined,
                      size: 11,
                      color: Colors.white54,
                    ),
                  ),
                  if (onDelete != null) ...[
                    const SizedBox(width: 2),
                    GestureDetector(
                      onTap: onDelete,
                      child: Icon(
                        Icons.delete_outline,
                        size: 11,
                        color: colors.roseDanger.withAlpha(200),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              // Preview
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF111827), Color(0xFF030712)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    borderRadius: BorderRadius.all(Radius.circular(8)),
                  ),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: preview,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: GoogleFonts.outfit(
                  fontSize: 8.5,
                  color: noPhoto ? colors.goldPrimary : colors.textSecondary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewTemplateCard extends StatelessWidget {
  final VoidCallback onTap;

  const _NewTemplateCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: colors.surface.withAlpha(context.isDark ? 120 : 180),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.primary.withAlpha(90), width: 1.0),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(90),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: colors.primary.withAlpha(30),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.primary.withAlpha(90)),
                ),
                child: Icon(Icons.add, color: colors.primary, size: 18),
              ),
              const SizedBox(height: 8),
              Text(
                'NEW',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.bold,
                  fontSize: 9,
                  letterSpacing: 0.4,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 4),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: const Color(0xFF10B981),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        'LIVE',
        style: GoogleFonts.outfit(
          fontSize: 7,
          fontWeight: FontWeight.w900,
          color: Colors.black,
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String text;

  const _Badge({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 4),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(26),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: Colors.white.withAlpha(40)),
      ),
      child: Text(
        text,
        style: GoogleFonts.outfit(
          fontSize: 7,
          fontWeight: FontWeight.w900,
          color: Colors.white70,
        ),
      ),
    );
  }
}

// ── Media Library Grid (slides) ──────────────────────────────────────────

class _MediaLibraryGrid extends StatelessWidget {
  final VoidCallback onRefresh;

  const _MediaLibraryGrid({required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    final displaySync = DisplaySyncService.instance;
    final mediaEngine = MediaEngine.instance;
    final colors = context.colors;
    final list = mediaEngine.mediaList;

    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.2,
      ),
      itemCount: list.length,
      itemBuilder: (ctx, idx) {
        final media = list[idx];
        final isLive =
            displaySync.state.contentType == ContentType.media &&
            displaySync.state.activeMedia?.id == media.id;
        final bgDec = DisplayThemeRenderer.getDecorationForMedia(media);

        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => displaySync.setLiveMedia(media),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(10),
              decoration: bgDec.copyWith(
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
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            media.title,
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                              color: Colors.white,
                              shadows: const [
                                Shadow(
                                  color: Colors.black87,
                                  blurRadius: 4,
                                  offset: Offset(0, 1),
                                ),
                              ],
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isLive)
                          Container(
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
                      ],
                    ),
                    if (media.titleText != null && media.titleText!.isNotEmpty)
                      Text(
                        media.titleText!,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.outfit(
                          color: colors.goldPrimary,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          shadows: const [
                            Shadow(
                              color: Colors.black,
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        maxLines: 2,
                      ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        GlassButton(
                          label: 'BG',
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          fontSize: 9,
                          onPressed: () => displaySync.setBackground(
                            media.cssBackground ?? '',
                          ),
                        ),
                        GlassIconButton(
                          icon: Icons.edit,
                          size: 22,
                          iconSize: 11,
                          tooltip: 'Edit',
                          onPressed: () {
                            SlideEditorModal.show(
                              context,
                              existingSlide: media,
                              onSlideSaved: onRefresh,
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
