import 'package:flutter/gestures.dart';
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

  /// When provided, renders the verse with inline Strong's annotations.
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
    final showStrongs =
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
            child: showStrongs
                ? _buildStrongInline(context, colors)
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

  /// Builds the inline Strong's view: normal verse text with small underlined
  /// Strong's numbers after each word.
  Widget _buildStrongInline(BuildContext context, RhemaColors colors) {
    final words = interlinearWords!;
    final kjvWords = verse.text.split(RegExp(r'\s+'));

    // Map each KJV word to its corresponding interlinear entry.
    // Interlinear has more words than KJV (Greek articles etc.), so we
    // walk through both lists greedily, skipping empty-gloss interlinear entries.
    final aligned = <({String kjv, InterlinearWord? interlinear})>[];
    int iw = 0;
    for (final kw in kjvWords) {
      while (iw < words.length && words[iw].english.isEmpty) {
        iw++;
      }
      aligned.add((
        kjv: kw,
        interlinear: iw < words.length ? words[iw] : null,
      ));
      iw++;
    }

    final linkColor = const Color(0xFF42A5F5);

    return RichText(
      text: TextSpan(
        style: OutfitStyle.get(
          fontSize: 13,
          color: colors.foreground,
          height: 1.45,
        ),
        children: [
          for (int i = 0; i < aligned.length; i++) ...[
            TextSpan(text: aligned[i].kjv),
            if (aligned[i].interlinear != null && onTapStrongs != null)
              TextSpan(
                text: ' ${aligned[i].interlinear!.strongs}',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: linkColor,
                  decoration: TextDecoration.underline,
                  decorationColor: linkColor.withAlpha(140),
                ),
                recognizer: TapGestureRecognizer()
                  ..onTap = () => onTapStrongs!(aligned[i].interlinear!.strongs),
              ),
            if (i < aligned.length - 1) const TextSpan(text: ' '),
          ],
        ],
      ),
    );
  }
}
