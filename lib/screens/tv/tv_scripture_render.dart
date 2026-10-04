import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/models.dart';
import '../../services/display_theme_renderer.dart';
import '../../widgets/glass_widgets.dart';

/// The "which translation is this?" badge beside the scripture reference.
///
/// Rendered as a filled pill rather than dimmed inline text: on a projector
/// the congregation has to identify the translation from the back rows, and
/// a low-alpha run of text next to a bright bold reference reads as part of
/// the reference rather than as a label of its own.
class _TranslationBadge extends StatelessWidget {
  final String label;
  final double fontSize;
  final Color accent;
  final String fontFamily;
  final bool isPreview;

  const _TranslationBadge({
    required this.label,
    required this.fontSize,
    required this.accent,
    required this.fontFamily,
    required this.isPreview,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: fontSize * 0.5,
        vertical: fontSize * 0.16,
      ),
      decoration: BoxDecoration(
        color: accent.withAlpha(isPreview ? 22 : 34),
        borderRadius: BorderRadius.circular(fontSize * 0.45),
        border: Border.all(
          color: accent.withAlpha(isPreview ? 90 : 170),
          width: isPreview ? 0.8 : 2.0,
        ),
      ),
      child: Text(
        label.toUpperCase(),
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
                const SizedBox(width: 18),
                _TranslationBadge(
                  label: scripture.translation,
                  fontSize: DisplayThemeRenderer.getSlideLabelSize(
                    calculatedHeaderSize,
                    isPreview: isPreview,
                  ),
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
              fontSize: calculatedBodySize,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              fontFamily: theme.fontFamily,
              lineHeight: 1.45,
              isPreview: isPreview,
            ),
            strongsOf: (w) => w.strongs,
            // The monitor pane is ~0.38× the projector; keep the numbers
            // legible there instead of shrinking them into noise.
            strongsFontSize:
                calculatedBodySize * (isPreview ? 0.55 : 0.38),
            activeStrongs: activeStrongs,
            textAlign: TextAlign.center,
          )
        else
          Text(
            scripture.text,
            textAlign: TextAlign.center,
            style: DisplayThemeRenderer.getTextStyle(
              fontSize: calculatedBodySize,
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

    // Side-by-side: verse on the left (flexible), spotlight panel on the
    // right (compact, fixed) — no overflow.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: verseColumn),
        SizedBox(width: calculatedBodySize * 0.4),
        _buildSpotlightPanel(spotlight),
      ],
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

  /// Large side-panel lexicon card for the spotlighted Strong's word.
  /// Sized relative to the verse font so it stays clearly legible on the
  /// projector: huge original word, gold Strong's id, big gloss, definition.
  Widget _buildSpotlightPanel(InterlinearWordData match) {
    final accent = DisplayThemeRenderer.getHeaderColor(state);
    final theme = state.theme;
    final body = calculatedBodySize;

    return Container(
      constraints: BoxConstraints(maxWidth: body * 3.5),
      padding: EdgeInsets.symmetric(
        horizontal: body * 0.45,
        vertical: body * 0.4,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withAlpha(150),
        borderRadius: BorderRadius.circular(body * 0.3),
        border: Border.all(color: accent.withAlpha(150), width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(130),
            blurRadius: body * 0.5,
            offset: Offset(0, body * 0.16),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Original Hebrew/Greek word — the hero of the panel.
          Text(
            match.original,
            textAlign: TextAlign.center,
            style: GoogleFonts.notoSans(
              fontSize: body * 1.0,
              fontWeight: FontWeight.bold,
              color: accent,
              height: 1.15,
            ),
          ),
          SizedBox(height: body * 0.15),
          Text(
            match.strongs,
            textAlign: TextAlign.center,
            style: DisplayThemeRenderer.getTextStyle(
              fontSize: body * 0.3,
              fontWeight: FontWeight.w800,
              color: kStrongsActiveGold,
              fontFamily: 'Inter',
              lineHeight: 1.1,
              isPreview: isPreview,
            ),
          ),
          SizedBox(height: body * 0.2),
          // Primary English gloss — the "what does it mean" line.
          Text(
            match.english,
            textAlign: TextAlign.center,
            style: DisplayThemeRenderer.getTextStyle(
              fontSize: body * 0.45,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              fontFamily: theme.fontFamily,
              lineHeight: 1.2,
              isPreview: isPreview,
            ),
          ),
        ],
      ),
    );
  }
}
