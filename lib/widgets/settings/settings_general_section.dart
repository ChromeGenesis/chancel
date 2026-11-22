import 'package:flutter/material.dart';

import '../../services/bible_engine.dart';
import '../glass_widgets.dart';
import 'settings_arrow_nav_scope.dart';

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

  static String _translationKind(String code) {
    if (BibleEngine.offlineTranslations.contains(code)) return 'Offline';
    if (code == 'ESV' || code == 'WEB') return 'Online';
    return 'Extension';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Scripture Search Translation
        const SectionLabel(
          'Scripture Search Index',
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
          isUppercase: false,
        ),
        const SizedBox(height: 6),
        ArrowNavigableRow(
          onActivate: () {
            // ←/→ toggle the search index between Dynamic and KJV.
            final isKjv = searchTranslation == 'KJV';
            onSearchTranslationChanged(isKjv ? 'AUTO' : 'KJV');
          },
          builder: (context, focused) => GlassSegmentedControl<String>(
            selectedValue: (searchTranslation == 'KJV') ? 'KJV' : 'AUTO',
            onValueChanged: (v) => onSearchTranslationChanged(v),
            children: const {
              'AUTO': Text('Dynamic (Active)'),
              'KJV': Text('KJV Index'),
            },
          ),
        ),
        const SizedBox(height: 14),

        // Default Translation
        const SectionLabel(
          'Default Bible Translation',
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
          isUppercase: false,
        ),
        const SizedBox(height: 4),
        Builder(
          builder: (context) {
            return ArrowNavigableRow(
              onActivateDirectional: (forward) {
                // ←/→ walk the translation list in the pressed direction,
                // wrapping; the wrap mirrors the dropdown's own cycling.
                final idx = translations.indexOf(defaultTranslation);
                final step = forward ? 1 : -1;
                final next = translations[(idx + step + translations.length) %
                    translations.length];
                onTranslationChanged(next);
              },
              builder: (context, focused) => GlassSelect<String>(
                value: defaultTranslation,
                items: translations.map((t) {
                  return GlassSelectItem(
                    value: t,
                    label: '$t (${_translationKind(t)})',
                  );
                }).toList(),
                onChanged: (v) {
                  if (v != null) onTranslationChanged(v);
                },
              ),
            );
          },
        ),
      ],
    );
  }
}
