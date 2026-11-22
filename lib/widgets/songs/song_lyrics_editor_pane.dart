import 'package:flutter/material.dart';

import '../../services/theme_service.dart';
import '../glass_widgets.dart';

/// Lyrics editor pane with quick-insert section tags and translation helper.
///
/// Extracted from NewSongModal to reduce file size and improve maintainability.
class SongLyricsEditorPane extends StatelessWidget {
  final TextEditingController lyricsController;
  final FocusNode lyricsFocusNode;
  final int bilingualLineCount;
  final VoidCallback onInsertTranslation;
  final ValueChanged<String> onInsertTag;
  final VoidCallback onFetchLyrics;

  const SongLyricsEditorPane({
    super.key,
    required this.lyricsController,
    required this.lyricsFocusNode,
    required this.bilingualLineCount,
    required this.onInsertTranslation,
    required this.onInsertTag,
    required this.onFetchLyrics,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Quick Section Tags Toolbar
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const SectionLabel(
              'Lyrics & Stanzas',
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0,
              isUppercase: false,
            ),
            Text(
              'Blank lines auto-split slides',
              style: OutfitStyle.get(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: colors.goldPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),

        // Quick-Insert Tag Chips Bar
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _buildQuickTagChip(
              context: context,
              label: 'Verse',
              tag: '[Verse]',
              color: colors.primary,
              onTap: onInsertTag,
            ),
            _buildQuickTagChip(
              context: context,
              label: 'Chorus',
              tag: '[Chorus]',
              color: colors.goldPrimary,
              onTap: onInsertTag,
            ),
            _buildQuickTagChip(
              context: context,
              label: 'Bridge',
              tag: '[Bridge]',
              color: colors.emeraldLive,
              onTap: onInsertTag,
            ),
            _buildQuickTagChip(
              context: context,
              label: 'Pre-Chorus',
              tag: '[Pre-Chorus]',
              color: Colors.cyanAccent,
              onTap: onInsertTag,
            ),
            _buildQuickTagChip(
              context: context,
              label: 'Tag',
              tag: '[Tag]',
              color: Colors.amberAccent,
              onTap: onInsertTag,
            ),
            _buildQuickTagChip(
              context: context,
              label: 'Outro',
              tag: '[Outro]',
              color: colors.roseDanger,
              onTap: onInsertTag,
            ),
            _buildTranslationChip(
              context: context,
              onTap: onInsertTranslation,
            ),
            _buildFetchChip(
              context: context,
              onTap: onFetchLyrics,
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Persistent Translation Helper & Status Banner
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: colors.surfaceVariant.withAlpha(isDark ? 150 : 200),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: bilingualLineCount > 0
                  ? colors.goldPrimary.withAlpha(160)
                  : colors.border.withAlpha(isDark ? 80 : 60),
              width: 1.0,
            ),
          ),
          child: Row(
            children: [
              Icon(
                bilingualLineCount > 0
                    ? Icons.auto_awesome
                    : Icons.translate,
                size: 14,
                color: colors.goldPrimary,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  bilingualLineCount > 0
                      ? '$bilingualLineCount bilingual subtext line${bilingualLineCount == 1 ? '' : 's'} detected • interlinear preview active'
                      : 'Add English translations in (brackets) or click "+ Translation" to show subtext.',
                  style: OutfitStyle.get(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: bilingualLineCount > 0
                        ? colors.goldPrimary
                        : colors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Lyrics Textarea
        Expanded(
          child: TextField(
            controller: lyricsController,
            focusNode: lyricsFocusNode,
            maxLines: null,
            expands: true,
            textAlignVertical: TextAlignVertical.top,
            style: OutfitStyle.get(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: colors.textPrimary,
              height: 1.45,
            ),
            decoration: glassInputDecoration(
              context: context,
              contentPadding: const EdgeInsets.all(14),
              hintText:
                  'Paste or type lyrics here...\n\n• Blank lines will automatically split stanzas into separate slides.\n• Add translations in brackets like "Obata obie okwu m (When God arrives...)" or with slashes "// ..."\n\nExample:\n[Chorus]\nObata obie okwu m (When God arrives, prayers are answered)\nObata obu wa agha (When God arrives, He fights my battles)\n\n[Verse 1]\nWay Maker, Miracle Worker\nPromise Keeper, Light in the darkness\nMy God, that is who You are',
              hintStyle: OutfitStyle.get(
                color: colors.textSecondary.withAlpha(160),
                fontSize: 12.5,
                height: 1.45,
              ),
            ),
          ),
        ),
      ],
    );
  }

  static Widget _buildQuickTagChip({
    required BuildContext context,
    required String label,
    required String tag,
    required Color color,
    required ValueChanged<String> onTap,
  }) {
    final isDark = context.isDark;

    return HoverBuilder(
      builder: (context, isHovered) {
        return GestureDetector(
          onTap: () => onTap(tag),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: isHovered
                  ? color.withAlpha(isDark ? 50 : 60)
                  : color.withAlpha(isDark ? 20 : 30),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: isHovered
                    ? color
                    : color.withAlpha(isDark ? 70 : 50),
                width: 1.0,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add, size: 11, color: color),
                const SizedBox(width: 3),
                Text(
                  label,
                  style: OutfitStyle.get(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Widget _buildFetchChip({
    required BuildContext context,
    required VoidCallback onTap,
  }) {
    final colors = context.colors;
    final isDark = context.isDark;

    return HoverBuilder(
      builder: (context, isHovered) {
        return GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: isHovered
                  ? colors.emeraldLive.withAlpha(isDark ? 60 : 70)
                  : colors.emeraldLive.withAlpha(isDark ? 30 : 40),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: isHovered
                    ? colors.emeraldLive
                    : colors.emeraldLive.withAlpha(isDark ? 130 : 110),
                width: 1.0,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.download_outlined,
                    size: 12, color: colors.emeraldLive),
                const SizedBox(width: 4),
                Text(
                  'Fetch from extensions',
                  style: OutfitStyle.get(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: colors.emeraldLive,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Widget _buildTranslationChip({
    required BuildContext context,
    required VoidCallback onTap,
  }) {
    final colors = context.colors;
    final isDark = context.isDark;

    return HoverBuilder(
      builder: (context, isHovered) {
        return GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: isHovered
                  ? colors.goldPrimary.withAlpha(isDark ? 65 : 75)
                  : colors.goldPrimary.withAlpha(isDark ? 35 : 45),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: isHovered
                    ? colors.goldPrimary
                    : colors.goldPrimary.withAlpha(isDark ? 140 : 120),
                width: 1.0,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.translate, size: 12, color: colors.goldPrimary),
                const SizedBox(width: 4),
                Text(
                  '+ Translation (...)',
                  style: OutfitStyle.get(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: colors.goldPrimary,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
