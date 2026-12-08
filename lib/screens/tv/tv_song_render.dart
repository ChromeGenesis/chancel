import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/display_theme_renderer.dart';
import '../../widgets/glass_widgets.dart';

class TvSongRender extends StatelessWidget {
  final DisplayState state;
  final double calculatedHeaderSize;
  final double calculatedSubSize;
  final double calculatedBodySize;

  const TvSongRender({
    super.key,
    required this.state,
    required this.calculatedHeaderSize,
    required this.calculatedSubSize,
    required this.calculatedBodySize,
  });

  @override
  Widget build(BuildContext context) {
    final songSlide = state.activeSongSlide;
    if (songSlide == null) return const SizedBox.shrink();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          state.theme.lyricAlignmentEnum == DisplayLyricAlignment.left
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        // Section identity ("CHORUS", "VERSE 1 (CONT.)") plus the slide
        // counter — shared with the monitor preview so the two cannot drift.
        SongSlideHeader(
          state: state,
          calculatedHeaderSize: calculatedHeaderSize,
          calculatedSubSize: calculatedSubSize,
        ),
        const SizedBox(height: 24),
        SongLyricLines(state: state, calculatedBodySize: calculatedBodySize),
        const SizedBox(height: 16),
        Text(
          '${songSlide.songTitle} • ${songSlide.songArtist}',
          style: OutfitStyle.get(
            fontSize: DisplayThemeRenderer.getSongFooterSize(
              calculatedBodySize,
            ),
            letterSpacing: 2,
            color: Colors.white70,
          ),
        ),
      ],
    );
  }
}
