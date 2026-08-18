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
}
