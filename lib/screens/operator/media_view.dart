import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/models.dart';
import '../../services/display_sync.dart';
import '../../services/display_theme_renderer.dart';
import '../../services/media_engine.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass_widgets.dart';
import '../../widgets/slide_editor_modal.dart';

class MediaView extends StatelessWidget {
  final VoidCallback onRefresh;

  const MediaView({super.key, required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    final displaySync = DisplaySyncService.instance;
    final mediaEngine = MediaEngine.instance;
    final isDark = context.isDark;
    final list = mediaEngine.mediaList;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Icon(Icons.slideshow, size: 18, color: Color(0xFFF59E0B)),
                const SizedBox(width: 8),
                Text(
                  'Sanctuary Backgrounds & Announcement Slides (${list.length})',
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
            GlassButton(
              icon: const Icon(Icons.add, size: 14),
              label: 'New Custom Slide',
              isPrimary: true,
              onPressed: () {
                SlideEditorModal.show(context, onSlideSaved: onRefresh);
              },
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
                            ? const Color(0xFFF59E0B)
                            : (isDark
                                  ? Colors.white.withAlpha(45)
                                  : Colors.black.withAlpha(25)),
                        width: isLive ? 2.0 : 1.0,
                      ),
                      boxShadow: isLive
                          ? [
                              BoxShadow(
                                color: const Color(0xFFF59E0B).withAlpha(90),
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
