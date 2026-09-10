import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

/// Stepper bar docked at the base of the scriptures workspace — prev/next
/// verse controls, a copyable live-reference pill, and a scrollable row of
/// the chapter's verse numbers with the live one highlighted. Selecting a
/// verse never moves items under the cursor because this stays docked.
class VerseStepperBar extends StatelessWidget {
  final VerseItem activeScripture;
  final List<VerseItem> chapterVerses;
  final ScrollController stepperController;
  final VoidCallback onPrevVerse;
  final VoidCallback onNextVerse;
  final void Function(VerseItem verse) onSelectVerse;
  final void Function(VerseItem verse) onCopyVerse;

  const VerseStepperBar({
    super.key,
    required this.activeScripture,
    required this.chapterVerses,
    required this.stepperController,
    required this.onPrevVerse,
    required this.onNextVerse,
    required this.onSelectVerse,
    required this.onCopyVerse,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return GlassMorphicCard(
      borderRadius: 12,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      style: const GlassCardStyle(
        backgroundAlpha: 40,
        borderAlpha: 45,
        blurSigma: 10,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              GlassIconButton(
                icon: Icons.chevron_left,
                size: 28,
                iconSize: 18,
                tooltip: 'Previous Verse (Arrow Left)',
                onPressed: onPrevVerse,
              ),
              const SizedBox(width: 8),
              HoverBuilder(
                builder: (context, isHovered) {
                  return GestureDetector(
                    onTap: () => onCopyVerse(activeScripture),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primary.withAlpha(isHovered ? 65 : 45),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: colors.primary),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            activeScripture.reference,
                            style: OutfitStyle.get(
                              color: colors.primary,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(Icons.copy, size: 13, color: colors.primary),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 8),
              GlassIconButton(
                icon: Icons.chevron_right,
                size: 28,
                iconSize: 18,
                tooltip: 'Next Verse (Arrow Right)',
                onPressed: onNextVerse,
              ),
            ],
          ),

          // Quick Verse Numbers in Chapter
          if (chapterVerses.isNotEmpty)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 14),
                child: SizedBox(
                  height: 28,
                  child: Listener(
                    onPointerSignal: (pointerSignal) {
                      if (pointerSignal is PointerScrollEvent &&
                          stepperController.hasClients) {
                        final delta =
                            pointerSignal.scrollDelta.dy != 0
                            ? pointerSignal.scrollDelta.dy
                            : pointerSignal.scrollDelta.dx;
                        if (delta != 0) {
                          final newOffset = (stepperController.offset + delta)
                              .clamp(
                                0.0,
                                stepperController.position.maxScrollExtent,
                              );
                          stepperController.jumpTo(newOffset);
                        }
                      }
                    },
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context).copyWith(
                        dragDevices: {
                          PointerDeviceKind.touch,
                          PointerDeviceKind.mouse,
                          PointerDeviceKind.trackpad,
                          PointerDeviceKind.stylus,
                        },
                      ),
                      child: ListView.separated(
                        controller: stepperController,
                        scrollDirection: Axis.horizontal,
                        physics: const ClampingScrollPhysics(),
                        itemCount: chapterVerses.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 4),
                        itemBuilder: (ctx, idx) {
                          final v = chapterVerses[idx];
                          final isLive =
                              activeScripture.reference == v.reference;
                          return HoverBuilder(
                            builder: (context, isHovered) {
                              return GestureDetector(
                                onTap: () => onSelectVerse(v),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 140),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isLive
                                        ? colors.primary
                                        : isHovered
                                        ? colors.border.withAlpha(
                                            context.isDark ? 30 : 22,
                                          )
                                        : colors.border.withAlpha(
                                            context.isDark ? 15 : 10,
                                          ),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: isLive
                                          ? colors.primary
                                          : isHovered
                                          ? colors.border.withAlpha(
                                              context.isDark ? 50 : 40,
                                            )
                                          : colors.border.withAlpha(
                                              context.isDark ? 20 : 15,
                                            ),
                                    ),
                                  ),
                                  child: Text(
                                    v.verse.toString(),
                                    style: OutfitStyle.get(
                                      fontSize: 11,
                                      fontWeight: isLive
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                      color: isLive
                                          ? colors.scaffoldBackground
                                          : colors.textSecondary,
                                    ),
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
