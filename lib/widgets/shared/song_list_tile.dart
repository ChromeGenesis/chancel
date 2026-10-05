import 'package:flutter/material.dart';
import 'schedule_drag_feedback.dart';
import 'glass_context_menu.dart';
import 'highlighted_text.dart';
import 'text_style_cache.dart';

import '../../models/models.dart';
import '../../services/artist_directory.dart';
import '../../services/song_search_ranker.dart';
import '../../services/theme_service.dart';

/// Reusable list tile for Song library items with selection state & slide count pill.
class SongListTile extends StatefulWidget {
  final SongItem song;
  final bool isSelected;
  final String? searchQuery;

  /// Precomputed lyric-match row, supplied by the caller per search batch.
  /// When null and a [searchQuery] is present, the tile falls back to
  /// computing it on demand.
  final LyricMatchResult? lyricMatch;
  final VoidCallback onTap;
  final VoidCallback? onDoubleTap;

  /// Shows "Filter by `artist`" in the context menu. Null hides the entry.
  final VoidCallback? onFilterArtist;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const SongListTile({
    super.key,
    required this.song,
    required this.isSelected,
    this.searchQuery,
    this.lyricMatch,
    required this.onTap,
    this.onDoubleTap,
    this.onFilterArtist,
    this.onEdit,
    this.onDelete,
  });

  @override
  State<SongListTile> createState() => _SongListTileState();
}

class _SongListTileState extends State<SongListTile> {
  int _lastTapTime = 0;

  void _handleTap() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final isDouble = (now - _lastTapTime) < 320;
    _lastTapTime = now;

    // Single click fires IMMEDIATELY at 0ms latency - no 300ms gesture delay
    widget.onTap();

    if (isDouble && widget.onDoubleTap != null) {
      widget.onDoubleTap!();
    }
  }

  void _showContextMenu(BuildContext context, Offset globalPos) async {
    final selected = await showGlassContextMenu<String>(
      context: context,
      globalPos: globalPos,
      items: [
        if (widget.onFilterArtist != null)
          GlassContextMenuItem(
            value: 'filter_artist',
            label: 'Filter by ${_primaryArtistLabel()}',
            icon: Icons.filter_alt_outlined,
          ),
        if (widget.onEdit != null)
          const GlassContextMenuItem(
            value: 'edit',
            label: 'Edit Song',
            icon: Icons.edit_outlined,
          ),
        if (widget.onDelete != null)
          const GlassContextMenuItem(
            value: 'delete',
            label: 'Delete Song',
            icon: Icons.delete_outline,
            isDanger: true,
          ),
      ],
    );

    if (selected == 'filter_artist') {
      widget.onFilterArtist?.call();
    } else if (selected == 'edit') {
      widget.onEdit?.call();
    } else if (selected == 'delete') {
      widget.onDelete?.call();
    }
  }

  /// First credited artist from the song's raw artist string, used for the
  /// context-menu label ("Filter by Frank Edwards").
  String _primaryArtistLabel() {
    final tokens = ArtistDirectory.splitArtists(widget.song.artist);
    return tokens.isEmpty ? widget.song.artist : tokens.first;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    final bg = widget.isSelected
        ? (isDark
            ? colors.goldPrimary.withAlpha(40)
            : colors.goldPrimary.withAlpha(25))
        : (isDark
            ? colors.surface.withAlpha(30)
            : Colors.white.withAlpha(190));

    final border = widget.isSelected ? colors.goldPrimary : colors.borderSubtle;

    final lyricMatch =
        widget.lyricMatch ??
        ((widget.searchQuery != null && widget.searchQuery!.trim().isNotEmpty)
            ? SongSearchRanker.findBestLyricMatch(widget.song, widget.searchQuery!)
            : null);

    final tile = Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: _handleTap,
          onSecondaryTapDown: (details) {
            if (widget.onEdit != null ||
                widget.onDelete != null ||
                widget.onFilterArtist != null) {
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
                width: widget.isSelected ? 1.4 : 1.0,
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
                        text: widget.song.title,
                        query: widget.searchQuery,
                        style: OutfitStyle.get(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: widget.isSelected
                              ? colors.goldPrimary
                              : colors.foreground,
                        ),
                        highlightStyle: OutfitStyle.get(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: colors.goldPrimary,
                          backgroundColor: colors.goldPrimary.withAlpha(35),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      HighlightedText(
                        text: widget.song.artist,
                        query: widget.searchQuery,
                        style: OutfitStyle.get(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: colors.textSecondary,
                        ),
                        highlightStyle: OutfitStyle.get(
                          fontSize: 11,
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
                              color: widget.isSelected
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
                                color: (widget.isSelected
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
                                  color: widget.isSelected
                                      ? colors.goldPrimary
                                      : colors.primary,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                            Expanded(
                              child: HighlightedText(
                                text: lyricMatch.lineText,
                                query: widget.searchQuery,
                                style: OutfitStyle.get(
                                  fontSize: 10,
                                  color: widget.isSelected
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
                                      .withAlpha(widget.isSelected ? 50 : 35),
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
                    color: widget.isSelected
                        ? colors.goldPrimary.withAlpha(isDark ? 50 : 35)
                        : colors.surfaceVariant,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: widget.isSelected
                          ? colors.goldPrimary.withAlpha(100)
                          : colors.borderSubtle,
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    '${widget.song.sections.length}',
                    style: OutfitStyle.get(
                      color: widget.isSelected ? colors.goldPrimary : colors.primary,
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
      data: widget.song,
      dragAnchorStrategy: ScheduleDragFeedback.anchorBelowPointer,
      feedback: ScheduleDragFeedback(
        icon: Icons.library_music_outlined,
        title: widget.song.title,
        color: const Color(0xFF38BDF8),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: tile),
      child: tile,
    );
  }
}
