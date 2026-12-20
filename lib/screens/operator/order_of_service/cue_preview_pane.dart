import 'package:flutter/material.dart';

import '../../../services/bible_engine.dart';
import '../../../services/display_sync.dart';
import '../../../services/song_engine.dart';
import '../../../services/splash_templates.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

class CuePreviewPane extends StatelessWidget {
  // (#99) Hoisted out of the build path.
  static final RegExp _pathSeparators = RegExp(r'[/\\]');
  final ServiceCueItem cue;
  final String? loadedScriptureText;
  final bool isLoadingScripture;
  final ValueChanged<ServiceCueItem>? onUpdateCue;

  const CuePreviewPane({
    super.key,
    required this.cue,
    this.loadedScriptureText,
    this.isLoadingScripture = false,
    this.onUpdateCue,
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
              _buildSongSectionTile(
                context,
                song,
                song.sections[i],
                i,
                displaySync,
              ),
              const SizedBox(height: 6),
            ],
          ],
        );

      case ServiceCueType.scripture:
        final currentTrans = BibleEngine.displayTranslationCode(
          cue.translation ?? 'KJV',
        );
        final translations = ['KJV', 'NKJV', 'NIV', 'ESV', 'AMP', 'NLT'];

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
                // Inline Translation Switcher
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primary.withAlpha(isDark ? 40 : 30),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: colors.primary.withAlpha(80)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: currentTrans,
                      isDense: true,
                      dropdownColor: colors.surface,
                      icon: Icon(
                        Icons.arrow_drop_down,
                        size: 16,
                        color: colors.primary,
                      ),
                      style: OutfitStyle.get(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: colors.primary,
                      ),
                      items: translations
                          .map(
                            (t) => DropdownMenuItem(
                              value: t,
                              child: Text(
                                t,
                                style: OutfitStyle.get(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: colors.primary,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (newTrans) {
                        if (newTrans != null && onUpdateCue != null) {
                          final updatedPayload = Map<String, dynamic>.from(
                            cue.payload,
                          );
                          updatedPayload['translation'] = newTrans;
                          onUpdateCue!(
                            cue.copyWith(
                              subtitle: 'Congregational Reading ($newTrans)',
                              payload: updatedPayload,
                            ),
                          );
                        }
                      },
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
                formatDurationMs(seconds * 1000),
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
              const SizedBox(height: 12),
              // Quick Adjust Preset Chips
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  for (final mins in [2, 3, 5, 10, 15])
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: onUpdateCue == null
                          ? null
                          : () {
                              final payload = Map<String, dynamic>.from(
                                cue.payload,
                              );
                              payload['countdownSeconds'] = mins * 60;
                              onUpdateCue!(
                                cue.copyWith(
                                  title: 'Pre-Service Countdown (${mins}m)',
                                  durationMinutes: mins,
                                  payload: payload,
                                ),
                              );
                            },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: (cue.durationMinutes == mins)
                              ? colors.goldPrimary.withAlpha(isDark ? 45 : 35)
                              : colors.surface.withAlpha(isDark ? 70 : 90),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: (cue.durationMinutes == mins)
                                ? colors.goldPrimary.withAlpha(150)
                                : colors.border.withAlpha(isDark ? 40 : 25),
                          ),
                        ),
                        child: Text(
                          '${mins}m',
                          style: OutfitStyle.get(
                            fontSize: 11,
                            fontWeight: (cue.durationMinutes == mins)
                                ? FontWeight.bold
                                : FontWeight.w500,
                            color: (cue.durationMinutes == mins)
                                ? colors.goldPrimary
                                : colors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                ],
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
                cue.mediaPath?.split(_pathSeparators).last ?? cue.title,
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

      case ServiceCueType.splash:
        final currentTplId = cue.splashTemplateId ?? 'horizon';
        final tpl = splashTemplateById(currentTplId);
        final tplName = tpl.label;

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surface.withAlpha(isDark ? 120 : 160),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.emeraldLive.withAlpha(80)),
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
              const SizedBox(height: 10),
              // Template Selector Chips
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: kSplashTemplates.take(4).map((lt) {
                  final isChosen = currentTplId == lt.id;
                  return InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: onUpdateCue == null
                        ? null
                        : () {
                            final payload = Map<String, dynamic>.from(
                              cue.payload,
                            );
                            payload['splashTemplateId'] = lt.id;
                            onUpdateCue!(
                              cue.copyWith(
                                title: 'Sanctuary Church ${lt.label}',
                                payload: payload,
                              ),
                            );
                          },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isChosen
                            ? colors.emeraldLive.withAlpha(isDark ? 40 : 30)
                            : colors.surface.withAlpha(isDark ? 70 : 90),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: isChosen
                              ? colors.emeraldLive.withAlpha(150)
                              : colors.border.withAlpha(isDark ? 40 : 25),
                        ),
                      ),
                      child: Text(
                        lt.label,
                        style: OutfitStyle.get(
                          fontSize: 10.5,
                          fontWeight: isChosen
                              ? FontWeight.bold
                              : FontWeight.w500,
                          color: isChosen
                              ? colors.emeraldLive
                              : colors.textSecondary,
                        ),
                      ),
                    ),
                  );
                }).toList(),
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
            border: Border.all(color: colors.roseDanger.withAlpha(80)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.campaign_outlined,
                    size: 16,
                    color: colors.roseDanger,
                  ),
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
                style: OutfitStyle.get(fontSize: 12, color: colors.foreground),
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

    final isSectionLive =
        displaySync.state.contentType == ContentType.song &&
        displaySync.state.activeSongSlide?.songId == song.id &&
        displaySync.state.activeSongSlide?.sectionName == section.name;

    void triggerSlide() {
      // fromSection: SSOT factory — the inline payload here used to count
      // lyric LINES in totalSlides, so the projector pager (1/28) disagreed
      // with every other path (1/3) for the same song. It now projects the
      // section's first sub-slide with flat slide numbering.
      displaySync.setLiveSongSlide(
        LiveSongSlidePayload.fromSection(
          song,
          section,
          sectionIndex,
          maxLinesPerSlide: displaySync.state.theme.slideLines,
        ),
      );
    }

    return HoverBuilder(
      builder: (context, isHovered) {
        return Tooltip(
          message: isSectionLive
              ? 'Broadcasting live • Double-tap to quick edit lyrics'
              : 'Click to broadcast live • Double-tap to quick edit lyrics',
          child: InkWell(
            onTap: triggerSlide,
            borderRadius: BorderRadius.circular(8),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: isSectionLive
                    ? colors.goldPrimary.withAlpha(isDark ? 40 : 30)
                    : isHovered
                    ? colors.surface.withAlpha(isDark ? 160 : 200)
                    : colors.surface.withAlpha(isDark ? 100 : 140),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isSectionLive
                      ? colors.goldPrimary.withAlpha(180)
                      : isHovered
                      ? colors.primary.withAlpha(120)
                      : colors.border.withAlpha(isDark ? 40 : 30),
                  width: isSectionLive ? 1.4 : 1.0,
                ),
              ),
              child: Row(
                children: [
                  InfoPill(
                    label: section.name,
                    color: isSectionLive ? colors.goldPrimary : colors.primary,
                    fontSize: 10.5,
                    borderRadius: 4,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      section.lines.isNotEmpty
                          ? section.renderedLines.first
                          : '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OutfitStyle.get(
                        fontSize: 11.5,
                        fontWeight: isSectionLive
                            ? FontWeight.w600
                            : FontWeight.normal,
                        color: isSectionLive
                            ? colors.goldPrimary
                            : colors.foreground,
                      ),
                    ),
                  ),
                  if (isSectionLive) ...[
                    const SizedBox(width: 6),
                    Icon(
                      Icons.sensors_rounded,
                      size: 14,
                      color: colors.goldPrimary,
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
