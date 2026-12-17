import 'dart:async';

import 'package:flutter/material.dart';
import 'schedule_drag_feedback.dart';
import 'glass_context_menu.dart';
import 'highlighted_text.dart';
import 'text_style_cache.dart';

import '../../models/models.dart';
import '../../services/artist_directory.dart';
import '../../services/song_arrangement_service.dart';
import '../../services/display_sync.dart';
import '../../services/extension_service.dart';
import '../../services/song_engine.dart';
import '../../services/song_search_ranker.dart';
import '../../services/theme_service.dart';

/// Reusable list tile for Song library items with selection state, a section
/// count pill, and — when any section paginates into sub-slides — a
/// continuation-slide badge (total slides + how many sections split).
class SongListTile extends StatefulWidget {
  final SongItem song;
  final bool isSelected;

  /// Keyboard focus row in a close-match result list. Distinct from
  /// [isSelected]: moving it does not arm the song until Enter is pressed.
  final bool isHighlighted;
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

  /// True when another song in the same list shares this song's title.
  /// The tile then shows the artist in a stronger style, because the artist
  /// is the only thing telling the two rows apart.
  final bool disambiguateTitle;

  /// Optional usage pill ("×12", "2d") shown by the Most Used and Recent
  /// shelves. Null on the plain All Songs / Custom shelves, where firing
  /// history is not the sort key and the pill would be noise.
  final String? usageLabel;

  /// Tooltip for [usageLabel] — the full "fired 12 times · last 3 days ago".
  final String? usageTooltip;

  const SongListTile({
    super.key,
    required this.song,
    required this.isSelected,
    this.isHighlighted = false,
    this.searchQuery,
    this.lyricMatch,
    required this.onTap,
    this.onDoubleTap,
    this.onFilterArtist,
    this.onEdit,
    this.onDelete,
    this.disambiguateTitle = false,
    this.usageLabel,
    this.usageTooltip,
  });

  @override
  State<SongListTile> createState() => _SongListTileState();
}

class _SongListTileState extends State<SongListTile> {
  int _lastTapTime = 0;

  // Pagination stats for the multi-part badge. Cached on (song id, Lines Per
  // Slide, content fingerprint) so the rebuild storm from
  // selecting/searching never re-paginates the section list of every
  // visible tile — while a lyric edit still invalidates the badge.
  String? _statsSongId;
  int? _statsLines;
  int? _statsFingerprint;
  int _totalSlides = 0;
  int _splitSections = 0;

  /// The shipped catalogue and extension library rows are metadata-only —
  /// their sections are filled from the local lyrics cache on first display.
  /// Counting slides off [widget.song] left every tile at "0" even when the
  /// right-hand pane had the full lyrics. Keep the resolved copy here so the
  /// badge matches what the operator sees when they open the song.
  late SongItem _displaySong;

  @override
  void initState() {
    super.initState();
    _displaySong = widget.song;
    ExtensionService.instance.addListener(_onExtensionsChanged);
    _resolveLyrics();
  }

  @override
  void dispose() {
    ExtensionService.instance.removeListener(_onExtensionsChanged);
    super.dispose();
  }

  /// Content can finish loading (or be enabled) after the tile first built.
  /// Retry only while this tile is still showing an empty badge — no work
  /// once lyrics have arrived.
  void _onExtensionsChanged() {
    if (mounted && _displaySong.sections.isEmpty) _resolveLyrics();
  }

