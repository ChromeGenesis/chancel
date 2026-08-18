import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

/// Leading style for [VerseCard]: the full reference pill (search results)
/// or a compact verse-number tile (chapter browsing, where the book/chapter
/// is already on screen).
enum VerseCardLeading { reference, number }

/// Card for a single verse in the scriptures workspace. Search results and
/// chapter browsing share this render path so the two lists can't drift.
class VerseCard extends StatelessWidget {
  final VerseItem verse;
  final bool isLive;
  final VoidCallback onTap;
  final VoidCallback onCopy;
  final VerseCardLeading leading;

  const VerseCard({
    super.key,
    required this.verse,
    required this.isLive,
    required this.onTap,
    required this.onCopy,
    this.leading = VerseCardLeading.reference,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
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
                        style: GoogleFonts.outfit(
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
                          style: GoogleFonts.outfit(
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
            child: Text(
              verse.text,
              style: GoogleFonts.outfit(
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
}
