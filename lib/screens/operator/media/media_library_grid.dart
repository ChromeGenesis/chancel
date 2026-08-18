import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/display_theme_renderer.dart';
import '../../../services/media_engine.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';
import '../../../widgets/slide_editor_modal.dart';

/// Grid of announcements and custom text slides.
class MediaLibraryGrid extends StatelessWidget {
  final VoidCallback onRefresh;

  const MediaLibraryGrid({super.key, required this.onRefresh});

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
