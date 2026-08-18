import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/bible_engine.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';

class SettingsGeneralSection extends StatelessWidget {
  final String defaultTranslation;
  final List<String> translations;
  final ValueChanged<String?> onTranslationChanged;
  final bool autoPush;
  final ValueChanged<bool> onAutoPushChanged;

  const SettingsGeneralSection({
    super.key,
    required this.defaultTranslation,
    required this.translations,
    required this.onTranslationChanged,
    required this.autoPush,
    required this.onAutoPushChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Default Translation
        Text(
          'Default Bible Translation',
          style: GoogleFonts.outfit(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white70 : const Color(0xFF475569),
          ),
        ),
        const SizedBox(height: 4),
        GlassSelect<String>(
          value: defaultTranslation,
          items: translations
              .map(
                (t) => GlassSelectItem(
                  value: t,
                  label:
                      '$t (${BibleEngine.offlineTranslations.contains(t) ? 'Offline' : 'Online'})',
                ),
              )
              .toList(),
          onChanged: (v) {
            if (v != null) onTranslationChanged(v);
          },
        ),
        const SizedBox(height: 14),

        // Auto-push switch
        Text(
          'Auto-Push Live Citations',
          style: GoogleFonts.outfit(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white70 : const Color(0xFF475569),
          ),
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF000000).withAlpha(180)
                : Colors.white.withAlpha(220),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: isDark
                  ? Colors.white.withAlpha(30)
                  : Colors.black.withAlpha(25),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                autoPush ? 'Auto-Push ON' : 'Manual Review',
                style: GoogleFonts.outfit(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: autoPush
                      ? colors.goldPrimary
                      : (isDark
                            ? Colors.white70
                            : const Color(0xFF475569)),
                ),
              ),
              Switch(
                value: autoPush,
                activeThumbColor: colors.goldPrimary,
                onChanged: onAutoPushChanged,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
