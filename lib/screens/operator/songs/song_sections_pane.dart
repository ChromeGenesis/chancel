import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/song_engine.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

/// "Song Sections Clicker" panel: header (title, section count, artist/key,
/// edit/delete actions for custom songs) and the section slide list. Tapping
/// a section projects it live via [DisplaySyncService].
class SongSectionsPane extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final displaySync = DisplaySyncService.instance;
    final colors = context.colors;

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
                      song.title,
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
                              '${song.sections.length} ${song.sections.length == 1 ? "Section" : "Sections"}',
                          child: InfoPill(
                            label: '${song.sections.length}',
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
                            '${song.artist} • Key of ${song.key}',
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
              if (SongEngine.instance.isCustomSong(song.id)) ...[
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GlassIconButton(
                      icon: Icons.edit_outlined,
                      tooltip: 'Edit this song',
                      iconColor: colors.goldPrimary,
                      size: 34,
                      iconSize: 16,
                      onPressed: onEditSong,
                    ),
                    const SizedBox(width: 6),
                    GlassIconButton(
                      icon: Icons.delete_outline,
                      tooltip: 'Delete this song',
                      iconColor: colors.roseDanger,
                      size: 34,
                      iconSize: 16,
                      onPressed: onDeleteSong,
                    ),
                  ],
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ListView.separated(
              itemCount: song.sections.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (ctx, idx) {
                final section = song.sections[idx];
                final isLive =
                    displaySync.state.contentType == ContentType.song &&
                    displaySync.state.activeSongSlide?.songId == song.id &&
                    displaySync.state.activeSongSlide?.slideIndex == idx;

                return GlassMorphicCard(
                  isSelected: isLive,
                  padding: const EdgeInsets.all(12),
                  onTap: () {
                    displaySync.setLiveSongSlide(
                      LiveSongSlidePayload.fromSection(song, section, idx),
                    );
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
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
                      const SizedBox(height: 6),
                      ..._collapseConsecutiveRuns(section.renderedLines).map((
                        run,
                      ) {
                        final parsed = ParsedLyricLine.parse(run.line);
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2.5),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      parsed.hasTranslation
                                          ? parsed.primary
                                          : run.line,
                                      style: OutfitStyle.get(
                                        color: colors.foreground,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                  if (run.count > 1) ...[
                                    const SizedBox(width: 6),
                                    _RepeatBadge(count: run.count),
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
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// One run of consecutive identical rendered lines: a line sung 4x in a row
/// collapses to a single display row with a ×4 badge. Projection still uses
/// the expanded lines, so sing order is unaffected.
class _LineRun {
  final String line;
  final int count;
  const _LineRun(this.line, this.count);
}

List<_LineRun> _collapseConsecutiveRuns(List<String> lines) {
  final runs = <_LineRun>[];
  for (final line in lines) {
    if (runs.isNotEmpty && runs.last.line == line) {
      runs[runs.length - 1] = _LineRun(line, runs.last.count + 1);
    } else {
      runs.add(_LineRun(line, 1));
    }
  }
  return runs;
}

/// Non-interactive repeat-count badge (×N). GlassChip is tap-oriented, so a
/// static badge keeps this display-only.
class _RepeatBadge extends StatelessWidget {
  final int count;
  const _RepeatBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      margin: const EdgeInsets.only(top: 1),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: colors.goldPrimary.withAlpha(40),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: colors.goldPrimary.withAlpha(110)),
      ),
      child: Text(
        '×$count',
        style: OutfitStyle.get(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: colors.goldPrimary,
        ),
      ),
    );
  }
}
