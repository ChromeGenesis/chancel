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
    final showInterlinear =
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

        // Verse text or interlinear word-by-word
        if (showInterlinear)
          _buildInterlinearView(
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

  /// Compact interlinear view: each word is a small column with
  /// original text (colored), Strong's number, and english gloss.
  /// Words flow left-to-right via Wrap, staying compact.
  Widget _buildInterlinearView(
    List<InterlinearWordData> words,
    DisplayThemeConfig theme,
  ) {
    final originalSize = calculatedBodySize * 0.52;
    final strongsSize = originalSize * 0.52;
    final glossSize = originalSize * 0.58;

    // Filter out empty-gloss words (Greek articles G3588 etc.)
    // but keep them in the list for position reference
    final displayWords = words.where((w) => w.english.isNotEmpty).toList();

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 8,
      children: displayWords.map((w) {
        final langColor = w.isHebrew
            ? const Color(0xFF4FC3F7)
            : const Color(0xFFEF5350);

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Original language word
            Text(
              w.original,
              textAlign: TextAlign.center,
              style: DisplayThemeRenderer.getTextStyle(
                fontSize: originalSize,
                fontWeight: FontWeight.w600,
                color: langColor,
                fontFamily: theme.fontFamily,
                lineHeight: 1.05,
              ),
            ),
            const SizedBox(height: 1),
            // Strong's number (small, colored)
            Text(
              w.strongs,
              textAlign: TextAlign.center,
              style: DisplayThemeRenderer.getTextStyle(
                fontSize: strongsSize,
                fontWeight: FontWeight.bold,
                color: langColor.withAlpha(180),
                fontFamily: theme.fontFamily,
                lineHeight: 1.0,
              ),
            ),
            const SizedBox(height: 1),
            // English gloss
            Text(
              w.english,
              textAlign: TextAlign.center,
              style: DisplayThemeRenderer.getTextStyle(
                fontSize: glossSize,
                fontWeight: FontWeight.w400,
                color: Colors.white.withAlpha(200),
                fontFamily: theme.fontFamily,
                lineHeight: 1.0,
              ),
            ),
          ],
        );
      }).toList(),
    );
  }
}
