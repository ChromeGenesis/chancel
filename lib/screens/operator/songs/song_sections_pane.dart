import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/song_arrangement_service.dart';
import '../../../services/song_engine.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

/// "Song Sections Clicker" panel: header (title, section count, artist/key,
/// edit/delete actions for custom songs) and the section slide list. Tapping
/// a section projects it live via [DisplaySyncService].
///
/// Arrangement mode edits the play order in place — no second modal or
/// window. Drag a tile to reorder it, hide it, repeat it or archive it;
/// changes save immediately and Reset restores the canonical order.
class SongSectionsPane extends StatefulWidget {
  final SongItem song;
  final VoidCallback? onEditSong;
  final VoidCallback? onDeleteSong;

  /// Focus target for the slide transport. The operator screen routes the
  /// arrow keys through [DisplaySyncService.moveSongSlide]; moving focus here
  /// after a section or sub-slide is fired keeps those keys out of the search
  /// field, where they would only move the caret.
  final FocusNode? focusNode;

  const SongSectionsPane({
    super.key,
    required this.song,
    this.onEditSong,
    this.onDeleteSong,
    this.focusNode,
  });

  @override
  State<SongSectionsPane> createState() => _SongSectionsPaneState();
}

class _SongSectionsPaneState extends State<SongSectionsPane> {
  bool _arranging = false;

  SongArrangement _arrangement() =>
      SongArrangementService.instance.get(widget.song.id) ??
      SongArrangement.defaultFor(widget.song);

  List<SongArrangementEntry> get _entries => _arrangement().entries;

