import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/display_theme_renderer.dart';
import 'text_style_cache.dart';

/// The projected song-slide header: which section is on screen, and where the
/// song is in its slides.
///
/// Shared by the projector and the operator's live-monitor preview. The
/// preview's whole promise is that it is the projector output, and a second
/// copy of this layout is how that promise breaks.
class SongSlideHeader extends StatelessWidget {
  final DisplayState state;
  final double calculatedHeaderSize;

  /// Caption scale of the caller's stage, already scaled by the caller for
  /// the projector or the 0.375x preview stage.
  final double calculatedSubSize;

  /// Routes every size through DisplayThemeRenderer's preview-aware variants.
  final bool isPreview;

  const SongSlideHeader({
    super.key,
    required this.state,
    required this.calculatedHeaderSize,
    required this.calculatedSubSize,
    this.isPreview = false,
  });

  @override
  Widget build(BuildContext context) {
    final slide = state.activeSongSlide;
    if (slide == null) return const SizedBox.shrink();
    final theme = state.theme;
    final headerColor = DisplayThemeRenderer.getHeaderColor(state);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.music_note, color: headerColor, size: isPreview ? 12 : 24),
        const SizedBox(width: 8),
        Text(
          // A paginated section continues as "CHORUS (CONT.)" — see
          // [LiveSongSlidePayload.displaySectionName].
          slide.displaySectionName.toUpperCase(),
          style: DisplayThemeRenderer.getTextStyle(
            fontSize: DisplayThemeRenderer.getSlideLabelSize(
              calculatedHeaderSize,
              isPreview: isPreview,
            ),
            fontWeight: FontWeight.w800,
            color: headerColor,
            fontFamily: theme.fontFamily,
            isPreview: isPreview,
          ),
        ),
        if (slide.totalSlides > 1) ...[
          const SizedBox(width: 10),
          // "Slide 2 of 3", never "2/3": a bare counter butted against the
          // section name read as one number — "VERSE 11/2" — on the projector.
          Text(
            'Slide ${slide.slideIndex + 1} of ${slide.totalSlides}',
            style: FiraCodeStyle.get(
              fontSize: calculatedSubSize * 0.8,
              color: headerColor.withAlpha(153),
            ),
          ),
        ],
      ],
    );
  }
}

/// The projected lyric body: one row per lyric line, with the operator's
/// translation rendered under it as a parenthesised gloss.
///
/// Shared by the projector and the live-monitor preview for the same reason
/// as [SongSlideHeader] — and so the translation treatment cannot be fixed on
/// one surface and forgotten on the other.
class SongLyricLines extends StatelessWidget {
  final DisplayState state;
  final double calculatedBodySize;
  final bool isPreview;

  const SongLyricLines({
    super.key,
    required this.state,
    required this.calculatedBodySize,
    this.isPreview = false,
  });

  @override
  Widget build(BuildContext context) {
    final slide = state.activeSongSlide;
    if (slide == null) return const SizedBox.shrink();
    final theme = state.theme;
    final leftAligned = theme.lyricAlignmentEnum == DisplayLyricAlignment.left;
    final textAlign = leftAligned ? TextAlign.left : TextAlign.center;

    // The projector stage has room for a couple more pixels of air around each
    // row than the 0.375x preview stage.
    final rowPad = isPreview ? 1.0 : 3.0;
    final rowPadPlain = isPreview ? 1.5 : 4.0;
    final translationGap = isPreview ? 1.0 : 3.0;
    final lineHeight = isPreview ? 1.2 : 1.25;
    final translationLineHeight = isPreview ? 1.15 : 1.25;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: leftAligned
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        // Collapse + parse happens once per slide payload via
        // DisplayThemeRenderer.collapseAndParseLyrics. Consecutive duplicate
        // lines collapse to one row with a xN badge so vamps don't fill the
        // screen; sing order still follows the expanded payload lines.
        ...DisplayThemeRenderer.collapseAndParseLyrics(slide.lines).map((run) {
          final parsed = run.parsed;
          final showSub = theme.showTranslation && parsed.hasTranslation;
          final primaryText = theme.showTranslation
              ? (parsed.hasTranslation ? parsed.primary : run.line)
              : parsed.primary;
          final repeatSize = DisplayThemeRenderer.getRepeatBadgeSize(
            calculatedBodySize,
            isPreview: isPreview,
          );

          return Padding(
            padding: EdgeInsets.symmetric(
              vertical: showSub ? rowPad : rowPadPlain,
            ),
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
                        textAlign: textAlign,
                        style: DisplayThemeRenderer.getTextStyle(
                          fontSize: calculatedBodySize,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          fontFamily: theme.fontFamily,
                          lineHeight: lineHeight,
                          isPreview: isPreview,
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
                          isPreview: isPreview,
                        ),
                      ),
                    ],
                  ],
                ),
                if (showSub) ...[
                  SizedBox(height: translationGap),
                  // Parenthesised on purpose. A sung line in the local
                  // language with the English meaning under it is the whole
                  // point of the translation feature, and without brackets the
                  // two languages read as one run-on lyric — italic alone was
                  // not enough to separate them from the pews. Italic + the
                  // header colour keep it clearly secondary to the white
                  // lyric; the brackets say "this is the meaning".
                  Text(
                    '(${parsed.translation!})',
                    textAlign: textAlign,
                    style: DisplayThemeRenderer.getTextStyle(
                      fontSize: DisplayThemeRenderer.getLyricTranslationSize(
                        calculatedBodySize,
                        isPreview: isPreview,
                      ),
                      fontWeight: FontWeight.w600,
                      color: DisplayThemeRenderer.getHeaderColor(
                        state,
                      ).withAlpha(235),
                      fontFamily: theme.fontFamily,
                      lineHeight: translationLineHeight,
                      isPreview: isPreview,
                    ).copyWith(fontStyle: FontStyle.italic),
                  ),
                ],
              ],
            ),
          );
        }),
      ],
    );
  }
}
