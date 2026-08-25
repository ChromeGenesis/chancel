import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/bible_models.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

/// Leading style for [VerseCard]: the full reference pill (search results)
/// or a compact verse-number tile (chapter browsing, where the book/chapter
/// is already on screen).
enum VerseCardLeading { reference, number }

/// Card for a single verse in the scriptures workspace. Search results and
/// chapter browsing share this render path so the two lists can't drift.
///
/// When [interlinearWords] is non-null the verse renders in interlinear mode:
/// each word shows original text, Strong's number, and English gloss.
class VerseCard extends StatelessWidget {
  final VerseItem verse;
  final bool isLive;
  final VoidCallback onTap;
  final VoidCallback onCopy;
  final VerseCardLeading leading;

  /// When provided, renders the verse in interlinear (word-by-word) mode.
  final List<InterlinearWord>? interlinearWords;

  /// Called when the user taps a Strong's number badge in interlinear mode.
  final ValueChanged<String>? onTapStrongs;

  const VerseCard({
    super.key,
    required this.verse,
    required this.isLive,
    required this.onTap,
    required this.onCopy,
    this.leading = VerseCardLeading.reference,
    this.interlinearWords,
    this.onTapStrongs,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isInterlinear =
        interlinearWords != null && interlinearWords!.isNotEmpty;

    return GlassMorphicCard(
      isSelected: isLive,
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Tooltip(
            message: 'Copy verse',
            child: GestureDetector(
              onTap: onCopy,
              child: leading == VerseCardLeading.reference
                  ? Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primary.withAlpha(40),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: colors.primary.withAlpha(90)),
                      ),
                      child: Text(
                        verse.reference,
                        style: OutfitStyle.get(
                          color: colors.primary,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    )
                  : Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: isLive
                            ? colors.primary
                            : colors.primary.withAlpha(30),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: colors.primary.withAlpha(90)),
                      ),
                      child: Center(
                        child: Text(
                          '${verse.verse}',
                          style: OutfitStyle.get(
                            color: isLive
                                ? colors.scaffoldBackground
                                : colors.primary,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: isInterlinear
                ? _buildInterlinearView(context, colors)
                : Text(
                    verse.text,
                    style: OutfitStyle.get(
                      fontSize: 13,
                      color: colors.foreground,
                      height: 1.35,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// Builds the compact interlinear layout.
  /// Each word shows original text, Strong's number, and english gloss.
  /// Empty-gloss words (Greek articles) are filtered out.
  Widget _buildInterlinearView(BuildContext context, RhemaColors colors) {
    final words = interlinearWords!
        .where((w) => w.english.isNotEmpty)
        .toList();

    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: words.map((w) {
        final langColor = w.isHebrew
            ? const Color(0xFF4FC3F7)
            : const Color(0xFFEF5350);

        return GestureDetector(
          onTap: onTapStrongs != null ? () => onTapStrongs!(w.strongs) : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
            decoration: BoxDecoration(
              color: langColor.withAlpha(10),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: langColor.withAlpha(30)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Original text (primary)
                Text(
                  w.original,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: langColor,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 1),
                // Strong's number
                Text(
                  w.strongs,
                  style: TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.bold,
                    color: langColor.withAlpha(180),
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: 1),
                // English gloss
                Text(
                  w.english,
                  style: OutfitStyle.get(
                    fontSize: 10,
                    color: colors.textSecondary,
                    height: 1.0,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}
