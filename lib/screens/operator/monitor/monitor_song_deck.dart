import 'package:flutter/material.dart';

import '../../../../models/models.dart';
import '../../../../services/display_sync.dart';
import '../../../../services/song_arrangement_service.dart';
import '../../../../services/song_engine.dart';
import '../../../../services/theme_service.dart';
import '../../../../widgets/glass_widgets.dart';

/// Song lyrics navigation transport deck for the operator monitor.
class MonitorSongDeck extends StatelessWidget {
  final DisplaySyncService displaySync;
  final DisplayState state;

  const MonitorSongDeck({
    super.key,
    required this.displaySync,
    required this.state,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final song = state.activeSongSlide!;
    final nextSlide = _nextSlide(song);

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.music_note, size: 13, color: colors.goldPrimary),
                const SizedBox(width: 5),
                const SectionLabel(
                  'SONG LYRICS',
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ],
            ),
            Flexible(
              child: Text(
                song.songTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OutfitStyle.get(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: colors.goldPrimary,
                ),
              ),
            ),
          ],
        ),

        // Live text snippet plus a quiet peek at the slide Next will show.
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              song.lines.join(' '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: OutfitStyle.get(
                fontSize: 10,
                color: colors.textMuted,
                fontStyle: FontStyle.italic,
              ),
            ),
            if (nextSlide != null) ...[
              const SizedBox(height: 3),
              Row(
                children: [
                  Text(
                    'NEXT',
                    style: OutfitStyle.get(
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                      color: colors.goldPrimary,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      nextSlide.lines.join(' '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OutfitStyle.get(
                        fontSize: 9,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),

        // Stepper Navigation
        Row(
          children: [
            Expanded(
              child: GlassButton(
                icon: const Icon(Icons.arrow_back, size: 13),
                label: 'Prev Slide',
                padding: const EdgeInsets.symmetric(vertical: 6),
                fontSize: 10,
                onPressed: displaySync.prevSongSlide,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                '${song.slideIndex + 1}/${song.totalSlides}',
                style: FiraCodeStyle.get(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: colors.goldPrimary,
                ),
              ),
            ),
            Expanded(
              child: GlassButton(
                icon: const Icon(Icons.arrow_forward, size: 13),
                label: 'Next Slide',
                padding: const EdgeInsets.symmetric(vertical: 6),
                fontSize: 10,
                isPrimary: true,
                onPressed: displaySync.nextSongSlide,
              ),
            ),
          ],
        ),
      ],
    );
  }

  LiveSongSlidePayload? _nextSlide(LiveSongSlidePayload song) {
    final item = SongEngine.instance.getSongById(song.songId);
    if (item == null) return null;
    final slides = SongArrangementService.instance.slides(
      item,
      maxLinesPerSlide: state.theme.slideLines,
    );
    final index = slides.indexWhere(
      (slide) => slide.slideIndex == song.slideIndex,
    );
    if (index < 0 || index + 1 >= slides.length) return null;
    return slides[index + 1];
  }
}
