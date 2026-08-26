import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/models.dart';
import '../../services/display_theme_renderer.dart';
import '../../widgets/glass_widgets.dart';

/// Renders the active scripture for the TV projector. Also reused (with
/// [isPreview] = true) by the operator's live-monitor preview so both
/// surfaces — including Strong's interlinear and the lexicon spotlight —
/// always show exactly what the congregation sees.
class TvScriptureRender extends StatelessWidget {
  final DisplayState state;
  final double calculatedHeaderSize;
  final double calculatedSubSize;
  final double calculatedBodySize;

  /// True when rendering inside the operator's live-monitor preview:
  /// uses lighter text shadows sized for the small pane.
  final bool isPreview;

  const TvScriptureRender({
    super.key,
    required this.state,
    required this.calculatedHeaderSize,
    required this.calculatedSubSize,
    required this.calculatedBodySize,
    this.isPreview = false,
  });

  @override
  Widget build(BuildContext context) {
    final scripture = state.activeScripture;
    if (scripture == null) return const SizedBox.shrink();
    final theme = state.theme;
    final words = state.interlinearWords ?? const <InterlinearWordData>[];
    final showInline =
        state.showInterlinear && words.isNotEmpty;
    final activeStrongs = showInline && state.activeStrongsId.isNotEmpty
        ? state.activeStrongsId.toUpperCase()
        : null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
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
              const SizedBox(width: 14),
              Text(
                scripture.translation.toUpperCase(),
                style: DisplayThemeRenderer.getTextStyle(
                  fontSize: calculatedSubSize,
                  fontWeight: FontWeight.bold,
                  color: DisplayThemeRenderer.getHeaderColor(
                    state,
                  ).withAlpha(200),
                  fontFamily: theme.fontFamily,
                  isPreview: isPreview,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 28),

        // Verse text: normal or inline Strong's (shared renderer).
        if (showInline)
          StrongsInlineText(
            aligned: alignInterlinear(
              scripture.text,
              words,
              (w) => w.english,
            ),
            baseStyle: DisplayThemeRenderer.getTextStyle(
              fontSize: calculatedBodySize,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              fontFamily: theme.fontFamily,
              lineHeight: 1.45,
              isPreview: isPreview,
            ),
            strongsOf: (w) => w.strongs,
            strongsFontSize: calculatedBodySize * 0.38,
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

        // Lexicon spotlight for the Strong's number the operator tapped.
        if (activeStrongs != null)
          _buildSpotlight(words, activeStrongs),
      ],
    );
  }

  Widget _buildSpotlight(List<InterlinearWordData> words, String strongsId) {
    InterlinearWordData? match;
    for (final w in words) {
      if (w.strongs.toUpperCase() == strongsId) {
        match = w;
        break;
      }
    }
    if (match == null) return const SizedBox.shrink();

    final accent = DisplayThemeRenderer.getHeaderColor(state);
    final defSize = (calculatedBodySize * 0.34).clamp(10.0, 22.0);

    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.black.withAlpha(90),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: accent.withAlpha(120)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              match.original,
              style: GoogleFonts.notoSans(
                fontSize: calculatedBodySize * 0.85,
                fontWeight: FontWeight.bold,
                color: accent,
              ),
            ),
            const SizedBox(width: 14),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${match.strongs}  •  ${match.english}',
                    style: DisplayThemeRenderer.getTextStyle(
                      fontSize: (calculatedBodySize * 0.42).clamp(11.0, 26.0),
                      fontWeight: FontWeight.w800,
                      color: kStrongsActiveGold,
                      fontFamily: 'Inter',
                      lineHeight: 1.2,
                      isPreview: isPreview,
                    ),
                  ),
                  if (match.definition.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: 420),
                      child: Text(
                        match.definition,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: DisplayThemeRenderer.getTextStyle(
                          fontSize: defSize,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withAlpha(210),
                          fontFamily: 'Inter',
                          lineHeight: 1.3,
                          isPreview: isPreview,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
