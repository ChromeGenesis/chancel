import 'package:flutter/material.dart';

import '../../../services/bible_engine.dart';
import '../../../services/display_sync.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';
import 'scripture_sheets.dart';

/// Compact single-row chip strip of detected spoken references.
class SpokenReferencesStrip extends StatelessWidget {
  final List<DetectedCitation> verses;
  final ValueChanged<VerseItem> onSelectVerse;

  const SpokenReferencesStrip({
    super.key,
    required this.verses,
    required this.onSelectVerse,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (verses.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.auto_awesome, size: 14, color: colors.primary),
            const SizedBox(width: 6),
            Text(
              'Spoken (${verses.length})',
              style: OutfitStyle.get(
                fontWeight: FontWeight.bold,
                fontSize: 11,
                color: colors.foreground,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SizedBox(
                height: 32,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: verses.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (ctx, idx) {
                    final item = verses[idx];
                    final isLive =
                        DisplaySyncService
                            .instance
                            .state
                            .activeScripture
                            ?.reference ==
                        item.reference;
                    return Tooltip(
                      message: '${item.reference}\n"${item.text}"',
                      waitDuration: const Duration(milliseconds: 500),
                      child: GestureDetector(
                        onTap: () {
                          final parsed = BibleEngine.parseReferenceString(
                            item.reference,
                          );
                          onSelectVerse(
                            VerseItem(
                              reference: item.reference,
                              book:
                                  parsed?.book ??
                                  item.reference.split(' ').first,
                              chapter: parsed?.chapter ?? 1,
                              verse: parsed?.verseStart ?? 1,
                              text: item.text,
                            ),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isLive
                                ? colors.goldPrimary.withAlpha(28)
                                : colors.primary.withAlpha(20),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isLive
                                  ? colors.goldPrimary
                                  : colors.primary.withAlpha(70),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                item.reference,
                                style: OutfitStyle.get(
                                  color: isLive
                                      ? colors.textGold
                                      : colors.primary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                item.time,
                                style: FiraCodeStyle.get(
                                  fontSize: 9,
                                  color: colors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(width: 8),
            GlassIconButton(
              icon: Icons.list_alt,
              size: 28,
              iconSize: 14,
              tooltip: 'All spoken references',
              onPressed: () => showSpokenReferencesSheet(
                context,
                verses: verses,
                onSelectVerse: onSelectVerse,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
