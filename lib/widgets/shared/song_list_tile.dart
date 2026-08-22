import 'package:flutter/material.dart';
import 'glass_context_menu.dart';
import 'text_style_cache.dart';

import '../../models/models.dart';
import '../../services/theme_service.dart';

/// Reusable list tile for Song library items with selection state & slide count pill.
class SongListTile extends StatelessWidget {
  final SongItem song;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const SongListTile({
    super.key,
    required this.song,
    required this.isSelected,
    required this.onTap,
    this.onEdit,
    this.onDelete,
  });

  void _showContextMenu(BuildContext context, Offset globalPos) async {
    final selected = await showGlassContextMenu<String>(
      context: context,
      globalPos: globalPos,
      items: [
        if (onEdit != null)
          const GlassContextMenuItem(
            value: 'edit',
            label: 'Edit Song',
            icon: Icons.edit_outlined,
          ),
        if (onDelete != null)
          const GlassContextMenuItem(
            value: 'delete',
            label: 'Delete Song',
            icon: Icons.delete_outline,
            isDanger: true,
          ),
      ],
    );

    if (selected == 'edit') {
      onEdit?.call();
    } else if (selected == 'delete') {
      onDelete?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    final bg = isSelected
        ? (isDark
            ? colors.goldPrimary.withAlpha(40)
            : colors.goldPrimary.withAlpha(25))
        : (isDark
            ? colors.surface.withAlpha(30)
            : Colors.white.withAlpha(190));

    final border = isSelected ? colors.goldPrimary : colors.borderSubtle;

    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          onSecondaryTapDown: (details) {
            if (onEdit != null || onDelete != null) {
              _showContextMenu(context, details.globalPosition);
            }
          },
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: border,
                width: isSelected ? 1.4 : 1.0,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        song.title,
                        style: OutfitStyle.get(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: isSelected
                              ? colors.goldPrimary
                              : colors.foreground,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        song.artist,
                        style: OutfitStyle.get(
                          fontSize: 10,
                          color: colors.textMuted,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Minimal compact slide badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? colors.goldPrimary.withAlpha(isDark ? 50 : 35)
                        : colors.surfaceVariant,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isSelected
                          ? colors.goldPrimary.withAlpha(100)
                          : colors.borderSubtle,
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    '${song.sections.length}',
                    style: OutfitStyle.get(
                      color: isSelected ? colors.goldPrimary : colors.primary,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
