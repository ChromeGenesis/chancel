import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/display_theme_renderer.dart';
import '../../widgets/glass_widgets.dart';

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
                fontSize: DisplayThemeRenderer.getSlideLabelSize(
                  calculatedHeaderSize,
                ),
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
        // Collapse + parse happens once per slide payload via
        // DisplayThemeRenderer.collapseAndParseLyrics (shared with the
        // live-monitor preview). Consecutive duplicate lines collapse to
        // one row with a ×N badge so vamps don't fill the screen; sing
        // order still follows the expanded payload lines.
        ...DisplayThemeRenderer.collapseAndParseLyrics(songSlide.lines).map((run) {
          final line = run.line;
          final parsed = run.parsed;
          final showSub = theme.showTranslation && parsed.hasTranslation;
          final primaryText = theme.showTranslation
              ? (parsed.hasTranslation ? parsed.primary : line)
              : parsed.primary;
          final repeatSize = DisplayThemeRenderer.getRepeatBadgeSize(
            calculatedBodySize,
          );

          return Padding(
            padding: EdgeInsets.symmetric(vertical: showSub ? 3.0 : 4.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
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
                      SizedBox(width: repeatSize * 0.5),
                      // No container — just the count itself, large enough to
                      // read from the back rows and spaced well clear of the
                      // lyric so "I love You ×3" reads as lyric + footnote.
                      Text(
                        '×${run.count}',
                        style: DisplayThemeRenderer.getTextStyle(
                          fontSize: repeatSize,
                          fontWeight: FontWeight.w900,
                          color: DisplayThemeRenderer.getHeaderColor(state),
                          fontFamily: theme.fontFamily,
                        ),
                      ),
                    ],
                  ],
                ),
                if (showSub) ...[
                  const SizedBox(height: 3),
                  Text(
                    parsed.translation!,
                    textAlign: TextAlign.center,
                    style: DisplayThemeRenderer.getTextStyle(
                      fontSize:
                          DisplayThemeRenderer.getLyricTranslationSize(
                            calculatedBodySize,
                          ),
                      fontWeight: FontWeight.w600,
                      color: DisplayThemeRenderer.getHeaderColor(
                        state,
                      ).withAlpha(235),
                      fontFamily: theme.fontFamily,
                      lineHeight: 1.25,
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
            // Was a hardcoded 15 px — invisible from the back rows, so the
            // congregation could not tell which song was on screen.
            fontSize: DisplayThemeRenderer.getSongFooterSize(
              calculatedBodySize,
            ),
            letterSpacing: 2,
            color: Colors.white70,
          ),
        ),
      ],
    );
  }
}
