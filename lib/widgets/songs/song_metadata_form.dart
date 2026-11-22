import 'package:flutter/material.dart';

import '../../services/theme_service.dart';
import '../glass_widgets.dart';

/// Metadata form for song title, key, artist and CCLI number.
///
/// Extracted from NewSongModal to reduce file size and improve maintainability.
class SongMetadataForm extends StatelessWidget {
  final TextEditingController titleController;
  final TextEditingController artistController;
  final TextEditingController ccliController;
  final String selectedKey;
  final ValueChanged<String> onKeyChanged;

  const SongMetadataForm({
    super.key,
    required this.titleController,
    required this.artistController,
    required this.ccliController,
    required this.selectedKey,
    required this.onKeyChanged,
  });

  static const List<String> _musicalKeys = [
    'C',
    'Db',
    'D',
    'Eb',
    'E',
    'F',
    'F#',
    'G',
    'Ab',
    'A',
    'Bb',
    'B',
  ];

  // (#82) Built once instead of rebuilding the item list on every build.
  static final List<GlassSelectItem<String>> _musicalKeyItems = _musicalKeys
      .map((k) => GlassSelectItem<String>(value: k, label: k))
      .toList();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionLabel(
                    'Song Title',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0,
                    isUppercase: false,
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: titleController,
                    autofocus: true,
                    style: OutfitStyle.get(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                    decoration: glassInputDecoration(
                      context: context,
                      hintText: 'e.g. Eze Abata, Way Maker',
                      hintStyle: OutfitStyle.get(
                        color: colors.textSecondary.withAlpha(140),
                        fontSize: 12,
                      ),
                      prefixIcon: Icon(
                        Icons.title,
                        size: 15,
                        color: colors.goldPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionLabel(
                    'Key',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0,
                    isUppercase: false,
                  ),
                  const SizedBox(height: 4),
                  GlassSelect<String>(
                    value: selectedKey,
                    items: _musicalKeyItems,
                    onChanged: (v) {
                      if (v != null) onKeyChanged(v);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionLabel(
                    'Artist / Author',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0,
                    isUppercase: false,
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: artistController,
                    style: OutfitStyle.get(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                    decoration: glassInputDecoration(
                      context: context,
                      hintText: 'e.g. Chinyere Udoma',
                      hintStyle: OutfitStyle.get(
                        color: colors.textSecondary.withAlpha(140),
                        fontSize: 12,
                      ),
                      prefixIcon: Icon(
                        Icons.person_outline,
                        size: 15,
                        color: colors.goldPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: 220,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionLabel(
                'CCLI Number',
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0,
                isUppercase: false,
              ),
              const SizedBox(height: 4),
              TextField(
                controller: ccliController,
                style: OutfitStyle.get(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
                decoration: glassInputDecoration(
                  context: context,
                  hintText: 'e.g. 4455189',
                  hintStyle: OutfitStyle.get(
                    color: colors.textSecondary.withAlpha(140),
                    fontSize: 12,
                  ),
                  prefixIcon: Icon(
                    Icons.numbers,
                    size: 15,
                    color: colors.goldPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
