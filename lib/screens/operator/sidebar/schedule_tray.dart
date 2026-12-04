import 'dart:io';
import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/display_sync.dart';
import '../../../services/schedule_tray_service.dart';
import '../../../services/service_order_service.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';
import 'cue_tile.dart';

/// Helper to convert any workspace draggable data into a [ServiceCueItem].
abstract final class ScheduleItemConverter {
  static ServiceCueItem? toCue(dynamic data) {
    if (data is ServiceCueItem) return data;

    if (data is ServicePlan) {
      final id = 'cue_plan_${DateTime.now().millisecondsSinceEpoch}';
      return ServiceCueItem(
        id: id,
        type: ServiceCueType.header,
        title: data.title,
        subtitle: '${data.items.length} cues (${data.totalDurationMinutes}m)',
        durationMinutes: data.totalDurationMinutes,
        payload: {'planId': data.id},
      );
    }

    if (data is VerseItem) {
      final id = 'cue_verse_${DateTime.now().millisecondsSinceEpoch}';
      return ServiceCueItem(
        id: id,
        type: ServiceCueType.scripture,
        title: data.reference,
        subtitle: data.text,
        durationMinutes: 3,
        payload: {
          'scriptureRef': data.reference,
          'translation': data.translation,
        },
      );
    }

    if (data is SongItem) {
      final id = 'cue_song_${DateTime.now().millisecondsSinceEpoch}';
      return ServiceCueItem(
        id: id,
        type: ServiceCueType.song,
        title: data.title,
        subtitle: data.artist.isNotEmpty ? data.artist : 'Song Lyrics',
        durationMinutes: 5,
        payload: {
          'songId': data.id,
          'songTitle': data.title,
          'songArtist': data.artist,
        },
      );
    }

    if (data is ChurchSplashInfo) {
      final id = 'cue_splash_${DateTime.now().millisecondsSinceEpoch}';
      return ServiceCueItem(
        id: id,
        type: ServiceCueType.splash,
        title: data.name.isNotEmpty ? data.name : 'Church Splash',
        subtitle: data.tagline.isNotEmpty ? data.tagline : 'Splash Screen',
        durationMinutes: 2,
        payload: {
          'splashId': data.id,
          'splashTemplateId': data.template,
          'splashPhotoPath': data.imagePath,
        },
      );
    }

    if (data is CountdownItem) {
      final id = 'cue_cd_${DateTime.now().millisecondsSinceEpoch}';
      return ServiceCueItem(
        id: id,
        type: ServiceCueType.countdown,
        title: data.title,
        subtitle: data.targetTime != null
            ? 'Target: ${data.targetTime}'
            : '${data.totalSeconds ~/ 60}m Countdown',
        durationMinutes: (data.totalSeconds / 60).ceil(),
        payload: {
          'countdownSeconds': data.totalSeconds,
          'countdownStyle': data.style,
          'countdownId': data.id,
        },
      );
    }

    if (data is AlertItem) {
      final id = 'cue_alert_${DateTime.now().millisecondsSinceEpoch}';
      return ServiceCueItem(
        id: id,
        type: ServiceCueType.alert,
        title: data.category,
        subtitle: data.text,
        durationMinutes: 1,
        payload: {
          'alertText': data.text,
          'alertStyle': data.style,
          'alertIconName': data.iconName,
        },
      );
    }

    if (data is MediaItem) {
      final isVideo =
          data.type == 'video' ||
          (data.imagePath != null &&
              (data.imagePath!.endsWith('.mp4') ||
                  data.imagePath!.endsWith('.mov') ||
                  data.imagePath!.endsWith('.avi') ||
                  data.imagePath!.endsWith('.mkv') ||
                  data.imagePath!.endsWith('.webm')));
      final id = 'cue_media_${DateTime.now().millisecondsSinceEpoch}';
      final subtitle = _mediaSubtitle(data.imagePath, isVideo, data.category);
      return ServiceCueItem(
        id: id,
        type: ServiceCueType.media,
        title: data.title,
        subtitle: subtitle,
        durationMinutes: isVideo ? 4 : 2,
        payload: {
          'mediaId': data.id,
          'mediaPath': data.imagePath,
          'mediaType': isVideo
              ? 'video'
              : (data.type.isNotEmpty ? data.type : 'photo'),
        },
      );
    }

    if (data is String && (data.contains('/') || data.contains('\\'))) {
      final fileName = data.split(Platform.pathSeparator).last;
      final isVideo =
          data.endsWith('.mp4') ||
          data.endsWith('.mov') ||
          data.endsWith('.avi') ||
          data.endsWith('.mkv') ||
          data.endsWith('.webm');
      final id = 'cue_media_${DateTime.now().millisecondsSinceEpoch}';
      final subtitle = _mediaSubtitle(data, isVideo, '');
      return ServiceCueItem(
        id: id,
        type: ServiceCueType.media,
        title: fileName,
        subtitle: subtitle,
        durationMinutes: isVideo ? 4 : 2,
        payload: {'mediaPath': data, 'mediaType': isVideo ? 'video' : 'photo'},
      );
    }

    return null;
  }

