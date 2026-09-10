import 'dart:io';
import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/display_sync.dart';
import '../../services/schedule_tray_service.dart';
import '../../services/service_order_service.dart';
import '../../services/theme_service.dart';
import '../../services/video_thumbnail_manager.dart';
import '../../widgets/church_splash_view.dart';
import '../../widgets/glass_widgets.dart';

/// Existence probe with a short TTL so tray tile builds don't hit the disk
/// synchronously on every rebuild. The TTL keeps newly generated video
/// thumbnails (or moved files) visible within seconds.
class _FileProbe {
  static final Map<String, (bool, DateTime)> _cache = {};
  static const _ttl = Duration(seconds: 5);

  static bool exists(String path) {
    final now = DateTime.now();
    final cached = _cache[path];
    if (cached != null && now.difference(cached.$2) < _ttl) {
      return cached.$1;
    }
    final ok = File(path).existsSync();
    _cache[path] = (ok, now);
    return ok;
  }
}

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

/// Floating feedback pill shown under the cursor while dragging an item to the schedule.
class ScheduleDragFeedback extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color color;

  const ScheduleDragFeedback({
    super.key,
    required this.icon,
    required this.title,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B).withAlpha(230),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withAlpha(180), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(90),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: color.withAlpha(50),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Icon(icon, size: 13, color: color),
            ),
            const SizedBox(width: 7),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OutfitStyle.get(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Quick Schedule / Rundown Tray docked inside the operator left sidebar.
///
/// Supports drag-and-drop from scriptures, songs, splash templates, and media.
/// Allows direct cue firing, reordering, and deleting right from the sidebar.
class SidebarScheduleTray extends StatefulWidget {
  const SidebarScheduleTray({super.key});

  @override
  State<SidebarScheduleTray> createState() => _SidebarScheduleTrayState();
}

class _SidebarScheduleTrayState extends State<SidebarScheduleTray> {
  final ScheduleTrayService _service = ScheduleTrayService.instance;
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  bool _isDragHovering = false;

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
      onWillAcceptWithDetails: (details) {
        final cue = ScheduleItemConverter.toCue(details.data);
        final willAccept = cue != null;
        if (willAccept != _isDragHovering) {
          setState(() => _isDragHovering = willAccept);
        }
        return willAccept;
      },
      onLeave: (_) {
        if (_isDragHovering) {
          setState(() => _isDragHovering = false);
        }
      },
      onAcceptWithDetails: (details) {
        setState(() => _isDragHovering = false);
        _handleDrop(details.data);
      },
      builder: (context, candidateData, rejectedData) {
        return Container(
          decoration: BoxDecoration(
            color: _isDragHovering
                ? colors.primary.withAlpha(isDark ? 25 : 18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: _isDragHovering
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

  Widget _buildEmptyState(RhemaColors colors, bool isDark) {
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
    RhemaColors colors,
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
            _service.reorderCues(oldIndex, newIndex),
        itemBuilder: (context, index) {
          final cue = cues[index];
          final isLive = ServiceOrderService.instance.isCueLive(
            cue,
            displayState,
          );

          return ReorderableDelayedDragStartListener(
            key: ValueKey(cue.id),
            index: index,
            child: _SidebarCueItemTile(
              index: index,
              cue: cue,
              isLive: isLive,
              onTap: () => _service.fireCue(cue),
              onDelete: () => _service.removeCue(cue.id),
            ),
          );
        },
      ),
    );
  }
}

class _SidebarCueItemTile extends StatelessWidget {
  final int index;
  final ServiceCueItem cue;
  final bool isLive;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _SidebarCueItemTile({
    required this.index,
    required this.cue,
    required this.isLive,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return HoverBuilder(
      builder: (context, isHovered) {
        return Container(
          margin: const EdgeInsets.only(bottom: 4),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(8),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                decoration: BoxDecoration(
                  color: isLive
                      ? colors.goldPrimary.withAlpha(isDark ? 35 : 28)
                      : isHovered
                      ? colors.surface.withAlpha(isDark ? 100 : 130)
                      : colors.surface.withAlpha(isDark ? 40 : 60),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isLive
                        ? colors.goldPrimary.withAlpha(180)
                        : isHovered
                        ? colors.border.withAlpha(isDark ? 50 : 35)
                        : colors.border.withAlpha(isDark ? 20 : 15),
                    width: isLive ? 1.2 : 0.8,
                  ),
                ),
                child: Row(
                  children: [
                    _buildLeadingWidget(colors, isDark),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            cue.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: OutfitStyle.get(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: isLive
                                  ? colors.goldPrimary
                                  : colors.foreground,
                            ),
                          ),
                          if (cue.subtitle.isNotEmpty)
                            Text(
                              cue.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: OutfitStyle.get(
                                fontSize: 9,
                                color: colors.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (isLive)
                      const LiveBadge.live()
                    else if (isHovered)
                      GestureDetector(
                        onTap: onDelete,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 3),
                          child: Icon(
                            Icons.close_rounded,
                            size: 12,
                            color: colors.textMuted,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLeadingWidget(RhemaColors colors, bool isDark) {
    if (cue.type == ServiceCueType.splash) {
      final templateId = cue.payload['splashTemplateId'] as String?;
      final photoPath = cue.payload['splashPhotoPath'] as String?;
      if (templateId != null) {
        final info = ChurchSplashInfo(
          name: cue.title,
          template: templateId,
          imagePath: photoPath ?? '',
          tagline: cue.subtitle,
        );
        return _buildThumbnail(
          child: ChurchSplashView(
            logo: info,
            nameFontSize: 5,
            taglineFontSize: 3,
            emblemSize: 6,
            fullscreenPhoto: photoPath != null && photoPath.isNotEmpty,
          ),
          colors: colors,
          isDark: isDark,
        );
      }
    }

    if (cue.type == ServiceCueType.media) {
      final mediaPath = cue.mediaPath;
      final mediaType = cue.payload['mediaType'] as String?;
      final isVideo = mediaType == 'video';

      if (mediaPath != null &&
          mediaPath.isNotEmpty &&
          _FileProbe.exists(mediaPath)) {
        if (isVideo) {
          final thumbPath = VideoThumbnailManager.instance.getCachedThumbnail(
            mediaPath,
          );
          if (thumbPath != null && _FileProbe.exists(thumbPath)) {
            return _buildThumbnail(
              child: Image.file(
                File(thumbPath),
                fit: BoxFit.cover,
                cacheWidth: 64,
                errorBuilder: (_, _, _) => _buildMediaFallback(colors, isVideo),
              ),
              colors: colors,
              isDark: isDark,
            );
          }
          return _buildThumbnail(
            child: _buildMediaFallback(colors, true),
            colors: colors,
            isDark: isDark,
          );
        }
        return _buildThumbnail(
          // Full camera original — decode at tile size, not 48+ MB native.
          child: Image.file(
            File(mediaPath),
            fit: BoxFit.cover,
            cacheWidth: 64,
            errorBuilder: (_, _, _) => _buildMediaFallback(colors, false),
          ),
          colors: colors,
          isDark: isDark,
        );
      }
    }

    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: cue.type.color.withAlpha(35),
        borderRadius: BorderRadius.circular(4),
      ),
      alignment: Alignment.center,
      child: Icon(cue.type.icon, size: 12, color: cue.type.color),
    );
  }

  Widget _buildThumbnail({
    required Widget child,
    required RhemaColors colors,
    required bool isDark,
  }) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: colors.border.withAlpha(isDark ? 40 : 30),
          width: 0.6,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  Widget _buildMediaFallback(RhemaColors colors, bool isVideo) {
    return Container(
      color: colors.surfaceVariant,
      alignment: Alignment.center,
      child: Icon(
        isVideo ? Icons.videocam_outlined : Icons.image_outlined,
        size: 12,
        color: colors.textSecondary,
      ),
    );
  }
}
