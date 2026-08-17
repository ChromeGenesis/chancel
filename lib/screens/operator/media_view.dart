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
import '../../widgets/slide_editor_modal.dart';

class MediaView extends StatefulWidget {
  final VoidCallback onRefresh;

  const MediaView({super.key, required this.onRefresh});

  @override
  State<MediaView> createState() => _MediaViewState();
}

class _MediaViewState extends State<MediaView> {
  bool _showTemplates = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Tab toggle: the media library and the logo template deck are two
        // views over the same presentation assets.
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            GlassSegmentedControl<bool>(
              selectedValue: _showTemplates,
              children: {
                false: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.slideshow, size: 14),
                    SizedBox(width: 6),
                    Text('Media Library'),
                  ],
                ),
                true: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.auto_awesome, size: 14),
                    SizedBox(width: 6),
                    Text('Logo Templates'),
                  ],
                ),
              },
              onValueChanged: (v) => setState(() => _showTemplates = v),
            ),
            if (!_showTemplates)
              GlassButton(
                icon: const Icon(Icons.add, size: 14),
                label: 'New Custom Slide',
                isPrimary: true,
                onPressed: () {
                  SlideEditorModal.show(context, onSlideSaved: widget.onRefresh);
                },
              )
            else
              _PickPhotoButton(
                onPhotoPicked: (path) {
                  final displaySync = DisplaySyncService.instance;
                  displaySync.updateChurchLogo(
                    displaySync.state.churchLogo.copyWith(
                      template: 'photo',
                      imagePath: path,
                    ),
                  );
                  displaySync.showLogo();
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _showTemplates
              ? const _LogoDeck()
              : _MediaLibraryGrid(onRefresh: widget.onRefresh),
        ),
      ],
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

/// Grid of the six logo templates. Clicking a card switches the logo screen
/// to that template and puts it on the projector — same as pressing LOGO.
class _LogoDeck extends StatelessWidget {
  const _LogoDeck();

  @override
  Widget build(BuildContext context) {
    final displaySync = DisplaySyncService.instance;
    final state = displaySync.state;
    final colors = context.colors;
    final isLogoLive =
        state.isLive &&
        state.contentType == ContentType.logo &&
        !state.isBlack &&
        !state.isClear;

    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.15,
      ),
      itemCount: kLogoTemplates.length,
      itemBuilder: (ctx, idx) {
        final t = kLogoTemplates[idx];
        final isActive = state.churchLogo.template == t.id && isLogoLive;
        final noPhoto = t.id == 'photo' && !state.churchLogo.hasPhoto;

        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () {
              displaySync.updateChurchLogo(
                state.churchLogo.copyWith(template: t.id),
              );
              displaySync.showLogo();
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.surface.withAlpha(context.isDark ? 120 : 180),
                borderRadius: BorderRadius.circular(14),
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
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : [
                        BoxShadow(
                          color: Colors.black.withAlpha(90),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(t.icon, size: 15, color: colors.goldPrimary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          t.label.toUpperCase(),
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.bold,
                            fontSize: 10,
                            letterSpacing: 0.4,
                            color: Colors.white,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isActive)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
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
                  const SizedBox(height: 4),
                  // Live preview of the template on a dark projector canvas.
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFF111827), Color(0xFF030712)],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                        borderRadius: BorderRadius.all(Radius.circular(10)),
                      ),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: ChurchLogoView(
                              logo: state.churchLogo.copyWith(
                                template: t.id,
                              ),
                              fontFamily: state.theme.fontFamily,
                              nameFontSize: 16,
                              taglineFontSize: 6.5,
                              emblemSize: 30,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    noPhoto
                        ? 'No photo set — use Choose Photo'
                        : t.description,
                    style: GoogleFonts.outfit(
                      fontSize: 9.5,
                      color: noPhoto
                          ? colors.goldPrimary
                          : colors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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

/// The original media library grid (backgrounds & announcement slides).
class _MediaLibraryGrid extends StatelessWidget {
  final VoidCallback onRefresh;

  const _MediaLibraryGrid({required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    final displaySync = DisplaySyncService.instance;
    final mediaEngine = MediaEngine.instance;
    final colors = context.colors;
    final list = mediaEngine.mediaList;

    return Column(
      children: [
        Row(
          children: [
            Icon(Icons.slideshow, size: 18, color: colors.primary),
            const SizedBox(width: 8),
            Text(
              'Sanctuary Backgrounds & Announcement Slides (${list.length})',
              style: GoogleFonts.outfit(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: colors.foreground,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.3,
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
                    padding: const EdgeInsets.all(12),
                    decoration: bgDec.copyWith(
                      borderRadius: BorderRadius.circular(14),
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
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : [
                              BoxShadow(
                                color: Colors.black.withAlpha(90),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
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
                                    fontSize: 12,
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
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF10B981),
                                    borderRadius: BorderRadius.circular(4),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(
                                          0xFF10B981,
                                        ).withAlpha(120),
                                        blurRadius: 6,
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                    'LIVE',
                                    style: GoogleFonts.outfit(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.black,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (media.titleText != null &&
                              media.titleText!.isNotEmpty)
                            Text(
                              media.titleText!,
                              textAlign: TextAlign.center,
                              style: GoogleFonts.outfit(
                                color: const Color(0xFFFBBF24),
                                fontSize: 12,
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
                                label: 'BG Only',
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                fontSize: 10,
                                onPressed: () => displaySync.setBackground(
                                  media.cssBackground ?? '',
                                ),
                              ),
                              GlassIconButton(
                                icon: Icons.edit,
                                size: 26,
                                iconSize: 13,
                                tooltip: 'Edit Slide Text',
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
          ),
        ),
      ],
    );
  }
}
