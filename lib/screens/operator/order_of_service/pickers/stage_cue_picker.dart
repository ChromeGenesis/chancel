import 'package:flutter/material.dart';

import '../../../../models/models.dart';
import '../../../../services/database/app_database.dart';
import '../../../../services/database/database_seeder.dart';
import '../../../../services/theme_service.dart';
import '../../../../widgets/glass_widgets.dart';
import '../../../../widgets/shared/app_icon_registry.dart';

class StageCuePresetItem {
  final String title;
  final String subtitle;
  final int duration;
  final IconData icon;

  const StageCuePresetItem({
    required this.title,
    required this.subtitle,
    required this.duration,
    required this.icon,
  });
}

class StageCuePicker extends StatelessWidget {
  final String currentTitle;
  final ValueChanged<StageCuePresetItem> onPresetSelected;

  const StageCuePicker({
    super.key,
    required this.currentTitle,
    required this.onPresetSelected,
  });

  List<StageCuePresetItem> _getPresets() {
    final dbPresets = AppDatabase.instance.getPresets(
      type: ServiceCueType.header,
    );
    final items = dbPresets.isNotEmpty
        ? dbPresets
        : DatabaseSeeder.defaultStageCuePresets;
    return items
        .map(
          (p) => StageCuePresetItem(
            title: p.title,
            subtitle: p.subtitle,
            duration: p.durationMinutes,
            icon: AppIconRegistry.resolve(
              p.iconName,
              fallback: Icons.flag_outlined,
            ),
          ),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Quick Stage Event & Agenda Presets',
          style: OutfitStyle.get(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: colors.foreground,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: SingleChildScrollView(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _getPresets().map((preset) {
                final isChosen = currentTitle == preset.title;
                return HoverBuilder(
                  builder: (context, isHovered) {
                    return GestureDetector(
                      onTap: () => onPresetSelected(preset),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: isChosen
                              ? colors.primary.withAlpha(isDark ? 45 : 35)
                              : isHovered
                              ? colors.surface.withAlpha(isDark ? 140 : 180)
                              : colors.surface.withAlpha(isDark ? 80 : 110),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isChosen
                                ? colors.primary
                                : colors.border.withAlpha(isDark ? 40 : 30),
                            width: isChosen ? 1.4 : 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              preset.icon,
                              size: 13,
                              color: isChosen
                                  ? colors.primary
                                  : colors.textSecondary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              preset.title,
                              style: OutfitStyle.get(
                                fontSize: 11.5,
                                fontWeight: isChosen
                                    ? FontWeight.bold
                                    : FontWeight.w500,
                                color: isChosen
                                    ? colors.primary
                                    : colors.foreground,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4.5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surface.withAlpha(
                                  isDark ? 100 : 130,
                                ),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '${preset.duration}m',
                                style: OutfitStyle.get(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              }).toList(),
            ),
          ),
        ),
      ],
    );
  }
}
