import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/song_arrangement_service.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';

/// Edits a song's saved play order without touching the canonical lyrics.
class SongArrangementModal extends StatefulWidget {
  final SongItem song;
  final VoidCallback? onSaved;
  final ValueChanged<LiveSongSlidePayload>? onFire;

  const SongArrangementModal({
    super.key,
    required this.song,
    this.onSaved,
    this.onFire,
  });

  static Future<void> show(
    BuildContext context,
    SongItem song, {
    VoidCallback? onSaved,
    ValueChanged<LiveSongSlidePayload>? onFire,
  }) async {
    await showDialog<void>(
      context: context,
      barrierColor: ChancelColors.modalBarrier,
      builder: (_) =>
          SongArrangementModal(song: song, onSaved: onSaved, onFire: onFire),
    );
  }

  @override
  State<SongArrangementModal> createState() => _SongArrangementModalState();
}

class _SongArrangementModalState extends State<SongArrangementModal> {
  late SongArrangement _arrangement;

  @override
  void initState() {
    super.initState();
    _arrangement =
        SongArrangementService.instance.get(widget.song.id) ??
        SongArrangement.defaultFor(widget.song);
  }

  SongArrangement get _effective => SongArrangement(
    songId: widget.song.id,
    name: _arrangement.name,
    entries: _arrangement.entries,
  );

  List<int> get _usedIndexes =>
      _arrangement.entries.map((e) => e.sectionIndex).toSet().toList();

  List<LiveSongSlidePayload> get _slides =>
      SongArrangementService.instance.slides(widget.song, maxLinesPerSlide: 5);

  void _setEntry(int index, SongArrangementEntry entry) {
    final entries = List<SongArrangementEntry>.from(_arrangement.entries);
    entries[index] = entry;
    setState(
      () => _arrangement = SongArrangement(
        songId: _arrangement.songId,
        name: _arrangement.name,
        entries: entries,
      ),
    );
  }

  Future<void> _save({bool fire = false}) async {
    await SongArrangementService.instance.save(_effective);
    if (!mounted) return;
    if (fire && _slides.isNotEmpty) {
      widget.onFire?.call(_slides.first);
    }
    widget.onSaved?.call();
    Navigator.of(context).pop();
  }

  Widget _entryTile(
    int index,
    SongArrangementEntry entry,
    ChancelColors colors,
  ) {
    final section = widget.song.sections[entry.sectionIndex];
    return Opacity(
      key: ValueKey('arrangement-$index-${entry.sectionIndex}'),
      opacity: entry.hidden ? 0.45 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: colors.surfaceVariant.withAlpha(90),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.border.withAlpha(80)),
        ),
        child: Row(
          children: [
            Icon(Icons.drag_indicator, size: 18, color: colors.textMuted),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    section.name,
                    style: OutfitStyle.get(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: colors.textPrimary,
                    ),
                  ),
                  if (entry.repeats > 1)
                    Text(
                      'Repeated ${entry.repeats}×',
                      style: OutfitStyle.get(
                        fontSize: 10,
                        color: colors.goldPrimary,
                      ),
                    ),
                ],
              ),
            ),
            GlassIconButton(
              icon: entry.hidden
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              tooltip: entry.hidden
                  ? 'Unhide in projection'
                  : 'Hide from projection',
              size: 28,
              iconSize: 14,
              onPressed: () =>
                  _setEntry(index, entry.copyWith(hidden: !entry.hidden)),
            ),
            GlassIconButton(
              icon: Icons.remove,
              tooltip: 'Fewer repeats',
              size: 28,
              iconSize: 14,
              onPressed: entry.repeats <= 1
                  ? null
                  : () => _setEntry(
                      index,
                      entry.copyWith(repeats: entry.repeats - 1),
                    ),
            ),
            Text(
              '${entry.repeats}×',
              style: OutfitStyle.get(fontSize: 12, color: colors.textSecondary),
            ),
            GlassIconButton(
              icon: Icons.add,
              tooltip: 'More repeats',
              size: 28,
              iconSize: 14,
              onPressed: entry.repeats >= 9
                  ? null
                  : () => _setEntry(
                      index,
                      entry.copyWith(repeats: entry.repeats + 1),
                    ),
            ),
            GlassIconButton(
              icon: Icons.archive_outlined,
              tooltip: 'Archive from arrangement',
              size: 28,
              iconSize: 14,
              onPressed: () {
                final entries = List<SongArrangementEntry>.from(
                  _arrangement.entries,
                )..removeAt(index);
                setState(
                  () => _arrangement = SongArrangement(
                    songId: _arrangement.songId,
                    name: _arrangement.name,
                    entries: entries,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final used = _usedIndexes.toSet();
    final available = <int>[
      for (var i = 0; i < widget.song.sections.length; i++)
        if (!used.contains(i)) i,
    ];

    return GlassModalShell(
      width: 940,
      maxHeight: 760,
      icon: Icon(Icons.reorder, size: 18, color: colors.goldPrimary),
      title: 'Arrange "${widget.song.title}"',
      subtitle:
          'Drag to reorder · hide · repeat · archive — lyrics stay unchanged',
      scrollable: false,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionLabel('PLAY ORDER'),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 380,
                      child: ReorderableListView.builder(
                        onReorder: (oldIndex, newIndex) {
                          if (newIndex > oldIndex) newIndex--;
                          final entries = List<SongArrangementEntry>.from(
                            _arrangement.entries,
                          );
                          final moved = entries.removeAt(oldIndex);
                          entries.insert(newIndex, moved);
                          setState(
                            () => _arrangement = SongArrangement(
                              songId: _arrangement.songId,
                              name: _arrangement.name,
                              entries: entries,
                            ),
                          );
                        },
                        itemCount: _arrangement.entries.length,
                        itemBuilder: (context, index) => _entryTile(
                          index,
                          _arrangement.entries[index],
                          colors,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 22),
              SizedBox(
                width: 260,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionLabel('AVAILABLE SECTIONS'),
                    const SizedBox(height: 8),
                    if (available.isEmpty)
                      Text(
                        'All sections are in the arrangement.',
                        style: OutfitStyle.get(
                          fontSize: 12,
                          color: colors.textSecondary,
                        ),
                      ),
                    for (final index in available)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.song.sections[index].name,
                                style: OutfitStyle.get(
                                  fontSize: 12,
                                  color: colors.textPrimary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            GlassIconButton(
                              icon: Icons.add,
                              tooltip: 'Add to arrangement',
                              size: 28,
                              iconSize: 14,
                              onPressed: () {
                                final entries =
                                    List<SongArrangementEntry>.from(
                                      _arrangement.entries,
                                    )..add(
                                      SongArrangementEntry(sectionIndex: index),
                                    );
                                setState(
                                  () => _arrangement = SongArrangement(
                                    songId: _arrangement.songId,
                                    name: _arrangement.name,
                                    entries: entries,
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        GlassButton(
          label: 'Reset',
          icon: const Icon(Icons.restore, size: 14),
          onPressed: () => setState(
            () => _arrangement = SongArrangement.defaultFor(widget.song),
          ),
        ),
        const SizedBox(width: 8),
        GlassButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 8),
        GlassButton(
          label: 'Save',
          icon: const Icon(Icons.save_outlined, size: 14),
          onPressed: () => _save(),
        ),
        const SizedBox(width: 8),
        GlassButton(
          label: 'Save & Fire',
          isPrimary: true,
          icon: const Icon(Icons.play_arrow, size: 14),
          onPressed: () => _save(fire: true),
        ),
      ],
    );
  }
}
