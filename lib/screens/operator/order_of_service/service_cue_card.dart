import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

class ServiceCueCard extends StatelessWidget {
  final int index;
  final ServiceCueItem item;
  final bool isSelected;
  final bool isLive;
  final VoidCallback onSelect;
  final VoidCallback onFireLive;
  final VoidCallback onToggleCompleted;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const ServiceCueCard({
    super.key,
    required this.index,
    required this.item,
    required this.isSelected,
    required this.isLive,
    required this.onSelect,
    required this.onFireLive,
    required this.onToggleCompleted,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return HoverBuilder(
      builder: (context, isHovered) {
        return GestureDetector(
          onTap: onSelect,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: isLive
                  ? colors.goldPrimary.withAlpha(isDark ? 30 : 25)
                  : isSelected
                      ? colors.surface.withAlpha(isDark ? 180 : 220)
                      : isHovered
                          ? colors.surface.withAlpha(isDark ? 130 : 160)
                          : colors.surface.withAlpha(isDark ? 80 : 110),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isLive
                    ? colors.goldPrimary.withAlpha(180)
                    : isSelected
                        ? colors.primary.withAlpha(150)
                        : isHovered
                            ? colors.border.withAlpha(isDark ? 70 : 50)
                            : colors.border.withAlpha(isDark ? 30 : 20),
                width: isLive || isSelected ? 1.4 : 1.0,
              ),
              boxShadow: isLive
                  ? [
                      BoxShadow(
                        color: colors.goldGlow.withAlpha(80),
                        blurRadius: 12,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : isSelected
                      ? [
                          BoxShadow(
                            color: colors.primary.withAlpha(40),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
            ),
            child: Row(
              children: [
                // Merged Number Badge + Drag-to-Reorder Handle
                ReorderableDragStartListener(
                  index: index,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Tooltip(
                      message: 'Hold to drag and reorder • Click to toggle complete',
                      child: GestureDetector(
                        onTap: onToggleCompleted,
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: item.isCompleted
                                ? colors.emeraldLive.withAlpha(isDark ? 50 : 35)
                                : colors.surface.withAlpha(isDark ? 100 : 140),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: item.isCompleted
                                  ? colors.emeraldLive
                                  : colors.border.withAlpha(isDark ? 60 : 40),
                              width: 1.2,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: item.isCompleted
                              ? Icon(
                                  Icons.check_rounded,
                                  size: 16,
                                  color: colors.emeraldLive,
                                )
                              : Text(
                                  '${index + 1}',
                                  style: OutfitStyle.get(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: colors.textSecondary,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),

                // Category Type Icon Pill
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: item.type.color.withAlpha(35),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(
                      color: item.type.color.withAlpha(90),
                      width: 0.9,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    item.type.icon,
                    size: 14.5,
                    color: item.type.color,
                  ),
                ),
                const SizedBox(width: 10),

                // Title & Subtitle / Notes
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: OutfitStyle.get(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: item.isCompleted
                                    ? colors.textSecondary
                                    : colors.foreground,
                                decoration: item.isCompleted
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                          ),
                          if (isLive) ...[
                            const SizedBox(width: 8),
                            const LiveBadge.live(),
                          ] else if (isSelected) ...[
                            const SizedBox(width: 8),
                            const ArmedBadge(),
                          ],
                        ],
                      ),
                      if (item.subtitle.isNotEmpty || item.notes.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            if (item.subtitle.isNotEmpty)
                              Flexible(
                                flex: 3,
                                child: Text(
                                  item.subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: OutfitStyle.get(
                                    fontSize: 11.5,
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ),
                            if (item.subtitle.isNotEmpty && item.notes.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 5),
                                child: Text(
                                  '•',
                                  style: TextStyle(
                                    color: colors.textSecondary.withAlpha(120),
                                    fontSize: 10,
                                  ),
                                ),
                              ),
                            if (item.notes.isNotEmpty)
                              Flexible(
                                flex: 4,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.sticky_note_2_outlined,
                                      size: 12,
                                      color: colors.goldPrimary,
                                    ),
                                    const SizedBox(width: 3),
                                    Flexible(
                                      child: Text(
                                        item.notes,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: OutfitStyle.get(
                                          fontSize: 11,
                                          color: colors.goldPrimary.withAlpha(200),
                                          fontStyle: FontStyle.italic,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),

                // Duration Pill
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: colors.surface.withAlpha(isDark ? 90 : 130),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: colors.border.withAlpha(isDark ? 40 : 25),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.access_time_rounded,
                        size: 11.5,
                        color: colors.textSecondary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${item.durationMinutes}m',
                        style: OutfitStyle.get(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),

                // Quick Action Buttons
                if (item.type != ServiceCueType.header) ...[
                  GlassIconButton(
                    icon: Icons.bolt_rounded,
                    size: 28,
                    iconSize: 15,
                    tooltip: 'Broadcast Live (Space)',
                    color: isLive ? colors.goldPrimary : colors.primary,
                    onPressed: onFireLive,
                  ),
                  const SizedBox(width: 4),
                ],
                GlassIconButton(
                  icon: Icons.edit_outlined,
                  size: 28,
                  iconSize: 14,
                  tooltip: 'Edit Cue',
                  onPressed: onEdit,
                ),
                const SizedBox(width: 4),
                GlassIconButton(
                  icon: Icons.delete_outline,
                  size: 28,
                  iconSize: 14,
                  tooltip: 'Remove Cue',
                  iconColor: colors.roseDanger,
                  onPressed: onDelete,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
