import 'package:flutter/material.dart';

import '../../../../models/models.dart';
import '../../../../services/media_engine.dart';
import '../../../../services/theme_service.dart';
import '../../../../widgets/glass_widgets.dart';

class MediaCuePicker extends StatelessWidget {
  final String? selectedMediaId;
  final ValueChanged<MediaItem> onMediaSelected;

  const MediaCuePicker({
    super.key,
    required this.selectedMediaId,
    required this.onMediaSelected,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final mediaEngine = MediaEngine.instance;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Media Library Assets',
          style: OutfitStyle.get(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: colors.foreground,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: mediaEngine.mediaList.isEmpty
              ? Center(
                  child: Text(
                    'No media items stored. You can type a title below.',
                    style: OutfitStyle.get(
                      fontSize: 12,
                      color: colors.textSecondary,
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: mediaEngine.mediaList.length,
                  itemBuilder: (ctx, idx) {
                    final media = mediaEngine.mediaList[idx];
                    final isChosen = selectedMediaId == media.id;
                    return HoverBuilder(
                      builder: (context, isHovered) {
                        return GestureDetector(
                          onTap: () => onMediaSelected(media),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: isChosen
                                  ? colors.primary.withAlpha(isDark ? 45 : 35)
                                  : isHovered
                                  ? colors.surface.withAlpha(isDark ? 140 : 180)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: isChosen
                                    ? colors.primary
                                    : Colors.transparent,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.perm_media_outlined,
                                  size: 14,
                                  color: isChosen
                                      ? colors.primary
                                      : colors.textSecondary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    media.title,
                                    style: OutfitStyle.get(
                                      fontSize: 12,
                                      fontWeight: isChosen
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                      color: isChosen
                                          ? colors.primary
                                          : colors.foreground,
                                    ),
                                  ),
                                ),
                                Text(
                                  media.category,
                                  style: OutfitStyle.get(
                                    fontSize: 11,
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}
