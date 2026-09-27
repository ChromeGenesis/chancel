import 'package:flutter/material.dart';
import '../../widgets/shared/text_style_cache.dart';

import '../../models/models.dart';
import '../../services/display_theme_renderer.dart';

class TvSongRender extends StatelessWidget {
  final DisplayState state;
  final double calculatedHeaderSize;
  final double calculatedSubSize;
  final double calculatedBodySize;

  const TvSongRender({
    super.key,
    required this.state,
    required this.calculatedHeaderSize,
    required this.calculatedSubSize,
    required this.calculatedBodySize,
  });

  @override
  Widget build(BuildContext context) {
    final songSlide = state.activeSongSlide;
    if (songSlide == null) return const SizedBox.shrink();
    final theme = state.theme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.music_note,
              color: DisplayThemeRenderer.getHeaderColor(state),
              size: 24,
            ),
            const SizedBox(width: 8),
            Text(
              songSlide.sectionName.toUpperCase(),
              style: DisplayThemeRenderer.getTextStyle(
                fontSize: calculatedSubSize,
                fontWeight: FontWeight.w800,
                color: DisplayThemeRenderer.getHeaderColor(state),
                fontFamily: theme.fontFamily,
              ),
            ),
            if (songSlide.totalSlides > 1) ...[
              const SizedBox(width: 10),
              Text(
                '${songSlide.slideIndex + 1}/${songSlide.totalSlides}',
                style: FiraCodeStyle.get(
                  fontSize: calculatedSubSize * 0.8,
                  color: DisplayThemeRenderer.getHeaderColor(
                    state,
                  ).withAlpha(153),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 24),
        // (#92) Parse lyric lines once per slide payload — shared with
        // getSongScale via DisplayThemeRenderer.parseLyricLines.
        // Consecutive duplicate lines collapse to one row with a ×N badge
        // so vamps don't fill the screen; sing order still follows the
        // expanded payload lines.
        ...SongSection.collapseRuns(songSlide.lines).map((run) {
          final line = run.line;
          final parsed = ParsedLyricLine.parse(line);
          final showSub = theme.showTranslation && parsed.hasTranslation;
          final primaryText = theme.showTranslation
              ? (parsed.hasTranslation ? parsed.primary : line)
              : parsed.primary;

          return Padding(
            padding: EdgeInsets.symmetric(vertical: showSub ? 3.0 : 4.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Flexible(
                      child: Text(
                        primaryText,
                        textAlign: TextAlign.center,
                        style: DisplayThemeRenderer.getTextStyle(
                          fontSize: calculatedBodySize,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          fontFamily: theme.fontFamily,
                          lineHeight: 1.25,
                        ),
                      ),
                    ),
                    if (run.count > 1) ...[
                      const SizedBox(width: 10),
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: DisplayThemeRenderer.getHeaderColor(
                              state,
                            ).withAlpha(160),
                          ),
                        ),
                        child: Text(
                          '×${run.count}',
                          style: DisplayThemeRenderer.getTextStyle(
                            fontSize: (calculatedBodySize * 0.45).clamp(
                              14.0,
                              40.0,
                            ),
                            fontWeight: FontWeight.bold,
                            color: DisplayThemeRenderer.getHeaderColor(state),
                            fontFamily: theme.fontFamily,
                            lineHeight: 1.2,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (showSub) ...[
                  const SizedBox(height: 2),
                  Text(
                    parsed.translation!,
                    textAlign: TextAlign.center,
                    style: DisplayThemeRenderer.getTextStyle(
                      fontSize: (calculatedBodySize * 0.58).clamp(16.0, 50.0),
                      fontWeight: FontWeight.w500,
                      color: DisplayThemeRenderer.getHeaderColor(
                        state,
                      ).withAlpha(220),
                      fontFamily: theme.fontFamily,
                      lineHeight: 1.2,
                    ).copyWith(fontStyle: FontStyle.italic),
                  ),
                ],
              ],
            ),
          );
        }),
        const SizedBox(height: 16),
        Text(
          '${songSlide.songTitle} • ${songSlide.songArtist}',
          style: OutfitStyle.get(
            fontSize: 15,
            letterSpacing: 2,
            color: Colors.white38,
          ),
        ),
      ],
    );
  }
}
