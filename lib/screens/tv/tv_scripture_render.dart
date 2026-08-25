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

        // Verse text (dimmed when interlinear is showing)
        Text(
          scripture.text,
          textAlign: TextAlign.center,
          style: DisplayThemeRenderer.getTextStyle(
            fontSize: calculatedBodySize,
            fontWeight: FontWeight.w700,
            color: showInterlinear
                ? Colors.white.withAlpha(160)
                : Colors.white,
            fontFamily: theme.fontFamily,
            lineHeight: 1.38,
          ),
        ),

        // Interlinear word-by-word breakdown
        if (showInterlinear) ...[
          const SizedBox(height: 32),
          _buildInterlinearView(state.interlinearWords!, theme),
        ],
      ],
    );
  }

  /// Builds the word-by-word interlinear display, flowing left-to-right
  /// with Wrap so words break naturally across lines.
  Widget _buildInterlinearView(
    List<InterlinearWordData> words,
    DisplayThemeConfig theme,
  ) {
    // Scale interlinear text proportionally to the verse body size
    final baseSize = calculatedBodySize * 0.42;

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 14,
      runSpacing: 10,
      children: words.map((w) {
        final langColor = w.isHebrew
            ? const Color(0xFF4FC3F7)  // blue for Hebrew
            : const Color(0xFFEF5350); // red for Greek

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Original text (large, colored)
            Text(
              w.original,
              textAlign: TextAlign.center,
              style: DisplayThemeRenderer.getTextStyle(
                fontSize: baseSize * 1.6,
                fontWeight: FontWeight.w600,
                color: langColor,
                fontFamily: theme.fontFamily,
                lineHeight: 1.1,
              ),
            ),
            const SizedBox(height: 2),
            // Strong's number
            Text(
              w.strongs,
              textAlign: TextAlign.center,
              style: DisplayThemeRenderer.getTextStyle(
                fontSize: baseSize * 0.85,
                fontWeight: FontWeight.bold,
                color: langColor.withAlpha(200),
                fontFamily: theme.fontFamily,
                lineHeight: 1.0,
              ),
            ),
            const SizedBox(height: 2),
            // English gloss
            Text(
              w.english,
              textAlign: TextAlign.center,
              style: DisplayThemeRenderer.getTextStyle(
                fontSize: baseSize * 0.95,
                fontWeight: FontWeight.w400,
                color: Colors.white.withAlpha(180),
                fontFamily: theme.fontFamily,
                lineHeight: 1.1,
              ),
            ),
          ],
        );
      }).toList(),
    );
  }
}
