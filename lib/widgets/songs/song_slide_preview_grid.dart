import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/display_sync.dart';
import '../../services/song_arrangement_service.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';

/// Real-time slide preview grid for song lyrics.
///
/// Extracted from NewSongModal to reduce file size and improve maintainability.
class SongSlidePreviewGrid extends StatelessWidget {
  final List<SongSection> sections;
  final String title;
  final String selectedKey;
  final int bilingualLineCount;

  const SongSlidePreviewGrid({
    super.key,
    required this.sections,
    required this.title,
    required this.selectedKey,
    required this.bilingualLineCount,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(
                  Icons.visibility_outlined,
                  size: 14,
                  color: colors.primary,
                ),
                const SizedBox(width: 6),
                const SectionLabel(
                  'Live Slide Preview',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                  isUppercase: false,
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (bilingualLineCount > 0) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.goldPrimary.withAlpha(isDark ? 35 : 45),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: colors.goldPrimary.withAlpha(90),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.translate,
                          size: 9,
                          color: colors.goldPrimary,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          'BILINGUAL',
                          style: OutfitStyle.get(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: colors.goldPrimary,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceVariant,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    title.isEmpty
                        ? 'Key of $selectedKey'
                        : '$title • Key of $selectedKey',
                    style: OutfitStyle.get(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: colors.primary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Slide Cards Container
        Expanded(
          child: sections.isEmpty || sections.every((s) => s.lines.isEmpty)
              ? _buildEmptyState(context)
              : _buildSlideList(context),
        ),
      ],
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface.withAlpha(isDark ? 50 : 80),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border.withAlpha(isDark ? 30 : 20)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.auto_awesome,
            size: 28,
            color: colors.goldPrimary.withAlpha(140),
          ),
          const SizedBox(height: 8),
          Text(
            'Real-Time Slide Breakdown',
            style: OutfitStyle.get(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'As you type or paste lyrics on the left, presentation slides will automatically chunk and render here.',
            textAlign: TextAlign.center,
            style: OutfitStyle.get(
              fontSize: 11.5,
              color: colors.textSecondary,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSlideList(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    // Paginate exactly like the projector: long sections preview as the
    // sub-slides they will actually broadcast as.
    final slides = SongArrangementService.instance
        .slides(
          SongItem(id: '', title: title, artist: '', sections: sections),
          maxLinesPerSlide: DisplaySyncService.instance.state.theme.slideLines,
        )
        .where((s) => s.lines.isNotEmpty)
        .toList();

    return ListView.separated(
      itemCount: slides.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (ctx, idx) {
        final slide = slides[idx];
        final renderedLines = slide.lines;
        if (renderedLines.isEmpty) return const SizedBox.shrink();

        final isChorus = slide.sectionName.toLowerCase().contains('chorus');
        final isBridge = slide.sectionName.toLowerCase().contains('bridge');

        final accent = isChorus
            ? colors.goldPrimary
            : isBridge
            ? colors.emeraldLive
            : colors.primary;

        return Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: colors.surface.withAlpha(isDark ? 90 : 130),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: accent.withAlpha(isDark ? 80 : 60),
              width: 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withAlpha(isDark ? 45 : 55),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      slide.displaySectionName.toUpperCase(),
                      style: OutfitStyle.get(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: accent,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                  Text(
                    'Slide ${idx + 1} of ${slides.length}',
                    style: FiraCodeStyle.get(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              ...SongSection.collapseRuns(renderedLines).map((run) {
                final parsed = ParsedLyricLine.parse(run.line);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 1.5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Text(
                              parsed.hasTranslation ? parsed.primary : run.line,
                              style: OutfitStyle.get(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: colors.textPrimary,
                                height: 1.3,
                              ),
                            ),
                          ),
                          if (run.count > 1) ...[
                            const SizedBox(width: 5),
                            InfoPill(
                              label: '×${run.count}',
                              icon: Icons.repeat,
                              color: accent,
                              fontSize: 10,
                            ),
                          ],
                        ],
                      ),
                      if (parsed.hasTranslation)
                        Padding(
                          padding: const EdgeInsets.only(top: 1.5),
                          child: Text(
                            // Parenthesised gloss, matching the projector's
                            // SongLyricLines treatment — this grid's promise
                            // is "what you see is what goes on the wall".
                            '(${parsed.translation!})',
                            style: OutfitStyle.get(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: colors.goldPrimary,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }
}
