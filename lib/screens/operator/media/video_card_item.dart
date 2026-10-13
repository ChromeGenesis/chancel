import 'dart:io';
import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/theme_service.dart';
import '../../../services/video_thumbnail_manager.dart';
import '../../../widgets/glass_widgets.dart';
import '../../../widgets/shared/media_file_actions.dart';

/// Individual video item card in the operator media library with preview & controls.
class VideoCardItem extends StatelessWidget {
  final String path;
  final String fileName;
  final String extension;
  final String? thumbPath;
  final bool isLive;
  final bool isPlaying;

  /// File is gone from disk: the card offers relink/remove instead of
  /// transport controls it cannot honour.
  final bool isMissing;
  final bool isFavourite;
  final int posMs;
  final int durMs;
  final int probedDurMs;
  final double progress;
  final VoidCallback onTap;
  final VoidCallback onTogglePlay;
  final VoidCallback onRestart;
  final VoidCallback onStop;
  final VoidCallback onDelete;
  final VoidCallback? onEditTags;

  const VideoCardItem({
    super.key,
    required this.path,
    required this.fileName,
    required this.extension,
    required this.thumbPath,
    required this.isLive,
    required this.isPlaying,
    required this.posMs,
    required this.durMs,
    required this.progress,
    required this.onTap,
    required this.onTogglePlay,
    required this.onRestart,
    required this.onStop,
    required this.onDelete,
    this.isMissing = false,
    this.isFavourite = false,
    this.onEditTags,
    this.probedDurMs = 0,
  });

