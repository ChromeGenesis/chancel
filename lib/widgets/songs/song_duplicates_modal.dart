import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/song_duplicate_finder.dart';
import '../../services/song_engine.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';

/// Reviews probable duplicate songs and merges the ones the operator confirms.
///
/// Only the operator's own (custom) rows can be merged: the shipped library
/// lives in the read-only worship_songs.db asset, and silently rewriting it
/// under the operator would be indistinguishable from the app losing songs.
/// Groups that contain shipped rows are shown anyway — with the export path
/// spelled out — because "these two are the same hymn" is exactly what the
/// maintainer needs to know when the next data release is cut.
class SongDuplicatesModal extends StatefulWidget {
  final VoidCallback? onMerged;

  const SongDuplicatesModal({super.key, this.onMerged});

  static Future<void> show(BuildContext context, {VoidCallback? onMerged}) {
    return showDialog(
      context: context,
      barrierColor: Colors.black.withAlpha(180),
      builder: (_) => SongDuplicatesModal(onMerged: onMerged),
    );
  }

  @override
  State<SongDuplicatesModal> createState() => _SongDuplicatesModalState();
}

class _SongDuplicatesModalState extends State<SongDuplicatesModal> {
  final SongEngine _engine = SongEngine.instance;
  late List<SongDuplicateGroup> _groups;

  /// Chosen keeper per group (defaults to the finder's suggestion).
  final Map<String, String> _keepers = {};

  /// Groups the operator has judged "not duplicates" this session.
  final Set<String> _dismissed = {};

  int _mergedCount = 0;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  void _scan() {
    _groups = SongDuplicateFinder.find(
      _engine.songs,
      // Title-only groups need the operator's own rows to be worth showing.
      customIds: {for (final s in _engine.customSongs) s.id},
    );
    _keepers
      ..clear()
      ..addEntries(
        _groups.map((g) => MapEntry(g.titleKey, g.suggestedKeeper.id)),
      );
  }

  bool _isCustom(SongItem song) => _engine.isCustomSong(song.id);

  void _merge(SongDuplicateGroup group, String keepId) {
    final drops = group.songs
        .where((s) => s.id != keepId && _isCustom(s))
        .map((s) => s.id)
        .toList();
    final removed = _engine.mergeCustomSongs(keepId, drops);
    if (removed == 0) return;
    setState(() {
      _mergedCount += removed;
      _dismissed.add(group.titleKey);
      _scan();
    });
    widget.onMerged?.call();
  }

  String _strengthLabel(DuplicateStrength strength) => switch (strength) {
    DuplicateStrength.identicalCopy => 'IDENTICAL COPY',
    DuplicateStrength.sameLyrics => 'SAME LYRICS, DIFFERENT TITLE',
    DuplicateStrength.sameTitleArtist => 'SAME TITLE & ARTIST',
    DuplicateStrength.sameTitle => 'SAME TITLE',
  };

  String _strengthDetail(DuplicateStrength strength) => switch (strength) {
    DuplicateStrength.identicalCopy =>
      'Title, artist and lyrics all match — safe to merge.',
    DuplicateStrength.sameLyrics =>
      'The lyrics match word for word but the titles differ.',
    DuplicateStrength.sameTitleArtist =>
      'Same title and artist; the lyrics differ, so one may be an edit.',
    DuplicateStrength.sameTitle =>
      'Only the title matches. Check the artists before merging.',
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final visible = _groups
        .where((g) => !_dismissed.contains(g.titleKey))
        .toList();

    return GlassModalShell(
      width: 760,
      maxHeight: 780,
      // Overlapping twins — matches the library button that opens this modal.
      // The copy glyph read as "copy to clipboard".
      icon: Icon(Icons.filter_none, color: colors.goldPrimary, size: 20),
      title: 'Duplicate Songs',
      subtitle: _mergedCount > 0
          ? '${_engine.songs.length} songs · $_mergedCount removed so far'
          : 'Review what looks like the same song twice',
      actions: [
        if (_mergedCount > 0)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              '$_mergedCount duplicate${_mergedCount == 1 ? '' : 's'} removed',
              style: OutfitStyle.get(
                fontSize: 11.5,
                color: colors.textSecondary,
              ),
            ),
          ),
        GlassButton(
          label: 'Done',
          isPrimary: true,
          icon: const Icon(Icons.check, size: 14),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      body: SizedBox(
        height: 560,
        child: visible.isEmpty
            ? const Center(
                child: MediaEmptyState(
                  icon: Icons.verified_outlined,
                  title: 'No Duplicates Found',
                  subtitle:
                      'Groups by folded title, artist and lyrics — nothing to '
                      'merge right now',
                ),
              )
            : ListView.separated(
                itemCount: visible.length,
                separatorBuilder: (_, _) => const SizedBox(height: 14),
                itemBuilder: (context, index) =>
                    _buildGroup(context, visible[index]),
              ),
      ),
    );
  }

