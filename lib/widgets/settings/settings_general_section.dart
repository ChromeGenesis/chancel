import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/bible_engine.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';

class SettingsGeneralSection extends StatelessWidget {
  final String defaultTranslation;
  final List<String> translations;
  final ValueChanged<String?> onTranslationChanged;

  const SettingsGeneralSection({
    super.key,
    required this.defaultTranslation,
    required this.translations,
    required this.onTranslationChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Default Translation
        Text(
          'Default Bible Translation',
          style: GoogleFonts.outfit(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 4),
        GlassSelect<String>(
          value: defaultTranslation,
          items: translations.map((t) {
            return GlassSelectItem(
              value: t,
              label:
                  '$t (${BibleEngine.offlineTranslations.contains(t) ? 'Offline' : 'Online'})',
            );
          }).toList(),
          onChanged: (v) {
            if (v != null) onTranslationChanged(v);
          },
        ),
      ],
    );
  }
}
