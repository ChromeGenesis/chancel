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
    final translation = SettingsGroup(
      title: 'Default translation',
      description:
          'Used when a verse or passage is opened without a translation '
          'chosen.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SettingsField(
            label: 'Translation',
            maxWidth: double.infinity,
            child: ArrowNavigableRow(
              onActivateDirectional: (forward) {
                if (translations.isEmpty) return;
                final idx = translations.indexOf(defaultTranslation);
                final step = forward ? 1 : -1;
                final next =
                    translations[(idx + step + translations.length) %
                        translations.length];
                onTranslationChanged(next);
              },
              builder: (context, focused) => GlassSelect<String>(
                value: defaultTranslation,
                prefixIcon: const Icon(Icons.menu_book_outlined, size: 15),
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
          const SettingsHint(
            'New passages open in this translation. The projector updates the '
            'next time a verse is shown.',
          ),
        ],
      ),
    );

    final index = SettingsGroup(
      title: 'Search index',
      description:
          'Which text the search index is built from. Dynamic follows the '
          'translation you are browsing; KJV is fixed and offline.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ArrowNavigableRow(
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
          const SettingsHint(
            'KJV fixed is fastest and fully offline. Dynamic can search any '
            'installed translation but switches the index as you browse.',
          ),
        ],
      ),
    );

    return SettingsColumns(left: translation, right: index);
  }
}
