import 'package:flutter/material.dart';

import '../../services/bible_engine.dart';
import '../glass_widgets.dart';

class SettingsGeneralSection extends StatelessWidget {
  final String defaultTranslation;
  final String searchTranslation;
  final List<String> translations;
  final ValueChanged<String?> onTranslationChanged;
  final ValueChanged<String?> onSearchTranslationChanged;

  const SettingsGeneralSection({
    super.key,
    required this.defaultTranslation,
    required this.searchTranslation,
    required this.translations,
    required this.onTranslationChanged,
    required this.onSearchTranslationChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Default Translation
        const SectionLabel(
          'Default Bible Translation',
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
          isUppercase: false,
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
        const SizedBox(height: 14),

        // Scripture Search Translation
        const SectionLabel(
          'Scripture Search Index',
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
          isUppercase: false,
        ),
        const SizedBox(height: 4),
        GlassSelect<String>(
          value: searchTranslation,
          items: translations.map((t) {
            return GlassSelectItem(
              value: t,
              label:
                  '$t (${BibleEngine.offlineTranslations.contains(t) ? 'Offline' : 'Online'})',
            );
          }).toList(),
          onChanged: (v) {
            if (v != null) onSearchTranslationChanged(v);
          },
        ),
      ],
    );
  }
}