  static String _mediaSubtitle(String? path, bool isVideo, String category) {
    if (path == null || path.isEmpty) {
      return isVideo
          ? 'Video Clip'
          : (category.isNotEmpty ? category : 'Photo Image');
    }
    final ext = path.split('.').last.toUpperCase();
    final file = File(path);
    String sizeStr = '';
    if (file.existsSync()) {
      final bytes = file.lengthSync();
      sizeStr = bytes >= 1048576
          ? ' ${(bytes / 1048576).toStringAsFixed(1)}MB'
          : bytes >= 1024
          ? ' ${(bytes / 1024).toStringAsFixed(0)}KB'
          : '';
    }
    return '$ext$sizeStr';
  }
}

/// Quick Schedule / Rundown Tray docked inside the operator left sidebar.
///
/// Supports drag-and-drop from scriptures, songs, splash templates, and media.
/// Allows direct cue firing, reordering, and deleting right from the sidebar.
class SidebarScheduleTray extends StatefulWidget {
  /// Reveals the item on air in its own workspace (F7's action). Offered on
  /// the live cue only: the run-sheet's job is to fire cues, and it must never
  /// move the operator to another workspace by itself — that is what makes
  /// "click the next cue" safe to do blind. When the operator *does* want the
  /// live item's tooling, this is the one click that gets them there.
  final VoidCallback? onRevealLiveItem;

  const SidebarScheduleTray({super.key, this.onRevealLiveItem});

  @override
  State<SidebarScheduleTray> createState() => _SidebarScheduleTrayState();
}

class _SidebarScheduleTrayState extends State<SidebarScheduleTray> {
  final ScheduleTrayService _service = ScheduleTrayService.instance;
  final DisplaySyncService _displaySync = DisplaySyncService.instance;

  // DisplayState signature covering everything isCueLive reads. Sync
  // notifications that don't change it (video progress, transport flags,
  // theme tweaks) no longer rebuild the tray at 4 Hz.
  String _liveSignature = '';

  @override
  void initState() {
    super.initState();
    _service.addListener(_onServiceStateChanged);
    _displaySync.addListener(_onDisplaySyncChanged);
    _liveSignature = _computeLiveSignature();
  }

  @override
  void dispose() {
    _service.removeListener(_onServiceStateChanged);
    _displaySync.removeListener(_onDisplaySyncChanged);
    super.dispose();
  }

  void _onServiceStateChanged() {
    if (mounted) setState(() {});
  }

  void _onDisplaySyncChanged() {
    if (!mounted) return;
    final sig = _computeLiveSignature();
    if (sig != _liveSignature) {
      _liveSignature = sig;
      setState(() {});
    }
  }

  String _computeLiveSignature() {
    final s = _displaySync.state;
    return [
      s.isLive,
      s.isBlack,
      s.isClear,
      s.contentType.name,
      s.activeSongSlide?.songId,
      s.activeSongSlide?.songTitle,
      s.activeScripture?.reference,
      s.activeCountdown?.id,
      s.activeCountdown?.title,
      s.activeVideoPath,
      s.activePhotoPath,
      s.activeMedia?.id,
      s.activeMedia?.title,
      s.churchLogo.template,
      s.churchLogo.id,
      s.churchLogo.name,
      s.churchLogo.tagline,
    ].join('|');
  }

