import 'package:flutter/material.dart';
import '../../screens/operator/sidebar_schedule_tray.dart';
import 'glass_context_menu.dart';
import 'highlighted_text.dart';
import 'text_style_cache.dart';

import '../../models/models.dart';
import '../../services/song_search_ranker.dart';
import '../../services/theme_service.dart';

/// Reusable list tile for Song library items with selection state & slide count pill.
class SongListTile extends StatelessWidget {
  final SongItem song;
  final bool isSelected;
  final String? searchQuery;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const SongListTile({
    super.key,
    required this.song,
    required this.isSelected,
    this.searchQuery,
    required this.onTap,
    this.onEdit,
    this.onDelete,
  });

  void _showContextMenu(BuildContext context, Offset globalPos) async {
    final selected = await showGlassContextMenu<String>(
      context: context,
      globalPos: globalPos,
      items: [
        if (onEdit != null)
          const GlassContextMenuItem(
            value: 'edit',
            label: 'Edit Song',
            icon: Icons.edit_outlined,
          ),
        if (onDelete != null)
          const GlassContextMenuItem(
            value: 'delete',
            label: 'Delete Song',
            icon: Icons.delete_outline,
            isDanger: true,
          ),
      ],
    );

    if (selected == 'edit') {
      onEdit?.call();
    } else if (selected == 'delete') {
      onDelete?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    final bg = isSelected
        ? (isDark
            ? colors.goldPrimary.withAlpha(40)
            : colors.goldPrimary.withAlpha(25))
        : (isDark
            ? colors.surface.withAlpha(30)
            : Colors.white.withAlpha(190));

    final border = isSelected ? colors.goldPrimary : colors.borderSubtle;

    final lyricMatch = (searchQuery != null && searchQuery!.trim().isNotEmpty)
        ? SongSearchRanker.findBestLyricMatch(song, searchQuery!)
        : null;

    final tile = Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          onSecondaryTapDown: (details) {
            if (onEdit != null || onDelete != null) {
              _showContextMenu(context, details.globalPosition);
            }
          },
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: border,
                width: isSelected ? 1.4 : 1.0,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      HighlightedText(
                        text: song.title,
                        query: searchQuery,
                        style: OutfitStyle.get(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: isSelected
                              ? colors.goldPrimary
                              : colors.foreground,
                        ),
                        highlightStyle: OutfitStyle.get(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                          color: isSelected
                              ? colors.goldPrimary
                              : colors.goldPrimary,
                          backgroundColor: colors.goldPrimary.withAlpha(35),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      HighlightedText(
                        text: song.artist,
                        query: searchQuery,
                        style: OutfitStyle.get(
                          fontSize: 10,
                          color: colors.textMuted,
                        ),
                        highlightStyle: OutfitStyle.get(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: colors.goldPrimary,
                          backgroundColor: colors.goldPrimary.withAlpha(30),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (lyricMatch != null) ...[
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Icon(
                              Icons.format_quote_rounded,
                              size: 11,
                              color: isSelected
                                  ? colors.goldPrimary
                                  : colors.primary.withAlpha(200),
                            ),
                            const SizedBox(width: 3),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 0.5,
                              ),
                              margin: const EdgeInsets.only(right: 5),
                              decoration: BoxDecoration(
                                color: (isSelected
                                        ? colors.goldPrimary
                                        : colors.primary)
                                    .withAlpha(24),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                lyricMatch.sectionName.toUpperCase(),
                                style: OutfitStyle.get(
                                  fontSize: 8,
                                  fontWeight: FontWeight.w800,
                                  color: isSelected
                                      ? colors.goldPrimary
                                      : colors.primary,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                            Expanded(
                              child: HighlightedText(
                                text: lyricMatch.lineText,
                                query: searchQuery,
                                style: OutfitStyle.get(
                                  fontSize: 10,
                                  color: isSelected
                                      ? colors.textPrimary
                                      : colors.textSecondary,
                                  fontStyle: FontStyle.italic,
                                ),
                                highlightStyle: OutfitStyle.get(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: isDark
                                      ? const Color(0xFFFFD54F)
                                      : const Color(0xFFC67D00),
                                  backgroundColor: colors.goldPrimary
                                      .withAlpha(isSelected ? 50 : 35),
                                  fontStyle: FontStyle.italic,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Minimal compact slide badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? colors.goldPrimary.withAlpha(isDark ? 50 : 35)
                        : colors.surfaceVariant,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isSelected
                          ? colors.goldPrimary.withAlpha(100)
                          : colors.borderSubtle,
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    '${song.sections.length}',
                    style: OutfitStyle.get(
                      color: isSelected ? colors.goldPrimary : colors.primary,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Draggable<SongItem>(
      data: song,
      feedback: ScheduleDragFeedback(
        icon: Icons.library_music_outlined,
        title: song.title,
        color: const Color(0xFF38BDF8),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: tile),
      child: tile,
    );
  }
}
