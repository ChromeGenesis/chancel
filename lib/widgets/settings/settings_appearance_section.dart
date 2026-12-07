import 'package:flutter/material.dart';

import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'settings_arrow_nav_scope.dart';
import 'settings_content.dart';

class SettingsAppearanceSection extends StatelessWidget {
  final ThemeMode selectedThemeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final AccentPreset selectedAccent;
  final ValueChanged<AccentPreset> onAccentChanged;

  const SettingsAppearanceSection({
    super.key,
    required this.selectedThemeMode,
    required this.onThemeModeChanged,
    required this.selectedAccent,
    required this.onAccentChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final themeMode = SettingsGroup(
      title: 'Theme mode',
      description: 'Choose how Chancel follows your system appearance.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ArrowNavigableRow(
            onActivate: () {
              const order = [ThemeMode.dark, ThemeMode.light, ThemeMode.system];
              final idx = order.indexOf(selectedThemeMode);
              onThemeModeChanged(order[(idx + 1) % order.length]);
            },
            builder: (context, focused) => GlassSegmentedControl<ThemeMode>(
              selectedValue: selectedThemeMode,
              children: const {
                ThemeMode.dark: Row(
                  children: [
                    Icon(Icons.dark_mode, size: 15),
                    SizedBox(width: 7),
                    Text('Dark'),
                  ],
                ),
                ThemeMode.light: Row(
                  children: [
                    Icon(Icons.light_mode, size: 15),
                    SizedBox(width: 7),
                    Text('Light'),
                  ],
                ),
                ThemeMode.system: Row(
                  children: [
                    Icon(Icons.brightness_auto, size: 15),
                    SizedBox(width: 7),
                    Text('System'),
                  ],
                ),
              },
              onValueChanged: onThemeModeChanged,
            ),
          ),
          const SettingsHint(
            'System follows the desktop setting. Changing the mode previews '
            'immediately.',
          ),
        ],
      ),
    );

    final accent = SettingsGroup(
      title: 'Accent colour',
      description: 'Used for selection, buttons and focus highlights.',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final itemWidth = (constraints.maxWidth - 10) / 2;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: AccentPreset.all.map((preset) {
              final selected = preset.id == selectedAccent.id;
              return SizedBox(
                width: itemWidth.clamp(120.0, 240.0),
                height: 42,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => onAccentChanged(preset),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: const EdgeInsets.symmetric(horizontal: 11),
                      decoration: BoxDecoration(
                        color: selected
                            ? colors.primary.withAlpha(context.isDark ? 30 : 18)
                            : colors.surfaceVariant,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: selected
                              ? colors.primary
                              : colors.borderSubtle,
                          width: selected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: context.isDark
                                  ? preset.darkPrimary
                                  : preset.lightPrimary,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              preset.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: OutfitStyle.get(
                                fontSize: 13.5,
                                fontWeight: selected
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: selected
                                    ? colors.textPrimary
                                    : colors.textSecondary,
                              ),
                            ),
                          ),
                          if (selected)
                            Icon(
                              Icons.check_rounded,
                              size: 15,
                              color: colors.primary,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          );
        },
      ),
    );

    return SettingsColumns(left: themeMode, right: accent);
  }
}
