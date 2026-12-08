import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/display_theme_renderer.dart';
import '../../widgets/glass_widgets.dart';

/// The "which translation is this?" label beside the scripture reference.
///
/// Bracketed inline text — `(KJV)` — sized just under the reference line.
/// This used to be a filled, bordered pill on the theory that a chip reads as
/// a label rather than as part of the reference; on the wall the box only
/// fenced off a three-letter abbreviation that the brackets already fence off,
/// and it left the reference line looking like two blocks instead of one
/// sentence. Kept at the reference's own slide-label scale (minus
/// [DisplayThemeRenderer.translationLabelScale]) so it still reads from the
/// back rows.
class _TranslationLabel extends StatelessWidget {
  final String label;
  final double fontSize;
  final Color accent;
  final String fontFamily;
  final bool isPreview;

  const _TranslationLabel({
    required this.label,
    required this.fontSize,
    required this.accent,
    required this.fontFamily,
    required this.isPreview,
  });

  @override
  Widget build(BuildContext context) {
    return Text(
      '(${label.toUpperCase()})',
      style: DisplayThemeRenderer.getTextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w800,
        // Full accent opacity — the dimmed withAlpha(200) variant lost
        // contrast against the bright radial background at distance.
        color: accent,
        fontFamily: fontFamily,
        lineHeight: 1.1,
        isPreview: isPreview,
      ),
    );
  }
}

/// Renders the active scripture for the TV projector. Also reused (with
/// [isPreview] = true) by the operator's live-monitor preview so both
/// surfaces — including Strong's interlinear and the lexicon spotlight —
/// always show exactly what the congregation sees.
class TvScriptureRender extends StatelessWidget {
  final DisplayState state;
  final double calculatedHeaderSize;
  final double calculatedBodySize;

  /// True when rendering inside the operator's live-monitor preview:
  /// uses lighter text shadows sized for the small pane.
  final bool isPreview;

  const TvScriptureRender({
    super.key,
    required this.state,
    required this.calculatedHeaderSize,
    required this.calculatedBodySize,
    this.isPreview = false,
  });

