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
            child: Builder(
              builder: (ctx) {
                // Paginate once for the whole song: per-tile slidesForSection
                // calls each rebuilt the full slide list, so a 9-section song
                // paginated itself 9 times per frame.
                final allSlides = LiveSongSlidePayload.slidesForSong(
                  song,
                  maxLinesPerSlide: displaySync.state.theme.slideLines,
                );
                return ListView.separated(
                  itemCount: song.sections.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (ctx, idx) =>
                      _sectionTile(context, displaySync, colors, allSlides, idx),
                );
              },
            ),
          ),

        ],
      ),
    );
  }

  /// One section card: header with a sub-slide pill when paginated, inline
  /// part chips that fire any sub-slide directly, then the lyric rows.
  /// [allSlides] is the song's full paginated list (built once per pane
  /// build); this tile only filters its own section out of it.
  Widget _sectionTile(
    BuildContext context,
    DisplaySyncService displaySync,
    ChancelColors colors,
    List<LiveSongSlidePayload> allSlides,
    int idx,
  ) {
    final section = song.sections[idx];
    final liveSlide = displaySync.state.activeSongSlide;
    final isLive =
        displaySync.state.contentType == ContentType.song &&
        liveSlide?.songId == song.id &&
        liveSlide?.sectionIndex == idx;
    // Long sections paginate: tapping projects the first sub-slide, the
    // header notes how many follow, and the part chips below fire any
    // single sub-slide directly.
    final parts = allSlides.where((s) => s.sectionIndex == idx).toList();
    final partCount = parts.length;
    final livePartIndex = isLive ? (liveSlide?.partIndex ?? 0) : -1;

    return GlassMorphicCard(
      isSelected: isLive,
      padding: const EdgeInsets.all(12),
      onTap: () {
        // parts is only empty for a stale index; fall back to a
        // whole-section payload rather than projecting nothing.
        displaySync.setLiveSongSlide(
          parts.isEmpty
              ? LiveSongSlidePayload.fromSection(
                  song,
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
                      if (partCount > 1) ...[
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
                      ...SongSection.collapseRuns(section.renderedLines).map((
                        run,
                      ) {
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
  }
}