  @override
  void didUpdateWidget(covariant SongListTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.song.id != widget.song.id) {
      _displaySong = widget.song;
      _resolveLyrics();
    }
  }

  void _resolveLyrics() {
    if (_displaySong.sections.isNotEmpty) return;
    unawaited(() async {
      try {
        final resolved = await SongEngine.instance.resolveForDisplay(
          widget.song,
        );
        if (!mounted || resolved.sections.isEmpty) return;
        setState(() => _displaySong = resolved);
      } catch (_) {
        // A tile is a badge, not a gate: leave the count at 0 until the
        // content is available rather than failing the whole list.
      }
    }());
  }

  void _ensureSlideStats() {
    final lines = DisplaySyncService.instance.state.theme.slideLines;
    // O(sections): raw stored line counts per section. Split structure is a
    // pure function of the expanded runs, so any edit that adds, removes or
    // re-times a line changes this sum and busts the cache.
    var fingerprint = _displaySong.sections.length;
    for (final section in _displaySong.sections) {
      fingerprint = fingerprint * 31 + section.lines.length;
    }
    if (_statsSongId == _displaySong.id &&
        _statsLines == lines &&
        _statsFingerprint == fingerprint) {
      return;
    }
    final slides = SongArrangementService.instance.slides(
      _displaySong,
      maxLinesPerSlide: lines,
    );
    final split = <int>{};
    for (final slide in slides) {
      if (slide.partCount > 1) split.add(slide.sectionIndex);
    }
    _statsSongId = _displaySong.id;
    _statsLines = lines;
    _statsFingerprint = fingerprint;
    _totalSlides = slides.length;
    _splitSections = split.length;
  }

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

    final highlighted = widget.isHighlighted && !widget.isSelected;
    final bg = widget.isSelected
        ? (isDark
              ? colors.goldPrimary.withAlpha(40)
              : colors.goldPrimary.withAlpha(25))
        : highlighted
        ? colors.goldPrimary.withAlpha(isDark ? 20 : 14)
        : (isDark ? colors.surface.withAlpha(30) : Colors.white.withAlpha(190));

    final border = widget.isSelected
        ? colors.goldPrimary
        : highlighted
        ? colors.goldPrimary.withAlpha(170)
        : colors.borderSubtle;

    _ensureSlideStats();

    final lyricMatch =
        widget.lyricMatch ??
        ((widget.searchQuery != null && widget.searchQuery!.trim().isNotEmpty)
            ? SongSearchRanker.findBestLyricMatch(
                _displaySong,
                widget.searchQuery!,
              )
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
                width: widget.isSelected
                    ? 1.4
                    : highlighted
                    ? 1.2
                    : 1.0,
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
                          fontSize: widget.disambiguateTitle ? 11.5 : 11,
                          fontWeight: widget.disambiguateTitle
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: widget.disambiguateTitle
                              ? colors.textPrimary
                              : colors.textSecondary,
                        ),
                        highlightStyle: OutfitStyle.get(
                          fontSize: widget.disambiguateTitle ? 11.5 : 11,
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
                                color:
                                    (widget.isSelected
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
                                  backgroundColor: colors.goldPrimary.withAlpha(
                                    widget.isSelected ? 50 : 35,
                                  ),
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
                // Usage pill (Most Used / Recent shelves): how many times this
                // song has been fired live, or how long ago — the reason the
                // shelf is in that order at all.
                if (widget.usageLabel != null) ...[
                  Tooltip(
                    message: widget.usageTooltip ?? widget.usageLabel!,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primary.withAlpha(isDark ? 38 : 28),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: colors.primary.withAlpha(isDark ? 95 : 80),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.local_fire_department_rounded,
                            size: 10,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            widget.usageLabel!,
                            style: OutfitStyle.get(
                              color: colors.primary,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
                // Continuation-slide indicator: some section of this song
                // paginates, so the operator sees from the library that there
                // are extra sheets to fire — and how many slides the song has
                // in all — before arming it.
                if (_splitSections > 0) ...[
                  Tooltip(
                    message:
                        '$_splitSections of ${_displaySong.sections.length} sections continue on extra slides — $_totalSlides slides in all',
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.goldPrimary.withAlpha(isDark ? 45 : 35),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: colors.goldPrimary.withAlpha(
                            isDark ? 120 : 95,
                          ),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.view_carousel_outlined,
                            size: 10,
                            color: colors.goldPrimary,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '$_totalSlides',
                            style: OutfitStyle.get(
                              color: colors.goldPrimary,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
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
                    '${_displaySong.sections.length}',
                    style: OutfitStyle.get(
                      color: widget.isSelected
                          ? colors.goldPrimary
                          : colors.primary,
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
