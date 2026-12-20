import 'package:flutter/material.dart';

import '../../../../services/bible_engine.dart';
import '../../../../services/theme_service.dart';
import '../../../../widgets/glass_widgets.dart';

/// Scripture navigation transport deck for the operator monitor.
class MonitorScriptureDeck extends StatelessWidget {
  final DisplayState state;
  final VoidCallback onPrevVerse;
  final VoidCallback onNextVerse;

  const MonitorScriptureDeck({
    super.key,
    required this.state,
    required this.onPrevVerse,
    required this.onNextVerse,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final verse = state.activeScripture!;

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header: Icon + Label + Reference Badge
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.menu_book, size: 17, color: colors.primary),
                const SizedBox(width: 6),
                Text(
                  'SCRIPTURE CUE',
                  style: OutfitStyle.get(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.6,
                    color: colors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: colors.primary.withAlpha(25),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: colors.primary.withAlpha(80)),
                ),
                child: Text(
                  '${verse.reference} (${BibleEngine.displayTranslationCode(verse.translation)})',
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: OutfitStyle.get(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: colors.primary,
                  ),
                ),
              ),
            ),
          ],
        ),

        // Stepper Buttons
        Row(
          children: [
            Expanded(
              child: GlassButton(
                icon: const Icon(Icons.arrow_back, size: 15),
                label: 'Prev Verse',
                padding: const EdgeInsets.symmetric(vertical: 10),
                fontSize: 12,
                onPressed: onPrevVerse,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GlassButton(
                icon: const Icon(Icons.arrow_forward, size: 15),
                label: 'Next Verse',
                padding: const EdgeInsets.symmetric(vertical: 10),
                fontSize: 12,
                isPrimary: true,
                onPressed: onNextVerse,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
