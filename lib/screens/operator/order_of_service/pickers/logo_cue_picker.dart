import 'package:flutter/material.dart';

import '../../../../services/theme_service.dart';
import '../../../../widgets/glass_widgets.dart';

class LogoPresetItem {
  final String id;
  final String title;
  final String subtitle;
  final IconData icon;

  const LogoPresetItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
  });
}

class LogoCuePicker extends StatelessWidget {
  final String selectedLogoPreset;
  final ValueChanged<LogoPresetItem> onPresetSelected;

  const LogoCuePicker({
    super.key,
    required this.selectedLogoPreset,
    required this.onPresetSelected,
  });

  static const List<LogoPresetItem> presets = [
    LogoPresetItem(
      id: 'emblem',
      title: 'Sanctuary Church Emblem',
      subtitle: 'Main church logo & sanctuary branding template',
      icon: Icons.church_outlined,
    ),
    LogoPresetItem(
      id: 'giving_first_bank',
      title: 'First Bank Giving Template',
      subtitle: 'Church bank accounts for tithes & offerings',
      icon: Icons.account_balance_outlined,
    ),
    LogoPresetItem(
      id: 'theme_banner',
      title: 'Annual Faith Theme Banner',
      subtitle: 'Vision, faith declaration & theme of the month',
      icon: Icons.auto_awesome_outlined,
    ),
    LogoPresetItem(
      id: 'welcome_emblem',
      title: 'Welcome & Fellowship Emblem',
      subtitle: 'First-time visitors greeting & reception slide',
      icon: Icons.handshake_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select Church Identity / Screen Preset',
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
              final isChosen = selectedLogoPreset == preset.id;
              return HoverBuilder(
                builder: (context, isHovered) {
                  return GestureDetector(
                    onTap: () => onPresetSelected(preset),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
                              color: colors.emeraldLive.withAlpha(isDark ? 40 : 30),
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
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: OutfitStyle.get(
                                    fontSize: 11.5,
                                    fontWeight: isChosen ? FontWeight.bold : FontWeight.w600,
                                    color: isChosen ? colors.emeraldLive : colors.foreground,
                                  ),
                                ),
                                Text(
                                  preset.subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: OutfitStyle.get(
                                    fontSize: 10,
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ],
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
