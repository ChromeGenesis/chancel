import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/logo_templates.dart';
import '../../../services/song_engine.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

class CuePreviewPane extends StatelessWidget {
  final ServiceCueItem cue;
  final String? loadedScriptureText;
  final bool isLoadingScripture;

  const CuePreviewPane({
    super.key,
    required this.cue,
    this.loadedScriptureText,
    this.isLoadingScripture = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final songEngine = SongEngine.instance;
    final displaySync = DisplaySyncService.instance;

    switch (cue.type) {
      case ServiceCueType.song:
        final song = songEngine.resolveSong(
          id: cue.songId,
          title: cue.title,
          fallbackArtist: cue.subtitle,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Song Slides (${song.sections.length} sections)',
                  style: OutfitStyle.get(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: colors.foreground,
                  ),
                ),
                Text(
                  'Key: ${song.key}',
                  style: OutfitStyle.get(
                    fontSize: 11,
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (int i = 0; i < song.sections.length; i++) ...[
              _buildSongSectionTile(context, song, song.sections[i], i, displaySync),
              const SizedBox(height: 6),
            ],
          ],
        );

      case ServiceCueType.scripture:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Scripture Reading',
                  style: OutfitStyle.get(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: colors.foreground,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: colors.primary.withAlpha(isDark ? 40 : 30),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: colors.primary.withAlpha(80)),
                  ),
                  child: Text(
                    cue.translation ?? 'KJV',
                    style: OutfitStyle.get(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: colors.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.surface.withAlpha(isDark ? 120 : 160),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: colors.border.withAlpha(isDark ? 40 : 30),
                ),
              ),
              child: isLoadingScripture
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(12.0),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    )
                  : Text(
                      loadedScriptureText ?? cue.subtitle,
                      style: OutfitStyle.get(
                        fontSize: 12.5,
                        height: 1.5,
                        color: colors.foreground,
                      ),
                    ),
            ),
          ],
        );

      case ServiceCueType.countdown:
        final seconds = cue.countdownSeconds ?? (cue.durationMinutes * 60);
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surface.withAlpha(isDark ? 120 : 160),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: colors.border.withAlpha(isDark ? 40 : 30),
            ),
          ),
          child: Column(
            children: [
              Icon(Icons.timer_outlined, size: 28, color: colors.goldPrimary),
              const SizedBox(height: 6),
              Text(
                '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}',
                style: OutfitStyle.get(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: colors.foreground,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Target Duration: ${cue.durationMinutes} minutes',
                style: OutfitStyle.get(
                  fontSize: 11,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        );

      case ServiceCueType.media:
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surface.withAlpha(isDark ? 120 : 160),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: colors.border.withAlpha(isDark ? 40 : 30),
            ),
          ),
          child: Column(
            children: [
              Icon(Icons.perm_media_outlined, size: 28, color: colors.primary),
              const SizedBox(height: 8),
              Text(
                cue.mediaPath?.split(RegExp(r'[/\\]')).last ?? cue.title,
                textAlign: TextAlign.center,
                style: OutfitStyle.get(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: colors.foreground,
                ),
              ),
            ],
          ),
        );

      case ServiceCueType.logo:
        final tplId = cue.logoTemplateId ?? 'emblem';
        final tpl = logoTemplateById(tplId);
        final tplName = tpl.label;

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surface.withAlpha(isDark ? 120 : 160),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: colors.emeraldLive.withAlpha(80),
            ),
          ),
          child: Column(
            children: [
              Icon(tpl.icon, size: 28, color: colors.emeraldLive),
              const SizedBox(height: 6),
              Text(
                cue.title.isNotEmpty ? cue.title : tplName,
                textAlign: TextAlign.center,
                style: OutfitStyle.get(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: colors.foreground,
                ),
              ),
              if (cue.subtitle.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  cue.subtitle,
                  textAlign: TextAlign.center,
                  style: OutfitStyle.get(
                    fontSize: 11,
                    color: colors.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colors.emeraldLive.withAlpha(isDark ? 30 : 20),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  'Preset: $tplName',
                  style: OutfitStyle.get(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: colors.emeraldLive,
                  ),
                ),
              ),
            ],
          ),
        );

      case ServiceCueType.alert:
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.surface.withAlpha(isDark ? 120 : 160),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: colors.roseDanger.withAlpha(80),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.campaign_outlined, size: 16, color: colors.roseDanger),
                  const SizedBox(width: 6),
                  Text(
                    'Ticker Notice',
                    style: OutfitStyle.get(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: colors.roseDanger,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                cue.alertText ?? cue.title,
                style: OutfitStyle.get(
                  fontSize: 12,
                  color: colors.foreground,
                ),
              ),
            ],
          ),
        );

      case ServiceCueType.header:
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surface.withAlpha(isDark ? 120 : 160),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: colors.border.withAlpha(isDark ? 50 : 35),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.flag_outlined, size: 16, color: colors.primary),
                  const SizedBox(width: 6),
                  Text(
                    'Stage Agenda & Program Marker',
                    style: OutfitStyle.get(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: colors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                cue.title,
                style: OutfitStyle.get(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: colors.foreground,
                ),
              ),
              if (cue.subtitle.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  cue.subtitle,
                  style: OutfitStyle.get(
                    fontSize: 12,
                    color: colors.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                'Projects service item title card on TV & updates stage sequence.',
                style: OutfitStyle.get(
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                  color: colors.textSecondary.withAlpha(180),
                ),
              ),
            ],
          ),
        );
    }
  }

  Widget _buildSongSectionTile(
    BuildContext context,
    SongItem song,
    SongSection section,
    int sectionIndex,
    DisplaySyncService displaySync,
  ) {
    final colors = context.colors;
    final isDark = context.isDark;

    return HoverBuilder(
      builder: (context, isHovered) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: isHovered
                ? colors.surface.withAlpha(isDark ? 160 : 200)
                : colors.surface.withAlpha(isDark ? 100 : 140),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: colors.border.withAlpha(isDark ? 40 : 30),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.primary.withAlpha(isDark ? 40 : 30),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  section.name,
                  style: OutfitStyle.get(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: colors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  section.lines.isNotEmpty ? section.lines.first : '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OutfitStyle.get(
                    fontSize: 11.5,
                    color: colors.foreground,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              GlassIconButton(
                icon: Icons.play_arrow_rounded,
                size: 24,
                iconSize: 14,
                tooltip: 'Broadcast Section Slide',
                onPressed: () {
                  final slide = LiveSongSlidePayload(
                    songId: song.id,
                    songTitle: song.title,
                    songArtist: song.artist,
                    sectionName: section.name,
                    lines: section.lines,
                    slideIndex: sectionIndex,
                    totalSlides: song.sections.fold(0, (acc, s) => acc + s.lines.length),
                  );
                  displaySync.setLiveSongSlide(slide);
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
