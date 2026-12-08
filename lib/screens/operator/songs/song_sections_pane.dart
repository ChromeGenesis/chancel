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

  const SongSectionsPane({
    super.key,
    required this.song,
    this.onEditSong,
    this.onDeleteSong,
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

  Widget _arrangementBar(ChancelColors colors) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: colors.goldPrimary.withAlpha(24),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.goldPrimary.withAlpha(90)),
      ),
      child: Row(
        children: [
          Icon(Icons.drag_indicator, size: 15, color: colors.goldPrimary),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              'ARRANGING · drag to reorder',
              style: OutfitStyle.get(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: colors.goldPrimary,
              ),
            ),
          ),
          GlassButton(
            label: 'Reset',
            fontSize: 11,
            icon: const Icon(Icons.restore, size: 13),
            onPressed: _reset,
          ),
          const SizedBox(width: 6),
          GlassButton(
            label: 'Done',
            fontSize: 11,
            isPrimary: true,
            onPressed: () => setState(() => _arranging = false),
          ),
        ],
      ),
    );
  }

  Widget _restoreRow(ChancelColors colors) {
    final used = _entries.map((e) => e.sectionIndex).toSet();
    final archived = <int>[
      for (var i = 0; i < widget.song.sections.length; i++)
        if (!used.contains(i)) i,
    ];
    if (archived.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'ARCHIVED',
            style: OutfitStyle.get(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
              color: colors.textSecondary,
            ),
          ),
          for (final index in archived)
            GlassChip(
              label: widget.song.sections[index].name,
              icon: const Icon(Icons.add, size: 12),
              isSelected: false,
              onTap: () => _updateEntries([
                ..._entries,
                SongArrangementEntry(sectionIndex: index),
              ]),
            ),
        ],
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

    return GlassMorphicCard(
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
              const SizedBox(width: 8),
              GlassIconButton(
                icon: Icons.reorder,
                tooltip: _arranging
                    ? 'Finish arranging'
                    : 'Arrange sections in place',
                iconColor: colors.goldPrimary,
                isActive: _arranging,
                size: 34,
                iconSize: 16,
                onPressed: () => setState(() => _arranging = !_arranging),
              ),
              if (SongEngine.instance.isCustomSong(widget.song.id)) ...[
                const SizedBox(width: 6),
                GlassIconButton(
                  icon: Icons.edit_outlined,
                  tooltip: 'Edit this song',
                  iconColor: colors.goldPrimary,
                  size: 34,
                  iconSize: 16,
                  onPressed: widget.onEditSong,
                ),
                const SizedBox(width: 6),
                GlassIconButton(
                  icon: Icons.delete_outline,
                  tooltip: 'Delete this song',
                  iconColor: colors.roseDanger,
                  size: 34,
                  iconSize: 16,
                  onPressed: widget.onDeleteSong,
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (_arranging) _arrangementBar(colors),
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
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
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
                if (_arranging) _restoreRow(colors),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// One section card: header with a sub-slide pill when paginated, inline
  /// part chips that fire any sub-slide directly, then the lyric rows.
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
    final livePartIndex = isLive ? (liveSlide?.partIndex ?? 0) : -1;

    Widget tile = GlassMorphicCard(
      isSelected: isLive && !entry.hidden,
      padding: const EdgeInsets.all(12),
      onTap: _arranging
          ? null
          : () {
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
          if (_arranging) ...[
            Row(
              children: [
                Icon(Icons.drag_indicator, size: 16, color: colors.goldPrimary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'DRAG TO REORDER',
                    style: OutfitStyle.get(
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                      color: colors.goldPrimary,
                    ),
                  ),
                ),
                GlassIconButton(
                  icon: entry.hidden
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  tooltip: entry.hidden
                      ? 'Show in projection'
                      : 'Hide from projection',
                  size: 28,
                  iconSize: 14,
                  onPressed: () {
                    final entries = List<SongArrangementEntry>.from(_entries);
                    entries[position] = entry.copyWith(hidden: !entry.hidden);
                    _updateEntries(entries);
                  },
                ),
                GlassIconButton(
                  icon: Icons.remove,
                  tooltip: 'Fewer repeats',
                  size: 28,
                  iconSize: 14,
                  onPressed: entry.repeats <= 1
                      ? null
                      : () {
                          final entries = List<SongArrangementEntry>.from(
                            _entries,
                          );
                          entries[position] = entry.copyWith(
                            repeats: entry.repeats - 1,
                          );
                          _updateEntries(entries);
                        },
                ),
                Text(
                  '${entry.repeats}×',
                  style: OutfitStyle.get(
                    fontSize: 11,
                    color: colors.textSecondary,
                  ),
                ),
                GlassIconButton(
                  icon: Icons.add,
                  tooltip: 'More repeats',
                  size: 28,
                  iconSize: 14,
                  onPressed: entry.repeats >= 9
                      ? null
                      : () {
                          final entries = List<SongArrangementEntry>.from(
                            _entries,
                          );
                          entries[position] = entry.copyWith(
                            repeats: entry.repeats + 1,
                          );
                          _updateEntries(entries);
                        },
                ),
                GlassIconButton(
                  icon: Icons.archive_outlined,
                  tooltip: 'Archive from arrangement',
                  size: 28,
                  iconSize: 14,
                  onPressed: () {
                    final entries = List<SongArrangementEntry>.from(_entries)
                      ..removeAt(position);
                    _updateEntries(entries);
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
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
            ],
          ),
          if (partCount > 1 && !_arranging) ...[
            const SizedBox(height: 7),
            SongSlidePartNav(
              partCount: partCount,
              activePartIndex: livePartIndex,
              sectionLabel: section.name,
              onSelectPart: (part) {
                final slide = parts.firstWhere(
                  (s) => s.partIndex == part,
                  orElse: () => parts.first,
                );
                displaySync.setLiveSongSlide(slide);
              },
            ),
          ],
          const SizedBox(height: 6),
          ...SongSection.collapseRuns(section.renderedLines).map((run) {
            final parsed = ParsedLyricLine.parse(run.line);
            return Padding(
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
            );
          }),
        ],
      ),
    );

    return Opacity(
      key: ValueKey('arrange-$position-$idx-${entry.repeats}-${entry.hidden}'),
      opacity: entry.hidden ? 0.45 : 1,
      child: tile,
    );
  }
}