  Future<void> _updateEntries(List<SongArrangementEntry> entries) async {
    final existing = _arrangement();
    await SongArrangementService.instance.save(
      SongArrangement(
        songId: widget.song.id,
        name: existing.name,
        entries: entries,
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _reset() async {
    await SongArrangementService.instance.reset(widget.song.id);
    if (mounted) setState(() {});
  }

  void _archive(int position) {
    final entries = List<SongArrangementEntry>.from(_entries);
    final entry = entries.removeAt(position);
    entries.add(entry.copyWith(hidden: true));
    _updateEntries(entries);
  }

  void _unarchive(int position) {
    final entries = List<SongArrangementEntry>.from(_entries);
    final entry = entries.removeAt(position);
    final restored = entry.copyWith(hidden: false);
    var insertAt = 0;
    while (insertAt < entries.length &&
        !entries[insertAt].hidden &&
        entries[insertAt].sectionIndex < restored.sectionIndex) {
      insertAt++;
    }
    entries.insert(insertAt, restored);
    _updateEntries(entries);
  }

  Future<void> _showSongMenu(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final anchor = box.localToGlobal(
      Offset(box.size.width, box.size.height + 4),
    );

    final selected = await showGlassContextMenu<String>(
      context: context,
      // Right-align the menu under the overflow icon instead of letting it
      // run past the edge of the pane.
      globalPos: Offset(anchor.dx - 168, anchor.dy),
      width: 168,
      items: [
        if (SongArrangementService.instance.get(widget.song.id) != null)
          const GlassContextMenuItem(
            value: 'reset',
            label: 'Reset arrangement',
            icon: Icons.restore,
          ),
        if (SongEngine.instance.isCustomSong(widget.song.id)) ...[
          const GlassContextMenuItem(
            value: 'edit',
            label: 'Edit song',
            icon: Icons.edit_outlined,
          ),
          const GlassContextMenuItem(
            value: 'delete',
            label: 'Delete song',
            icon: Icons.delete_outline,
            isDanger: true,
          ),
        ],
      ],
    );

    if (!mounted || selected == null) return;
    switch (selected) {
      case 'reset':
        await _reset();
      case 'edit':
        widget.onEditSong?.call();
      case 'delete':
        widget.onDeleteSong?.call();
    }
  }

  /// Bare header action: no bordered button box, just an icon that gains a
  /// quiet halo on hover. The active arrange mode is the only persistent
  /// state, so it gets the gold treatment instead of a filled button.
  Widget _headerAction({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool isActive = false,
  }) {
    return Semantics(
      button: true,
      child: Tooltip(
        message: tooltip,
        child: HoverBuilder(
          cursor: SystemMouseCursors.click,
          builder: (context, isHovered) {
            final colors = context.colors;
            return GestureDetector(
              onTap: onTap,
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: isActive
                      ? colors.goldPrimary.withAlpha(18)
                      : (isHovered
                            ? colors.surfaceGlass.withAlpha(45)
                            : Colors.transparent),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(
                  icon,
                  size: 18,
                  color: isActive
                      ? colors.goldPrimary
                      : (isHovered ? colors.textPrimary : colors.textSecondary),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final displaySync = DisplaySyncService.instance;
    final colors = context.colors;
    final arrangementService = SongArrangementService.instance;
    final arrangement = _arrangement();
    final allSlides = arrangementService.slides(
      widget.song,
      maxLinesPerSlide: displaySync.state.theme.slideLines,
    );
    final hasSavedArrangement =
        SongArrangementService.instance.get(widget.song.id) != null;
    final hasSongMenu =
        SongEngine.instance.isCustomSong(widget.song.id) || hasSavedArrangement;

    return Focus(
      focusNode: widget.focusNode,
      child: GlassMorphicCard(
        padding: const EdgeInsets.all(14),
        style: const GlassCardStyle(
          backgroundAlpha: 45,
          borderAlpha: 40,
          blurSigma: 0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.song.title,
                        style: OutfitStyle.get(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: colors.foreground,
                          letterSpacing: -0.2,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Tooltip(
                            message:
                                '${widget.song.sections.length} '
                                '${widget.song.sections.length == 1 ? "Section" : "Sections"}',
                            child: InfoPill(
                              label: '${widget.song.sections.length}',
                              color: colors.primary,
                              icon: Icons.layers_outlined,
                              fontSize: 10,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${widget.song.artist} • Key of ${widget.song.key}',
                              style: OutfitStyle.get(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: colors.textSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                _headerAction(
                  icon: Icons.swap_vert_rounded,
                  tooltip: _arranging ? 'Finish arranging' : 'Arrange sections',
                  isActive: _arranging,
                  onTap: () => setState(() => _arranging = !_arranging),
                ),
                if (hasSongMenu) ...[
                  const SizedBox(width: 2),
                  Builder(
                    builder: (menuContext) => _headerAction(
                      icon: Icons.more_horiz,
                      tooltip: 'Song options',
                      onTap: () => _showSongMenu(menuContext),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: Column(
                children: [
                  Expanded(
                    child: _arranging
                        ? ReorderableListView.builder(
                            onReorder: (oldIndex, newIndex) {
                              if (newIndex > oldIndex) newIndex--;
                              final entries = List<SongArrangementEntry>.from(
                                _entries,
                              );
                              final moved = entries.removeAt(oldIndex);
                              entries.insert(newIndex, moved);
                              _updateEntries(entries);
                            },
                            buildDefaultDragHandles: false,
                            itemCount: arrangement.entries.length,
                            itemBuilder: (ctx, position) {
                              final entry = arrangement.entries[position];
                              return _sectionTile(
                                context,
                                displaySync,
                                colors,
                                allSlides,
                                entry.sectionIndex,
                                position: position,
                                entry: entry,
                              );
                            },
                          )
                        : ListView.separated(
                            itemCount: arrangement.entries.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (ctx, position) => _sectionTile(
                              context,
                              displaySync,
                              colors,
                              allSlides,
                              arrangement.entries[position].sectionIndex,
                              position: position,
                              entry: arrangement.entries[position],
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// One section card: header with a sub-slide pill when paginated, then the
  /// lyric rows. A paginated section's rows are split into numbered part
  /// tiles; each tile fires its own sub-slide, and tapping the card still
  /// fires the first one. The keyboard's Left/Right steps the flat slide list.
  /// [idx] is the canonical section index, so slide identity stays stable
  /// even when this section has been moved in the arrangement.
  Widget _sectionTile(
    BuildContext context,
    DisplaySyncService displaySync,
    ChancelColors colors,
    List<LiveSongSlidePayload> allSlides,
    int idx, {
    required int position,
    required SongArrangementEntry entry,
  }) {
    final section = widget.song.sections[idx];
    final liveSlide = displaySync.state.activeSongSlide;
    final isLive =
        displaySync.state.contentType == ContentType.song &&
        liveSlide?.songId == widget.song.id &&
        liveSlide?.sectionIndex == idx;
    final parts = allSlides.where((s) => s.sectionIndex == idx).toList();
    final partCount = parts.length;
    // Chip identity is the part's slot in [parts], not its
    // [LiveSongSlidePayload.partIndex]: an arrangement repeat replays the
    // same section, so partIndex runs on across every copy (0..N) while the
    // slot is the only index that identifies the exact slide being fired.
    final activeSlot = isLive
        ? parts.indexWhere((s) => s.slideIndex == liveSlide?.slideIndex)
        : -1;

    Widget tile = GlassMorphicCard(
      isSelected: isLive && !entry.hidden,
      padding: const EdgeInsets.all(12),
      onTap: _arranging
          ? null
          : () {
              widget.focusNode?.requestFocus();
              displaySync.setLiveSongSlide(
                parts.isEmpty
                    ? LiveSongSlidePayload.fromSection(
                        widget.song,
                        section,
                        idx,
                        maxLinesPerSlide: displaySync.state.theme.slideLines,
                      )
                    : parts.first,
              );
            },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                section.name.toUpperCase(),
                style: OutfitStyle.get(
                  color: colors.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                  letterSpacing: 0.5,
                ),
              ),
              if (entry.hidden) ...[
                const SizedBox(width: 6),
                InfoPill(
                  label: 'HIDDEN',
                  icon: Icons.visibility_off_outlined,
                  color: colors.textMuted,
                  fontSize: 9,
                ),
              ],
              if (partCount > 1) ...[
                const SizedBox(width: 6),
                InfoPill(
                  label: '$partCount slides',
                  icon: Icons.view_carousel_outlined,
                  color: colors.primary,
                  fontSize: 10,
                ),
              ],
              // Reserve the archive slot while arranging so the icon can sit
              // on the header's baseline without shifting the title when it
              // appears on hover.
              if (_arranging) ...[const Spacer(), const SizedBox(width: 24)],
            ],
          ),
          const SizedBox(height: 6),
          if (partCount > 1 && !_arranging)
            ..._buildPartGroups(
              parts,
              activeSlot,
              colors,
              section.name,
              displaySync,
            )
          else
            ..._buildLyricRows(
              SongSection.collapseRuns(section.renderedLines),
              colors,
            ),
        ],
      ),
    );

    return Padding(
      key: ValueKey('arrange-$position-$idx-${entry.repeats}-${entry.hidden}'),
      padding: const EdgeInsets.only(bottom: 8),
      child: HoverBuilder(
        cursor: _arranging ? SystemMouseCursors.grab : SystemMouseCursors.click,
        builder: (ctx, hovered) {
          Widget body = Opacity(opacity: entry.hidden ? 0.45 : 1, child: tile);
          if (_arranging) {
            body = ReorderableDragStartListener(index: position, child: body);
          }
          if (!_arranging || (!hovered && !entry.hidden)) return body;
          return Stack(
            children: [
              body,
              Positioned(
                top: 12,
                right: 12,
                child: Semantics(
                  button: true,
                  child: Tooltip(
                    message: entry.hidden
                        ? 'Restore to arrangement'
                        : 'Archive section',
                    child: HoverBuilder(
                      cursor: SystemMouseCursors.click,
                      builder: (context, iconHovered) {
                        return GestureDetector(
                          onTap: () => entry.hidden
                              ? _unarchive(position)
                              : _archive(position),
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: iconHovered
                                  ? colors.surfaceGlass.withAlpha(45)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Icon(
                              entry.hidden
                                  ? Icons.unarchive_outlined
                                  : Icons.archive_outlined,
                              size: 18,
                              color: iconHovered
                                  ? colors.textPrimary
                                  : colors.textSecondary,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// A paginated section keeps its whole lyric in the tile, so each
  /// projectable chunk gets its own tappable numbered group. The number
  /// matches the "N slides" badge on the header; the live chunk's marker
  /// turns gold, which answers "which lines are on slide 2?" without hiding
  /// the rest. Tapping a group fires that exact sub-slide.
  List<Widget> _buildPartGroups(
    List<LiveSongSlidePayload> parts,
    int activeSlot,
    ChancelColors colors,
    String sectionName,
    DisplaySyncService displaySync,
  ) {
    final children = <Widget>[];
    for (var i = 0; i < parts.length; i++) {
      final part = parts[i];
      children.add(
        _SongPartGroup(
          key: ValueKey('song-part-${part.slideIndex}-$i'),
          number: i + 1,
          total: parts.length,
          isActive: i == activeSlot,
          sectionLabel: sectionName,
          onTap: () {
            widget.focusNode?.requestFocus();
            displaySync.setLiveSongSlide(part);
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _buildLyricRows(
              SongSection.collapseRuns(part.lines),
              colors,
            ),
          ),
        ),
      );
    }
    return children;
  }

  /// Shared lyric row renderer: primary line, optional translation, and the
  /// collapsed-repeat badge. Kept as one list builder so the annotated part
  /// groups and the ordinary single-slide body cannot drift apart.
  List<Widget> _buildLyricRows(
    List<({String line, int count})> runs,
    ChancelColors colors,
  ) {
    final rows = <Widget>[];
    for (final run in runs) {
      final parsed = ParsedLyricLine.parse(run.line);
      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2.5),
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
                        color: colors.foreground,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                  ),
                  if (run.count > 1) ...[
                    const SizedBox(width: 5),
                    InfoPill(
                      label: '×${run.count}',
                      icon: Icons.repeat,
                      color: colors.goldPrimary,
                      fontSize: 10.5,
                    ),
                  ],
                ],
              ),
              if (parsed.hasTranslation)
                Padding(
                  padding: const EdgeInsets.only(top: 2.0),
                  child: Text(
                    parsed.translation!,
                    style: OutfitStyle.get(
                      color: colors.primary.withAlpha(220),
                      fontSize: 11.5,
                      fontStyle: FontStyle.italic,
                      height: 1.3,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return rows;
  }
}

/// Tappable lyric group for one projectable sub-slide of a paginated
/// section. The whole group is the hit target, not just its number, so the
/// operator can tap the lines they see on screen and project that chunk.
class _SongPartGroup extends StatelessWidget {
  final int number;
  final int total;
  final bool isActive;
  final String sectionLabel;
  final VoidCallback onTap;
  final Widget child;

  const _SongPartGroup({
    super.key,
    required this.number,
    required this.total,
    required this.isActive,
    required this.sectionLabel,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: HoverBuilder(
        cursor: SystemMouseCursors.click,
        builder: (context, hovered) {
          final fill = isActive
              ? colors.goldPrimary.withAlpha(isDark ? 30 : 22)
              : hovered
              ? colors.primary.withAlpha(isDark ? 28 : 18)
              : colors.surfaceVariant.withAlpha(isDark ? 85 : 130);
          final border = isActive
              ? colors.goldPrimary.withAlpha(150)
              : hovered
              ? colors.primary.withAlpha(120)
              : colors.borderSubtle.withAlpha(75);
          return Semantics(
            button: true,
            label:
                'Project $sectionLabel, part $number of $total'
                '${isActive ? ', on air' : ''}',
            child: Tooltip(
              message: 'Project $sectionLabel, part $number of $total',
              waitDuration: const Duration(milliseconds: 350),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                child: AnimatedContainer(
                  width: double.infinity,
                  duration: const Duration(milliseconds: 140),
                  padding: const EdgeInsets.fromLTRB(7, 6, 7, 7),
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: border,
                      width: isActive ? 1.1 : 0.8,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SongPartRule(
                        number: number,
                        total: total,
                        isActive: isActive,
                      ),
                      const SizedBox(height: 4),
                      child,
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Numbered hairline between the projectable chunks of one paginated
/// section. Quiet by default; the live chunk gets the gold marker so the
/// operator can find the lines behind the current chip at a glance.
class _SongPartRule extends StatelessWidget {
  final int number;
  final int total;
  final bool isActive;

  const _SongPartRule({
    required this.number,
    required this.total,
    required this.isActive,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    return Semantics(
      label: 'Part $number of $total${isActive ? ', on air' : ''}',
      child: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 17,
            height: 17,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isActive
                  ? colors.goldPrimary
                  : colors.surfaceVariant.withAlpha(isDark ? 200 : 255),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: isActive
                    ? colors.goldPrimary
                    : colors.borderSubtle.withAlpha(110),
                width: 0.8,
              ),
            ),
            child: Text(
              '$number',
              style: OutfitStyle.get(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                height: 1.0,
                color: isActive ? colors.liveBadgeText : colors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              height: 0.8,
              color: isActive
                  ? colors.goldPrimary.withAlpha(110)
                  : colors.divider,
            ),
          ),
        ],
      ),
    );
  }
}
