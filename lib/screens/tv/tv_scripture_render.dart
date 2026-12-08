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

    final verseColumn = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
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
            textAlign: TextAlign.center,
          )
        else
          Text(
            scripture.text,
            textAlign: TextAlign.center,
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
        final panelWidth = (constraints.maxWidth * 0.42)
            .clamp(calculatedBodySize * 3.4, calculatedBodySize * 5.2)
            .toDouble();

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
                child: _buildSpotlightPanel(activeSpotlight),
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
              child: _buildSpotlightPanel(activeSpotlight),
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
  Widget _buildSpotlightPanel(InterlinearWordData match) {
    final accent = DisplayThemeRenderer.getHeaderColor(state);
    final theme = state.theme;
    final body = calculatedBodySize;

    // Strong's definitions range from a few words to a small paragraph.
    // Step the size down before the text can turn into a wall of type.
    final definitionSize =
        body *
        (match.definition.length > 180
            ? 0.3
            : match.definition.length > 110
            ? 0.34
            : 0.38);

    Widget label(String text) => Text(
      text,
      textAlign: TextAlign.center,
      style: OutfitStyle.get(
        fontSize: body * 0.2,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.2,
        color: accent.withAlpha(210),
      ),
    );

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: body * 0.34,
        vertical: body * 0.3,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withAlpha(178),
        borderRadius: BorderRadius.circular(body * 0.22),
        border: Border.all(color: accent.withAlpha(160), width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(120),
            blurRadius: body * 0.42,
            offset: Offset(0, body * 0.12),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Identity first: the number and language tell the congregation
          // which word study this is before they read the Hebrew/Greek.
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                match.strongs.toUpperCase(),
                style: DisplayThemeRenderer.getTextStyle(
                  fontSize: body * 0.24,
                  fontWeight: FontWeight.w800,
                  color: kStrongsActiveGold,
                  fontFamily: 'Inter',
                  lineHeight: 1.1,
                  isPreview: isPreview,
                ),
              ),
              SizedBox(width: body * 0.2),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: body * 0.11,
                  vertical: body * 0.05,
                ),
                decoration: BoxDecoration(
                  color: accent.withAlpha(28),
                  borderRadius: BorderRadius.circular(body * 0.08),
                  border: Border.all(color: accent.withAlpha(90)),
                ),
                child: Text(
                  match.isHebrew ? 'HEBREW' : 'GREEK',
                  style: OutfitStyle.get(
                    fontSize: body * 0.13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: body * 0.2),

          // Original Hebrew/Greek word and its romanization. The original
          // stays the hero, but the transliteration is sized for the back
          // rows — it is the form most people can actually read out loud.
          Text(
            match.original,
            textAlign: TextAlign.center,
            style: NotoSansStyle.get(
              fontSize: body * 0.82,
              fontWeight: FontWeight.bold,
              color: accent,
              height: 1.15,
            ),
          ),
          if (match.transliteration.isNotEmpty) ...[
            SizedBox(height: body * 0.06),
            Text(
              match.transliteration,
              textAlign: TextAlign.center,
              style: DisplayThemeRenderer.getTextStyle(
                fontSize: body * 0.44,
                fontWeight: FontWeight.w800,
                color: accent.withAlpha(235),
                fontFamily: theme.fontFamily,
                lineHeight: 1.15,
                isPreview: isPreview,
              ),
            ),
          ],
          SizedBox(height: body * 0.16),
          Container(
            width: body * 2.2,
            height: 1.5,
            color: accent.withAlpha(90),
          ),
          SizedBox(height: body * 0.2),

          label('MEANING'),
          SizedBox(height: body * 0.07),
          Text(
            match.english.isEmpty ? '—' : match.english,
            textAlign: TextAlign.center,
            style: DisplayThemeRenderer.getTextStyle(
              fontSize: body * 0.42,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              fontFamily: theme.fontFamily,
              lineHeight: 1.2,
              isPreview: isPreview,
            ),
          ),

          if (match.definition.isNotEmpty) ...[
            SizedBox(height: body * 0.22),
            label('DEFINITION'),
            SizedBox(height: body * 0.07),
            Text(
              match.definition,
              textAlign: TextAlign.center,
              style: DisplayThemeRenderer.getTextStyle(
                fontSize: definitionSize,
                fontWeight: FontWeight.w500,
                color: Colors.white.withAlpha(225),
                fontFamily: theme.fontFamily,
                lineHeight: 1.35,
                isPreview: isPreview,
              ),
            ),
          ],

          if (match.parsing.isNotEmpty) ...[
            SizedBox(height: body * 0.16),
            label('PARSING'),
            SizedBox(height: body * 0.05),
            Text(
              match.parsing,
              textAlign: TextAlign.center,
              style: DisplayThemeRenderer.getTextStyle(
                fontSize: body * 0.16,
                fontWeight: FontWeight.w600,
                color: accent.withAlpha(200),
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