  void _handleDrop(dynamic rawData) async {
    final cue = ScheduleItemConverter.toCue(rawData);
    if (cue != null) {
      await _service.addCue(cue);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final cues = _service.items;
    final displayState = _displaySync.state;

    return DragTarget<Object>(
      onWillAcceptWithDetails: (details) =>
          ScheduleItemConverter.toCue(details.data) != null,
      onAcceptWithDetails: (details) => _handleDrop(details.data),
      builder: (context, candidateData, rejectedData) {
        // Drag-hover state is read straight from `candidateData` rather than
        // mirrored into local state from the drag callbacks. Flutter invokes
        // `onWillAcceptWithDetails` / `onLeave` synchronously from inside
        // `_DragAvatar.updateDrag` — i.e. during hit testing, mid-drag — and
        // the old `setState` there rebuilt this entire cue list every time the
        // hover flag flipped, churning the subtree the hit test was walking.
        // `candidateData` is the framework's own authoritative set of accepted
        // avatars and it already drives a `setState` on enter/leave/drop, so
        // deriving the highlight from it keeps the two in lockstep by
        // construction.
        final isHovering = candidateData.isNotEmpty;
        return Container(
          decoration: BoxDecoration(
            color: isHovering
                ? colors.primary.withAlpha(isDark ? 25 : 18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: isHovering
                ? Border.all(color: colors.primary.withAlpha(160), width: 1.5)
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Section Header Row
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  children: [
                    const SectionLabel('SCHEDULE'),
                    const SizedBox(width: 6),
                    InfoPill(
                      label: '${cues.length}',
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                    ),
                    const Spacer(),
                    if (_service.canUndo)
                      Tooltip(
                        message: 'Undo Last Action',
                        child: HoverBuilder(
                          builder: (context, isHovered) {
                            return InkWell(
                              onTap: () => _service.undo(),
                              borderRadius: BorderRadius.circular(6),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 140),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: isHovered
                                      ? colors.primary.withAlpha(
                                          isDark ? 35 : 25,
                                        )
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Icon(
                                  Icons.undo_rounded,
                                  size: 13,
                                  color: isHovered
                                      ? colors.primary
                                      : colors.textSecondary,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    if (_service.canUndo && cues.isNotEmpty)
                      const SizedBox(width: 2),
                    if (cues.isNotEmpty)
                      Tooltip(
                        message: 'Clear All Scheduled Items',
                        child: HoverBuilder(
                          builder: (context, isHovered) {
                            return InkWell(
                              onTap: () => _service.clear(),
                              borderRadius: BorderRadius.circular(6),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 140),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: isHovered
                                      ? colors.roseDanger.withAlpha(
                                          isDark ? 35 : 25,
                                        )
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: isHovered
                                        ? colors.roseDanger.withAlpha(
                                            isDark ? 80 : 50,
                                          )
                                        : Colors.transparent,
                                  ),
                                ),
                                child: Icon(
                                  Icons.delete_sweep_outlined,
                                  size: 14,
                                  color: isHovered
                                      ? colors.roseDanger
                                      : colors.textSecondary,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),

              // Cue List or Empty Drop Placeholder
              Expanded(
                child: cues.isEmpty
                    ? _buildEmptyState(colors, isDark)
                    : _buildCueList(cues, displayState, colors, isDark),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEmptyState(ChancelColors colors, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
      decoration: BoxDecoration(
        color: colors.surface.withAlpha(isDark ? 30 : 50),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colors.border.withAlpha(isDark ? 30 : 20),
          style: BorderStyle.solid,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.add_to_photos_outlined,
            size: 20,
            color: colors.primary.withAlpha(140),
          ),
          const SizedBox(height: 6),
          Text(
            'Drop items here',
            style: OutfitStyle.get(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Drag verses, songs & media from workspace',
            textAlign: TextAlign.center,
            style: OutfitStyle.get(fontSize: 9.5, color: colors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildCueList(
    List<ServiceCueItem> cues,
    DisplayState displayState,
    ChancelColors colors,
    bool isDark,
  ) {
    return Theme(
      data: Theme.of(context).copyWith(
        canvasColor: Colors.transparent,
        shadowColor: Colors.transparent,
      ),
      child: ReorderableListView.builder(
        buildDefaultDragHandles: false,
        itemCount: cues.length,
        onReorderItem: (oldIndex, newIndex) =>
            _service.moveCue(oldIndex, newIndex),
        itemBuilder: (context, index) {
          final cue = cues[index];
          final isLive = ServiceOrderService.instance.isCueLive(
            cue,
            displayState,
          );

          return ReorderableDelayedDragStartListener(
            key: ValueKey(cue.id),
            index: index,
            child: SidebarCueItemTile(
              index: index,
              cue: cue,
              isLive: isLive,
              draggable: true,
              onTap: () => _service.fireCue(cue),
              onDelete: () => _service.removeCue(cue.id),
              onReveal: isLive && widget.onRevealLiveItem != null
                  ? widget.onRevealLiveItem
                  : null,
            ),
          );
        },
      ),
    );
  }
}