  Widget _buildFallbackBg() {
    return Container(
      color: const Color(0xFF0B0F17),
      child: const Center(
        child: Icon(Icons.videocam_outlined, size: 32, color: Colors.white24),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Verified at init/write time by the manager — a fresh existsSync here
    // ran per card per rebuild.
    final hasThumb = VideoThumbnailManager.instance.isThumbnailVerified(
      thumbPath,
    );

    return HoverBuilder(
      builder: (context, isHovered) {
        return GestureDetector(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isLive
                    ? colors.live
                    : isHovered
                    ? colors.border.withAlpha(context.isDark ? 80 : 50)
                    : colors.border.withAlpha(context.isDark ? 30 : 20),
                width: isLive ? 1.5 : 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(isLive ? 140 : 80),
                  blurRadius: isLive ? 10 : 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (isMissing)
                    MediaMissingFileOverlay(path: path, mediaType: 'video'),
                  // 1. Background Thumbnail Image (Ambient blur backdrop + uncropped contain foreground)
                  if (hasThumb) ...[
                    // Ambient backdrop
                    Image.file(
                      File(thumbPath!),
                      fit: BoxFit.cover,
                      cacheWidth: 480,
                      errorBuilder: (_, e, s) => _buildFallbackBg(),
                    ),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withAlpha(160),
                        ),
                      ),
                    ),
                    // Sharp uncropped frame
                    Center(
                      child: Image.file(
                        File(thumbPath!),
                        fit: BoxFit.contain,
                        cacheWidth: 480,
                        errorBuilder: (_, e, s) => const SizedBox.shrink(),
                      ),
                    ),
                  ] else
                    _buildFallbackBg(),

                  // 2. Subtle Dark Gradient Vignette for crisp text contrast
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withAlpha(160),
                            Colors.transparent,
                            Colors.black.withAlpha(200),
                          ],
                          stops: const [0.0, 0.45, 1.0],
                        ),
                      ),
                    ),
                  ),

                  // 3. Top Row: Format badge, Filename & Live Badge / Delete Action
                  Positioned(
                    top: 8,
                    left: 8,
                    right: 8,
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4.5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withAlpha(170),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: Colors.white.withAlpha(35),
                              width: 0.5,
                            ),
                          ),
                          child: Text(
                            extension,
                            style: OutfitStyle.get(
                              fontSize: 8,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.3,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            fileName,
                            style: OutfitStyle.get(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                              shadows: const [
                                Shadow(color: Colors.black, blurRadius: 4),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isLive) ...[
                          const SizedBox(width: 4),
                          LiveBadge(
                            label: isPlaying ? 'ON AIR' : 'PAUSED',
                            color: isPlaying ? colors.live : colors.goldPrimary,
                            textColor: colors.liveBadgeText,
                            showDot: true,
                            dotColor: colors.liveBadgeText,
                            fontSize: 8,
                          ),
                        ] else if (isHovered) ...[
                          const SizedBox(width: 4),
                          if (onEditTags != null)
                            GestureDetector(
                              onTap: onEditTags,
                              child: Container(
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  color: Colors.black.withAlpha(180),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.sell_outlined,
                                  size: 11,
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                          const SizedBox(width: 4),
                          GestureDetector(
                            onTap: onDelete,
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: Colors.black.withAlpha(180),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.close,
                                size: 11,
                                color: colors.roseDanger,
                              ),
                            ),
                          ),
                        ],
                        if (!isLive && (isHovered || isFavourite)) ...[
                          const SizedBox(width: 4),
                          MediaFavouriteStar(path: path, size: 20),
                        ],
                      ],
                    ),
                  ),

                  // 4. Center Action: Sleek Transport Controls
                  Center(
                    child: isLive
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withAlpha(160),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: Colors.white.withAlpha(30),
                                width: 0.5,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.replay),
                                  iconSize: 16,
                                  tooltip: 'Restart',
                                  color: Colors.white70,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 26,
                                    minHeight: 26,
                                  ),
                                  onPressed: onRestart,
                                ),
                                const SizedBox(width: 4),
                                GestureDetector(
                                  onTap: onTogglePlay,
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: colors.primary,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      isPlaying
                                          ? Icons.pause
                                          : Icons.play_arrow,
                                      size: 16,
                                      color: Colors.black,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                IconButton(
                                  icon: const Icon(Icons.stop),
                                  iconSize: 16,
                                  tooltip: 'Stop',
                                  color: colors.roseDanger,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 26,
                                    minHeight: 26,
                                  ),
                                  onPressed: onStop,
                                ),
                              ],
                            ),
                          )
                        : AnimatedOpacity(
                            duration: const Duration(milliseconds: 140),
                            opacity: isHovered ? 1.0 : 0.0,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withAlpha(170),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: Colors.white.withAlpha(40),
                                  width: 0.5,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.play_arrow,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Play on Air',
                                    style: OutfitStyle.get(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                  ),

                  // 5. Bottom Row: Progress Scrubber or Duration / Status
                  Positioned(
                    bottom: 6,
                    left: 8,
                    right: 8,
                    child: isLive && durMs > 0
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight: 2.5,
                                  backgroundColor: Colors.white24,
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(
                                        Color(0xFF10B981),
                                      ),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    formatDurationMs(posMs),
                                    style: FiraCodeStyle.get(
                                      fontSize: 8,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF10B981),
                                    ),
                                  ),
                                  Text(
                                    formatDurationMs(durMs),
                                    style: FiraCodeStyle.get(
                                      fontSize: 8,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.ondemand_video,
                                    size: 10,
                                    color: Colors.white54,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Video Deck',
                                    style: OutfitStyle.get(
                                      fontSize: 8.5,
                                      color: Colors.white54,
                                    ),
                                  ),
                                ],
                              ),
                              if (probedDurMs > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withAlpha(120),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                  child: Text(
                                    formatDurationMs(probedDurMs),
                                    style: FiraCodeStyle.get(
                                      fontSize: 8,
                                      color: Colors.white60,
                                    ),
                                  ),
                                )
                              else if (hasThumb)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withAlpha(120),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                  child: Text(
                                    'READY',
                                    style: OutfitStyle.get(
                                      fontSize: 7.5,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white60,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
