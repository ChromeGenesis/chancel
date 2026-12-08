import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/display_theme_renderer.dart';

class TvMediaRender extends StatelessWidget {
  final DisplayState state;
  final double calculatedHeaderSize;
  final double calculatedBodySize;

  const TvMediaRender({
    super.key,
    required this.state,
    required this.calculatedHeaderSize,
    required this.calculatedBodySize,
  });

  @override
  Widget build(BuildContext context) {
    final media = state.activeMedia;
    if (media == null) return const SizedBox.shrink();
    final theme = state.theme;

    final leftAligned = theme.lyricAlignmentEnum == DisplayLyricAlignment.left;
    final textAlign = leftAligned ? TextAlign.left : TextAlign.center;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: leftAligned
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        if (media.titleText != null && media.titleText!.isNotEmpty)
          Text(
            media.titleText!,
            textAlign: textAlign,
            style: DisplayThemeRenderer.getTextStyle(
              fontSize: calculatedHeaderSize * 1.1,
              fontWeight: FontWeight.w900,
              color: DisplayThemeRenderer.getHeaderColor(state),
              fontFamily: theme.fontFamily,
            ),
          ),
        if (media.subtitleText != null && media.subtitleText!.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            media.subtitleText!,
            textAlign: textAlign,
            style: DisplayThemeRenderer.getTextStyle(
              fontSize: calculatedBodySize * 0.9,
              fontWeight: FontWeight.w600,
              color: Colors.white,
              fontFamily: theme.fontFamily,
            ),
          ),
        ],
      ],
    );
  }
}