  @override
  Widget build(BuildContext context) {
    final scripture = state.activeScripture;
    if (scripture == null) return const SizedBox.shrink();
    final theme = state.theme;
    final leftAligned = theme.lyricAlignmentEnum == DisplayLyricAlignment.left;
    final textAlign = leftAligned ? TextAlign.left : TextAlign.center;
    final words = state.interlinearWords ?? const <InterlinearWordData>[];
    // Inline Strong's numbers render on every surface — including the
    // operator's live-monitor preview, which must mirror the projector
    // exactly (only the spotlight side-panel below is preview-skipped).
    final showInline = state.showInterlinear && words.isNotEmpty;
    final activeStrongs = showInline && state.activeStrongsId.isNotEmpty
        ? state.activeStrongsId.toUpperCase()
        : null;

    // Resolve the tapped Strong's number to its lexicon entry (only one can
    // be active at a time). When one is active the display switches to a
    // side-by-side layout: verse on the left, large lexicon panel on the
    // right — big enough to read from the back of the sanctuary.
    InterlinearWordData? spotlight;
    if (activeStrongs != null) {
      for (final w in words) {
        if (w.strongs.toUpperCase() == activeStrongs) {
          spotlight = w;
          break;
        }
      }
    }

    // A spotlight takes a fixed slice of the stage, so the verse itself has
    // to give a little room back. The inline Strong's numbers stay legible
    // because they scale with this local body size rather than the full
    // no-spotlight size.
    final verseBody = spotlight != null && !isPreview
        ? calculatedBodySize * 0.55
        : calculatedBodySize;
    // The study block must never shout over the verse it explains. Tie its
    // type scale to the verse body, not to the unscaled projector font.
    final panelBody = verseBody * 1.2;

    final verseColumn = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: leftAligned
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: leftAligned ? Alignment.centerLeft : Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                scripture.reference,
                textAlign: TextAlign.center,
                style: DisplayThemeRenderer.getTextStyle(
                  fontSize: calculatedHeaderSize,
                  fontWeight: FontWeight.bold,
                  color: DisplayThemeRenderer.getHeaderColor(state),
                  fontFamily: theme.fontFamily,
                  lineHeight: 1.1,
                  isPreview: isPreview,
                ),
              ),
              if (theme.showTranslation) ...[
                const SizedBox(width: 16),
                _TranslationLabel(
                  label: scripture.translation,
                  fontSize:
                      DisplayThemeRenderer.getSlideLabelSize(
                        calculatedHeaderSize,
                        isPreview: isPreview,
                      ) *
                      DisplayThemeRenderer.translationLabelScale,
                  accent: DisplayThemeRenderer.getHeaderColor(state),
                  fontFamily: theme.fontFamily,
                  isPreview: isPreview,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 28),

        // Verse text: normal or inline Strong's (shared renderer).
        if (showInline)
          StrongsInlineText(
            aligned: _alignedFor(scripture.text, words),
            baseStyle: DisplayThemeRenderer.getTextStyle(
              fontSize: verseBody,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              fontFamily: theme.fontFamily,
              lineHeight: 1.45,
              isPreview: isPreview,
            ),
            strongsOf: (w) => w.strongs,
            // The monitor pane is ~0.38× the projector; keep the numbers
            // legible there instead of shrinking them into noise. On the
            // stage the slightly smaller verse is offset by a larger
            // number ratio so the tappable ids still read from the pews.
            strongsFontSize: verseBody * (isPreview ? 0.55 : 0.45),
            activeStrongs: activeStrongs,
            textAlign: textAlign,
          )
        else
          Text(
            scripture.text,
            textAlign: textAlign,
            style: DisplayThemeRenderer.getTextStyle(
              fontSize: verseBody,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              fontFamily: theme.fontFamily,
              lineHeight: 1.38,
              isPreview: isPreview,
            ),
          ),
      ],
    );

    if (spotlight == null) return verseColumn;

    // In the small live-monitor preview the 274 px pane is too narrow for
    // a side-by-side layout — just show the verse so the operator gets a
    // readable thumbnail. The full spotlight panel only appears on the
    // projector / fullscreen preview.
    if (isPreview) return verseColumn;

    // Closures do not preserve promotion of the nullable local, so capture
    // the already-checked value once before constructing the responsive row.
    final activeSpotlight = spotlight;

    // Give the lexicon a deliberate share of the stage instead of letting
    // it size itself from its longest definition line. The old panel had
    // no width bound and, once a definition was added, squeezed the verse
    // until the whole slide was scaled down by ProjectionContentFit.
    return LayoutBuilder(
      builder: (context, constraints) {
        // Long verses need the width back. A dense chapter with inline
        // Strong's ids is the worst case for stage real estate.
        final panelShare = scripture.text.length > 300 ? 0.34 : 0.42;
        final panelWidth = constraints.maxWidth * panelShare;

        // Narrow fullscreen windows (or a future split view) stack the
        // panel under the verse. The projector at 1080p stays side by side.
        if (constraints.maxWidth < 1050) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              verseColumn,
              SizedBox(height: calculatedBodySize * 0.3),
              SizedBox(
                width: constraints.maxWidth,
                child: _buildSpotlightPanel(activeSpotlight, panelBody),
              ),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: verseColumn),
            SizedBox(width: calculatedBodySize * 0.34),
            SizedBox(
              width: panelWidth,
              child: _buildSpotlightPanel(activeSpotlight, panelBody),
            ),
          ],
        );
      },
    );
  }

  // (#91) Memoized alignInterlinear: re-splitting/re-aligning the verse on
  // every build is wasted work when the same scripture is re-rendered. The
  // cache is keyed on input identity, so new payloads always recompute.
  static String? _lastVerseText;
  static List<InterlinearWordData>? _lastWords;
  static List<AlignedInterlinearWord<InterlinearWordData>>? _lastAligned;

  static List<AlignedInterlinearWord<InterlinearWordData>> _alignedFor(
    String text,
    List<InterlinearWordData> words,
  ) {
    if (!identical(text, _lastVerseText) || !identical(words, _lastWords)) {
      _lastVerseText = text;
      _lastWords = words;
      _lastAligned = alignInterlinear(text, words, (w) => w.english);
    }
    return _lastAligned!;
  }

  /// Lexicon card for the spotlighted Strong's word.
  ///
  /// The panel used to stop after the gloss, so the definition the operator
  /// expects was never on the wall. It now carries the full meaning, with a
  /// size step for long definitions. Width is imposed by the caller so the
  /// verse keeps its own share of the stage.
  /// Word study for the spotlighted Strong's word, rebuilt for projection
  /// distance. There is no card, no label text and no Strong's id here: the
  /// highlighted number in the verse already identifies the word, and every
  /// pixel on the wall is spent on the romanized word, its gloss and the
  /// definition itself.
  Widget _buildSpotlightPanel(InterlinearWordData match, double panelBody) {
    final accent = DisplayThemeRenderer.getHeaderColor(state);
    final theme = state.theme;
    final body = panelBody;

    // Long definitions step down just enough to stay on one side of the
    // stage. Even the smallest step is larger than the old panel's title.
    final definitionSize =
        body *
        (match.definition.length > 180
            ? 0.44
            : match.definition.length > 110
            ? 0.48
            : 0.52);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: body * 0.08),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // The original script is context, not the read: keep it small and
          // quiet so the romanization below can carry the room.
          Text(
            match.original,
            textAlign: TextAlign.center,
            style: NotoSansStyle.get(
              fontSize: body * 0.46,
              fontWeight: FontWeight.w600,
              color: accent.withAlpha(170),
              height: 1.15,
            ),
          ),
          if (match.transliteration.isNotEmpty) ...[
            SizedBox(height: body * 0.06),
            Text(
              match.transliteration,
              textAlign: TextAlign.center,
              style: DisplayThemeRenderer.getTextStyle(
                fontSize: body * 1.05,
                fontWeight: FontWeight.w900,
                color: accent,
                fontFamily: theme.fontFamily,
                lineHeight: 1.1,
                isPreview: isPreview,
              ),
            ),
          ],
          SizedBox(height: body * 0.16),
          Text(
            match.english.isEmpty ? '—' : match.english,
            textAlign: TextAlign.center,
            style: DisplayThemeRenderer.getTextStyle(
              fontSize: body * 0.72,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              fontFamily: theme.fontFamily,
              lineHeight: 1.15,
              isPreview: isPreview,
            ),
          ),
          if (match.definition.isNotEmpty) ...[
            SizedBox(height: body * 0.18),
            Text(
              match.definition,
              textAlign: TextAlign.center,
              style: DisplayThemeRenderer.getTextStyle(
                fontSize: definitionSize,
                fontWeight: FontWeight.w600,
                color: Colors.white.withAlpha(235),
                fontFamily: theme.fontFamily,
                lineHeight: 1.3,
                isPreview: isPreview,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
