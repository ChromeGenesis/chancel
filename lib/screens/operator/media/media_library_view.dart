import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../services/media_import_service.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';
import '../../../widgets/shared/lazy_indexed_stack.dart';
import '../../../widgets/shared/media_library_banners.dart';
import 'media_photos_grid.dart';
import 'media_tab_bar.dart';
import 'media_videos_grid.dart';

enum _MediaLibraryTab { photos, videos }

class MediaLibraryView extends StatefulWidget {
  final VoidCallback onRefresh;
  final ValueChanged<FocusNode?>? onActiveSearchFocusChanged;

  const MediaLibraryView({
    super.key,
    required this.onRefresh,
    this.onActiveSearchFocusChanged,
  });

  @override
  State<MediaLibraryView> createState() => _MediaLibraryViewState();
}

class _MediaLibraryViewState extends State<MediaLibraryView> {
  _MediaLibraryTab _activeTab = _MediaLibraryTab.photos;
  final FocusNode _photosFocus = FocusNode();
  final FocusNode _videosFocus = FocusNode();

  FocusNode get _activeFocus =>
      _activeTab == _MediaLibraryTab.photos ? _photosFocus : _videosFocus;

  void _selectTab(_MediaLibraryTab tab) {
    if (_activeTab == tab) return;
    setState(() => _activeTab = tab);
    widget.onActiveSearchFocusChanged?.call(_activeFocus);
  }

  @override
  void initState() {
    super.initState();
    widget.onActiveSearchFocusChanged?.call(_activeFocus);
  }

  @override
  void dispose() {
    _photosFocus.dispose();
    _videosFocus.dispose();
    super.dispose();
  }

  /// Multi-select photo import, in place.
  ///
  /// Files are referenced where they live rather than copied into app storage:
  /// a hundred-photo import must not duplicate a gigabyte of camera files into
  /// the app-data folder. The trade is that moving the folder later shows up as
  /// a missing file — which the library detects and relinks.
  Future<void> _pickPhoto() async {
    final files = await openFiles(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: 'Images',
          extensions: ['png', 'jpg', 'jpeg', 'webp', 'bmp'],
        ),
      ],
    );
    if (files.isEmpty || !mounted) return;
    await _runImport(files, mediaType: 'photo');
  }

  Future<void> _importVideo() async {
    final files = await openFiles(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: 'Videos',
          extensions: ['mp4', 'mov', 'avi', 'mkv', 'webm', 'wmv'],
        ),
      ],
    );
    if (files.isEmpty || !mounted) return;
    await _runImport(files, mediaType: 'video');
  }

  /// Runs one bulk import pass and reports what happened.
  ///
  /// The progress strip is the live signal; the snackbar is the summary, and
  /// it says out loud how many files were skipped as duplicates — silently
  /// importing 40 of 50 files is how an operator concludes the app is broken.
  Future<void> _runImport(
    List<XFile> files, {
    required String mediaType,
  }) async {
    final result = await MediaImportService.instance.importPaths(
      files.map((f) => f.path),
      mediaType: mediaType,
    );
    if (!mounted) return;

    final label = mediaType == 'photo' ? 'Photo' : 'Video';
    final skipped = result.duplicates > 0
        ? ' · ${result.duplicates} already in the library'
        : '';
    final failed = result.failed > 0
        ? ' · ${result.failed} could not be read'
        : '';

    GlassSnackbar.show(
      context,
      type: result.imported == 0 && result.failed > 0
          ? SnackType.error
          : SnackType.success,
      title: result.imported == 1
          ? '$label Imported'
          : '${result.imported} ${label}s Imported',
      message: 'Tap a card to display it live$skipped$failed',
    );
  }

  void _triggerPrimaryAction() {
    switch (_activeTab) {
      case _MediaLibraryTab.photos:
        _pickPhoto();
        break;
      case _MediaLibraryTab.videos:
        _importVideo();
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
                GlassTabBarShell(
                  children: [
                    MediaTabButton(
                      icon: Icons.photo_library_outlined,
                      label: 'Photos',
                      isActive: _activeTab == _MediaLibraryTab.photos,
                      onTap: () =>
                          setState(() => _selectTab(_MediaLibraryTab.photos)),
                    ),
                    MediaTabButton(
                      icon: Icons.videocam_outlined,
                      label: 'Videos',
                      isActive: _activeTab == _MediaLibraryTab.videos,
                      onTap: () =>
                          setState(() => _selectTab(_MediaLibraryTab.videos)),
                    ),
                  ],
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
                        'Photos and slides library. Ctrl+N imports several at once — duplicates are skipped.',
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
                        'Tap a video to broadcast full-screen; Ctrl+N imports several at once.',
                        style: OutfitStyle.get(
                          fontSize: 11.5,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 10),

                // ── Library state banners ─────────────────────────────────────
                // Import progress and "files are missing" both belong above
                // the grid on either tab: the operator needs them while the
                // cards they are looking at are the ones affected.
                const MediaImportProgressStrip(),
                const MediaMissingFilesBanner(),

                // ── Content area ──────────────────────────────────────────────
                Expanded(
                  child: LazyIndexedStack(
                    index: _activeTab.index,
                    children: [
                      MediaPhotosGrid(searchFocusNode: _photosFocus),
                      MediaVideosGrid(searchFocusNode: _videosFocus),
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
