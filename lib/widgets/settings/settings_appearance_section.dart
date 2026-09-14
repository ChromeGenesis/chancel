import 'package:flutter/material.dart';

import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'settings_arrow_nav_scope.dart';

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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Theme Switcher (Dark / Light / System)
        const SectionLabel(
          'Application Theme Mode',
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
          isUppercase: false,
        ),
        const SizedBox(height: 6),
        ArrowNavigableRow(
          onActivate: () {
            // ←/→ cycle: Dark → Light → System (wrap-around).
            const order = [ThemeMode.dark, ThemeMode.light, ThemeMode.system];
            final idx = order.indexOf(selectedThemeMode);
            onThemeModeChanged(order[(idx + 1) % order.length]);
          },
          builder: (context, focused) => GlassSegmentedControl<ThemeMode>(
            selectedValue: selectedThemeMode,
            children: const {
              ThemeMode.dark: Row(
                children: [
                  Icon(Icons.dark_mode, size: 14),
                  SizedBox(width: 6),
                  Text('Dark'),
                ],
              ),
              ThemeMode.light: Row(
                children: [
                  Icon(Icons.light_mode, size: 14),
                  SizedBox(width: 6),
                  Text('Light'),
                ],
              ),
              ThemeMode.system: Row(
                children: [
                  Icon(Icons.brightness_auto, size: 14),
                  SizedBox(width: 6),
                  Text('System'),
                ],
              ),
            },
            onValueChanged: onThemeModeChanged,
          ),
        ),
        const SizedBox(height: 14),

        // Accent color picker
        const SectionLabel(
          'App Accent Color',
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
          isUppercase: false,
        ),
        const SizedBox(height: 6),
        ArrowNavigableRow(
          onActivate: () {
            // ←/→ cycle accents: Amber → Emerald → Navy → Crimson.
            final presets = AccentPreset.all;
            final idx = presets.indexOf(selectedAccent);
            onAccentChanged(presets[(idx + 1) % presets.length]);
          },
          builder: (context, focused) => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: AccentPreset.all.map((preset) {
              final selected = preset.id == selectedAccent.id;
              return GestureDetector(
                onTap: () => onAccentChanged(preset),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceVariant,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: selected
                          ? preset.darkPrimary
                          : colors.border.withAlpha(30),
                      width: selected ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: preset.darkPrimary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        preset.label,
                        style: OutfitStyle.get(
                          fontSize: 11,
                          fontWeight: selected
                              ? FontWeight.bold
                              : FontWeight.w500,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}
