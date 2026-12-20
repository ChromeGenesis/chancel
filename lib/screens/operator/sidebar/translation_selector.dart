import 'package:flutter/material.dart';

import '../../../services/bible_engine.dart';
import '../../../services/extension_service.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/shared/text_style_cache.dart';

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
    final extensions = ExtensionService.instance;
    final activeCode = BibleEngine.displayTranslationCode(activeTranslation);
    return AnimatedBuilder(
      animation: extensions,
      builder: (context, _) {
        final codes = <String>{
          ...BibleEngine.offlineTranslations,
          ...extensions.cachedTranslationCodes,
        }.toList()..sort();

        return Theme(
          data: Theme.of(context).copyWith(
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
          ),
          child: PopupMenuButton<String>(
            tooltip: '',
            offset: const Offset(0, -220),
            color: context.colors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: context.colors.border.withAlpha(
                  context.isDark ? 25 : 15,
                ),
              ),
            ),
            onSelected: onSelectTranslation,
            itemBuilder: (ctx) => [
              for (final code in codes)
                _buildTranslationItem(
                  ctx,
                  code,
                  BibleEngine.translationLabel(code),
                  BibleEngine.translationKind(code),
                ),
            ],
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: context.colors.scaffoldBackground.withAlpha(
                    context.isDark ? 100 : 20,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: context.colors.primary.withAlpha(
                      context.isDark ? 70 : 110,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.bolt, size: 13, color: context.colors.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Bible: $activeCode',
                        style: OutfitStyle.get(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: context.colors.primary,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.unfold_more,
                      size: 13,
                      color: context.colors.textMuted,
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

  PopupMenuItem<String> _buildTranslationItem(
    BuildContext context,
    String code,
    String label,
    String badge,
  ) {
    final isSelected =
        BibleEngine.displayTranslationCode(activeTranslation) == code;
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  code,
                  style: OutfitStyle.get(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                    color: isSelected ? colors.primary : colors.foreground,
                  ),
                ),
                Text(
                  label,
                  style: OutfitStyle.get(
                    fontSize: 9,
                    color: colors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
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
