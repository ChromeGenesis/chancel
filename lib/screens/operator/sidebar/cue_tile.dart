import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/models.dart';
import '../../../services/theme_service.dart';
import '../../../services/video_thumbnail_manager.dart';
import '../../../widgets/splash/church_splash_view.dart';
import '../../../widgets/glass_widgets.dart';

/// Existence probe with a short TTL so tray tile builds don't hit the disk
/// synchronously on every rebuild. The TTL keeps newly generated video
/// thumbnails (or moved files) visible within seconds.
class FileProbe {
  static final Map<String, (bool, DateTime)> _cache = {};
  static const _ttl = Duration(seconds: 5);
  static const _maxEntries = 256;

  static bool exists(String path) {
    final now = DateTime.now();
    final cached = _cache[path];
    if (cached != null && now.difference(cached.$2) < _ttl) {
      return cached.$1;
    }
    final ok = File(path).existsSync();
    _cache[path] = (ok, now);
    // Paths from every plan ever opened used to stay for the whole session;
    // the TTL only decided freshness, not retention.
    if (_cache.length > _maxEntries) {
      _cache.removeWhere((_, stamp) => now.difference(stamp.$2) >= _ttl);
      while (_cache.length > _maxEntries) {
        _cache.remove(_cache.keys.first);
      }
    }
    return ok;
  }
}

/// A single schedule cue row in the sidebar tray: leading thumbnail (splash
/// preview / photo / video thumbnail / type icon), title+subtitle, and a
/// live badge or hover-delete affordance.
class SidebarCueItemTile extends StatelessWidget {
  final int index;
  final ServiceCueItem cue;
  final bool isLive;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  /// Enables the leading grip that starts a reorder drag immediately.
  ///
  /// The tile body is wrapped in a `ReorderableDelayedDragStartListener` by
  /// the tray, so dragging from the body needs a ~500ms hold. That is not
  /// discoverable — an operator who presses and drags (what "drag to reorder"
  /// implies) sees nothing happen and concludes reordering is broken. The
  /// grip removes the wait entirely; the body keeps working for anyone who
  /// already learned the hold. Mirrors `ServiceCueCard`'s handle.
  final bool draggable;

  /// Optional "open this in its own workspace" action, offered only while the
  /// cue is on air. Tapping the row itself always goes live and never
  /// navigates; this is the separate, deliberate way to follow it there.
  final VoidCallback? onReveal;

  const SidebarCueItemTile({
    super.key,
    required this.index,
    required this.cue,
    required this.isLive,
    required this.onTap,
    required this.onDelete,
    this.draggable = false,
    this.onReveal,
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
              onTap: () {
                // Ctrl+click is F7. A plain click must only ever fire the cue:
                // the tray moving the operator to another workspace by itself
                // is what makes "click the next cue" unsafe to do blind, so
                // the reveal stays behind a deliberate modifier. Only the live
                // cue has a workspace to reveal, which is exactly when
                // [onReveal] is supplied.
                if (onReveal != null &&
                    HardwareKeyboard.instance.isControlPressed) {
                  onReveal!();
                  return;
                }
                onTap();
              },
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
                    if (draggable) _buildDragHandle(colors),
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
                    if (isLive) ...[
                      if (onReveal != null) ...[
                        Tooltip(
                          message: 'Open in its workspace (F7 or Ctrl+click)',
                          child: GestureDetector(
                            onTap: onReveal,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: Icon(
                                Icons.open_in_new_rounded,
                                size: 12,
                                color: colors.goldPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const LiveBadge.live(),
                    ] else if (isHovered)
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

  /// Immediate drag grip. Kept narrow (10px) and muted so it reads as an
  /// affordance without competing with the cue's thumbnail.
  Widget _buildDragHandle(ChancelColors colors) {
    return ReorderableDragStartListener(
      index: index,
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: Tooltip(
          message: 'Drag to reorder',
          child: Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Icon(
              Icons.drag_indicator,
              size: 13,
              color: colors.textMuted.withAlpha(150),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLeadingWidget(ChancelColors colors, bool isDark) {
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
          // FittedBox: template layouts clamp their emblem/spacing to minimum
          // pixel sizes (e.g. cross_clean's 24px cross) that exceed the 28×28
          // tile at thumbnail scale — scale the whole layout down instead of
          // letting the inner Column overflow.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: ChurchSplashView(
              logo: info,
              nameFontSize: 5,
              taglineFontSize: 3,
              emblemSize: 6,
              fullscreenPhoto: photoPath != null && photoPath.isNotEmpty,
            ),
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
          FileProbe.exists(mediaPath)) {
        if (isVideo) {
          final thumbPath = VideoThumbnailManager.instance.getCachedThumbnail(
            mediaPath,
          );
          if (thumbPath != null && FileProbe.exists(thumbPath)) {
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
    required ChancelColors colors,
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

  Widget _buildMediaFallback(ChancelColors colors, bool isVideo) {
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
