import 'package:flutter/material.dart';

import '../../../../models/models.dart';
import '../../../../services/database/app_database.dart';
import '../../../../services/database/database_seeder.dart';
import '../../../../services/theme_service.dart';
import '../../../../widgets/glass_widgets.dart';
import '../../../../widgets/shared/app_icon_registry.dart';

class SplashPresetItem {
  final String id;
  final String title;
  final String subtitle;
  final IconData icon;

  const SplashPresetItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
  });
}

typedef LogoPresetItem = SplashPresetItem;

class SplashCuePicker extends StatelessWidget {
  final String selectedSplashPreset;
  final ValueChanged<SplashPresetItem> onPresetSelected;

  const SplashCuePicker({
    super.key,
    required this.selectedSplashPreset,
    required this.onPresetSelected,
  });

  List<SplashPresetItem> _getPresets() {
    final dbPresets = AppDatabase.instance.getPresets(
      type: ServiceCueType.splash,
    );
    final items = dbPresets.isNotEmpty
        ? dbPresets
        : DatabaseSeeder.defaultSplashPresets;
    return items
        .map(
          (p) => SplashPresetItem(
            id: p.id,
            title: p.title,
            subtitle: p.subtitle,
            icon: AppIconRegistry.resolve(
              p.iconName,
              fallback: Icons.flare_outlined,
            ),
          ),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final presets = _getPresets();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select Church Splash / Screen Preset',
          style: OutfitStyle.get(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: colors.foreground,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 3.2,
            ),
            itemCount: presets.length,
            itemBuilder: (ctx, idx) {
              final preset = presets[idx];
              final isChosen = selectedSplashPreset == preset.id;
              return HoverBuilder(
                builder: (context, isHovered) {
                  return GestureDetector(
                    onTap: () => onPresetSelected(preset),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isChosen
                            ? colors.emeraldLive.withAlpha(isDark ? 45 : 35)
                            : isHovered
                            ? colors.surface.withAlpha(isDark ? 140 : 180)
                            : colors.surface.withAlpha(isDark ? 80 : 110),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isChosen
                              ? colors.emeraldLive
                              : isHovered
                              ? colors.border.withAlpha(isDark ? 70 : 50)
                              : colors.border.withAlpha(isDark ? 35 : 25),
                          width: isChosen ? 1.4 : 1.0,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: colors.emeraldLive.withAlpha(
                                isDark ? 40 : 30,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              preset.icon,
                              size: 16,
                              color: colors.emeraldLive,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  preset.title,
                                  style: OutfitStyle.get(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: isChosen
                                        ? colors.emeraldLive
                                        : colors.foreground,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (preset.subtitle.isNotEmpty)
                                  Text(
                                    preset.subtitle,
                                    style: OutfitStyle.get(
                                      fontSize: 10,
                                      color: colors.textSecondary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                              ],
                            ),
                          ),
                          if (isChosen)
                            Icon(
                              Icons.check_circle,
                              size: 16,
                              color: colors.emeraldLive,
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

typedef LogoCuePicker = SplashCuePicker;
