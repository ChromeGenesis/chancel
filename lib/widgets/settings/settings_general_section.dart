import 'package:flutter/material.dart';

import '../../services/bible_engine.dart';
import '../glass_widgets.dart';
import 'settings_arrow_nav_scope.dart';
import 'settings_content.dart';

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
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(
          title: 'Scripture index',
          description:
              'Which text the search index is built from. Dynamic search follows the translation you are browsing; KJV is fixed and offline.',
          child: ArrowNavigableRow(
            onActivate: () {
              final isKjv = searchTranslation == 'KJV';
              onSearchTranslationChanged(isKjv ? 'AUTO' : 'KJV');
            },
            builder: (context, focused) => GlassSegmentedControl<String>(
              selectedValue: searchTranslation == 'KJV' ? 'KJV' : 'AUTO',
              onValueChanged: (v) => onSearchTranslationChanged(v),
              children: const {
                'AUTO': Text('Dynamic'),
                'KJV': Text('KJV fixed'),
              },
            ),
          ),
        ),
        const SizedBox(height: 20),
        SettingsGroup(
          title: 'Default translation',
          description:
              'Used when a verse or passage is opened without a translation chosen.',
          child: ArrowNavigableRow(
            onActivateDirectional: (forward) {
              final idx = translations.indexOf(defaultTranslation);
              final step = forward ? 1 : -1;
              final next =
                  translations[(idx + step + translations.length) %
                      translations.length];
              onTranslationChanged(next);
            },
            builder: (context, focused) => GlassSelect<String>(
              label: 'Translation',
              value: defaultTranslation,
              items: [
                for (final t in translations)
                  GlassSelectItem(
                    value: t,
                    label: '$t (${BibleEngine.translationKind(t)})',
                  ),
              ],
              onChanged: (v) {
                if (v != null) onTranslationChanged(v);
              },
            ),
          ),
        ),
      ],
    );
  }
}