  Widget _buildGroup(BuildContext context, SongDuplicateGroup group) {
    final colors = context.colors;
    final keepId = _keepers[group.titleKey] ?? group.suggestedKeeper.id;
    // Only the operator's own rows can be deleted; a shipped row may still be
    // the keeper (that is the common case — the duplicate is the hand-typed
    // copy), so mergeability is about the rows that would go.
    final droppable = group.songs
        .where((s) => s.id != keepId && _isCustom(s))
        .length;
    final canMerge = droppable > 0;
    final hasShippedRows = group.songs.any((s) => !_isCustom(s));

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceVariant.withAlpha(context.isDark ? 120 : 160),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.borderGlass),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome_motion_outlined,
                size: 13,
                color: colors.goldPrimary,
              ),
              const SizedBox(width: 6),
              Expanded(child: SectionLabel(_strengthLabel(group.strength))),
              Tooltip(
                message: 'Not duplicates — hide this group',
                child: GlassButton(
                  label: 'Keep apart',
                  fontSize: 10.5,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  onPressed: () =>
                      setState(() => _dismissed.add(group.titleKey)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _strengthDetail(group.strength),
            style: OutfitStyle.get(fontSize: 10.5, color: colors.textSecondary),
          ),
          const SizedBox(height: 10),
          for (final song in group.songs)
            _buildSongRow(context, group, song, keepId),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  canMerge
                      ? 'Merging deletes ${droppable == 1 ? 'the other card' : 'the other cards'} '
                            'and adds their firing history to the one you keep.'
                      : hasShippedRows
                      ? 'Every duplicate here ships in the library, so nothing '
                            'can be deleted in-app. Run '
                            'scripts/dedupe_worship_songs.py against '
                            'assets/data/worship_songs.db to fix them for every '
                            'install.'
                      : 'Pick a different row to keep.',
                  style: OutfitStyle.get(
                    fontSize: 10.5,
                    color: colors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              GlassButton(
                label: 'Keep selected, merge rest',
                fontSize: 11,
                isPrimary: true,
                onPressed: canMerge ? () => _merge(group, keepId) : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSongRow(
    BuildContext context,
    SongDuplicateGroup group,
    SongItem song,
    String keepId,
  ) {
    final colors = context.colors;
    final isKeeper = song.id == keepId;
    final isCustom = _isCustom(song);
    final usage = _engine.usageCountFor(song.id);

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: HoverBuilder(
        builder: (context, isHovered) => GestureDetector(
          onTap: () => setState(() => _keepers[group.titleKey] = song.id),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isKeeper
                  ? colors.goldPrimary.withAlpha(28)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: isKeeper
                    ? colors.goldPrimary.withAlpha(140)
                    : isHovered
                    ? colors.border.withAlpha(90)
                    : colors.borderSubtle,
                width: isKeeper ? 1.3 : 1.0,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isKeeper
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 14,
                  color: isKeeper ? colors.goldPrimary : colors.textMuted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        song.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: OutfitStyle.get(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: colors.foreground,
                        ),
                      ),
                      Text(
                        song.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: OutfitStyle.get(
                          fontSize: 10.5,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                InfoPill(
                  label: isCustom ? 'CUSTOM' : 'LIBRARY',
                  color: isCustom ? colors.primary : colors.textMuted,
                ),
                const SizedBox(width: 5),
                InfoPill(
                  label: '${song.sections.length} sections',
                  color: colors.textSecondary,
                ),
                if (usage > 0) ...[
                  const SizedBox(width: 5),
                  InfoPill(label: '×$usage', color: colors.goldPrimary),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
