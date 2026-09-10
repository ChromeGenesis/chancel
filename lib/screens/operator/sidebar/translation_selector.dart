import 'package:flutter/material.dart';
import '../../../widgets/shared/text_style_cache.dart';
import '../../../services/theme_service.dart';

class SidebarTranslationSelector extends StatelessWidget {
  final String activeTranslation;
  final ValueChanged<String>? onSelectTranslation;

  const SidebarTranslationSelector({
    super.key,
    required this.activeTranslation,
    this.onSelectTranslation,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Theme(
      data: Theme.of(context).copyWith(
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
      ),
      child: PopupMenuButton<String>(
        tooltip: '',
        offset: const Offset(0, -220),
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: colors.border.withAlpha(context.isDark ? 25 : 15),
          ),
        ),
        onSelected: onSelectTranslation,
        itemBuilder: (ctx) => [
          _buildTranslationItem(
            ctx,
            'NLT',
            'New Living Translation',
            'Offline',
          ),
          _buildTranslationItem(
            ctx,
            'NIV',
            'New International Version',
            'Offline',
          ),
          _buildTranslationItem(ctx, 'KJV', 'King James Version', 'Offline'),
          _buildTranslationItem(
            ctx,
            'KJV S',
            'KJV w/ Strong\'s Numbers',
            'Offline',
          ),
          _buildTranslationItem(
            ctx,
            'NKJV',
            'New King James Version',
            'Offline',
          ),
          _buildTranslationItem(ctx, 'AMP', 'Amplified Bible', 'Offline'),
          _buildTranslationItem(ctx, 'MSG', 'The Message', 'Offline'),
          _buildTranslationItem(ctx, 'BSB', 'Berean Standard Bible', 'Offline'),
          _buildTranslationItem(
            ctx,
            'ASV',
            'American Standard Version',
            'Offline',
          ),
          _buildTranslationItem(
            ctx,
            'ESV',
            'English Standard Version',
            'Online',
          ),
          _buildTranslationItem(ctx, 'WEB', 'World English Bible', 'Online'),
        ],
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: colors.scaffoldBackground.withAlpha(
                context.isDark ? 100 : 20,
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: colors.primary.withAlpha(context.isDark ? 70 : 110),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.bolt, size: 13, color: colors.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Bible: $activeTranslation',
                    style: OutfitStyle.get(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: colors.primary,
                    ),
                  ),
                ),
                Icon(Icons.unfold_more, size: 13, color: colors.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  PopupMenuItem<String> _buildTranslationItem(
    BuildContext context,
    String code,
    String label,
    String badge,
  ) {
    final isSelected = activeTranslation == code;
    final colors = context.colors;

    return PopupMenuItem<String>(
      value: code,
      height: 36,
      child: Row(
        children: [
          Icon(
            isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 13,
            color: isSelected
                ? colors.primary
                : colors.border.withAlpha(context.isDark ? 30 : 26),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              code,
              style: OutfitStyle.get(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                color: isSelected ? colors.primary : colors.foreground,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
            decoration: BoxDecoration(
              color: badge == 'Offline'
                  ? colors.emeraldLive.withAlpha(30)
                  : colors.border.withAlpha(context.isDark ? 15 : 10),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              badge,
              style: OutfitStyle.get(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: badge == 'Offline'
                    ? colors.emeraldLive
                    : colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
