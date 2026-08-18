import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/theme_service.dart';
import '../glass_widgets.dart';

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
    final isDark = context.isDark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Theme Switcher (Dark / Light / System)
        Text(
          'Application Theme Mode',
          style: GoogleFonts.outfit(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white70 : const Color(0xFF475569),
          ),
        ),
        const SizedBox(height: 6),
        GlassSegmentedControl<ThemeMode>(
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
        const SizedBox(height: 14),

        // Accent color picker
        Text(
          'App Accent Color',
          style: GoogleFonts.outfit(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white70 : const Color(0xFF475569),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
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
                  color: isDark
                      ? const Color(0xFF000000).withAlpha(180)
                      : Colors.white.withAlpha(220),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: selected
                        ? preset.darkPrimary
                        : (isDark
                              ? Colors.white.withAlpha(30)
                              : Colors.black.withAlpha(25)),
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
                      style: GoogleFonts.outfit(
                        fontSize: 11,
                        fontWeight: selected
                            ? FontWeight.bold
                            : FontWeight.w500,
                        color: isDark
                            ? Colors.white70
                            : const Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}
