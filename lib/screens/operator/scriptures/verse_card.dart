import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';
import '../../../widgets/shared/schedule_drag_feedback.dart';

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

    final card = GlassMorphicCard(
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

    return Draggable<VerseItem>(
      data: verse,
      dragAnchorStrategy: ScheduleDragFeedback.anchorBelowPointer,
      feedback: ScheduleDragFeedback(
        icon: Icons.menu_book_outlined,
        title: verse.reference,
        color: const Color(0xFFF59E0B),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: card),
      child: card,
    );
  }

  /// Builds the inline Strong's view via the shared renderer so the verse
  /// cards, live monitor, and TV projector all render identically.
  Widget _buildStrongInline(BuildContext context, ChancelColors colors) {
    return StrongsInlineText(
      aligned: alignInterlinear(
        verse.text,
        interlinearWords!,
        (w) => w.english,
      ),
      baseStyle: OutfitStyle.get(
        fontSize: 13,
        color: colors.foreground,
        height: 1.45,
      ),
      strongsOf: (w) => w.strongs,
      onTapStrongs: onTapStrongs,
    );
  }
}
