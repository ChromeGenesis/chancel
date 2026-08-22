import 'package:flutter/material.dart';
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
    final colors = context.colors;
    final isDark = context.isDark;

    final selected = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss Context Menu',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 100),
      pageBuilder: (ctx, animation, secondaryAnimation) {
        final screenSize = MediaQuery.of(ctx).size;
        const menuWidth = 140.0;
        const menuHeight = 84.0;

        double left = globalPos.dx;
        double top = globalPos.dy;

        if (left + menuWidth > screenSize.width - 12) {
          left = screenSize.width - menuWidth - 12;
        }
        if (top + menuHeight > screenSize.height - 12) {
          top = screenSize.height - menuHeight - 12;
        }

        return Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              child: FadeTransition(
                opacity: animation,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.94, end: 1.0).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      width: menuWidth,
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF18181B) : Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: colors.borderSubtle,
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withAlpha(isDark ? 160 : 40),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (onEdit != null)
                            _buildMenuItem(
                              icon: Icons.edit_outlined,
                              label: 'Edit Song',
                              iconColor: colors.goldPrimary,
                              textColor: colors.foreground,
                              onTap: () => Navigator.of(ctx).pop('edit'),
                            ),
                          if (onDelete != null)
                            _buildMenuItem(
                              icon: Icons.delete_outline,
                              label: 'Delete Song',
                              iconColor: colors.roseDanger,
                              textColor: colors.roseDanger,
                              onTap: () => Navigator.of(ctx).pop('delete'),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );

    if (selected == 'edit') {
      onEdit?.call();
    } else if (selected == 'delete') {
      onDelete?.call();
    }
  }

  Widget _buildMenuItem({
    required IconData icon,
    required String label,
    required Color iconColor,
    required Color textColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 14, color: iconColor),
            const SizedBox(width: 8),
            Text(
              label,
              style: OutfitStyle.get(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ],
        ),
      ),
    );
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
