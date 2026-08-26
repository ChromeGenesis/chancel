import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/display_theme_renderer.dart';

class TvScriptureRender extends StatelessWidget {
  final DisplayState state;
  final double calculatedHeaderSize;
  final double calculatedSubSize;
  final double calculatedBodySize;

  const TvScriptureRender({
    super.key,
    required this.state,
    required this.calculatedHeaderSize,
    required this.calculatedSubSize,
    required this.calculatedBodySize,
  });

  @override
  Widget build(BuildContext context) {
    final scripture = state.activeScripture;
    if (scripture == null) return const SizedBox.shrink();
    final theme = state.theme;
    final showInline =
        state.showInterlinear && state.interlinearWords != null;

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
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 28),

        // Verse text: normal or inline Strong's
        if (showInline)
          _buildInlineStrongs(
            scripture,
            state.interlinearWords!,
            theme,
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
            ),
          ),
      ],
    );
  }

  /// Compact inline view: normal verse text with small underlined Strong's
  /// numbers after each word.
  Widget _buildInlineStrongs(
    VerseItem scripture,
    List<InterlinearWordData> words,
    DisplayThemeConfig theme,
  ) {
    final kjvWords = scripture.text.split(RegExp(r'\s+'));

    // Map KJV words to interlinear entries (same greedy logic as VerseCard).
    final aligned = <({String kjv, InterlinearWordData? interlinear})>[];
    int iw = 0;
    for (final kw in kjvWords) {
      while (iw < words.length && words[iw].english.isEmpty) {
        iw++;
      }
      aligned.add((
        kjv: kw,
        interlinear: iw < words.length ? words[iw] : null,
      ));
      iw++;
    }

    final linkBlue = const Color(0xFF42A5F5);
    final wordSize = calculatedBodySize;
    final strongsSize = calculatedBodySize * 0.38;

    return RichText(
      textAlign: TextAlign.center,
      text: TextSpan(
        style: DisplayThemeRenderer.getTextStyle(
          fontSize: wordSize,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          fontFamily: theme.fontFamily,
          lineHeight: 1.45,
        ),
        children: [
          for (int i = 0; i < aligned.length; i++) ...[
            TextSpan(text: aligned[i].kjv),
            if (aligned[i].interlinear != null)
              TextSpan(
                text: ' ${aligned[i].interlinear!.strongs}',
                style: TextStyle(
                  fontSize: strongsSize,
                  fontWeight: FontWeight.w700,
                  color: linkBlue,
                  decoration: TextDecoration.underline,
                  decorationColor: linkBlue.withAlpha(160),
                ),
              ),
            if (i < aligned.length - 1) const TextSpan(text: ' '),
          ],
        ],
      ),
    );
  }
}
