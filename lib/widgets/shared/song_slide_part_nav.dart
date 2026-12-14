import 'package:flutter/material.dart';

import '../../services/theme_service.dart';
import 'text_style_cache.dart';

/// Inline transport for a song section that paginated into several slides
/// ("BRIDGE 1/2").
///
/// One chip per sub-slide, so a continuation slide can be fired straight from
/// the surface the operator is already watching — the Live Monitor preview and
/// the section tile in the Songs workspace — instead of only through the arrow
/// keys or the separate Next Slide button in the monitor deck.
///
/// Renders nothing for a single-slide section, so unsplit content keeps its
/// existing layout. Callers that own a transport can pass [onPrevious] /
/// [onNext] to get chevrons beside the chips.
class SongSlidePartNav extends StatelessWidget {
  /// Number of sub-slides the section paginated into.
  final int partCount;

  /// Sub-slide currently on air (0-based), or -1 when this section is not the
  /// live one — no chip is highlighted then.
  final int activePartIndex;

  /// Fired with the 0-based sub-slide index the operator picked.
  final ValueChanged<int> onSelectPart;

  /// Section name ("Bridge"), used in the chip tooltips.
  final String sectionLabel;

  /// Optional transport chevrons; hidden while null.
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  final double fontSize;

  const SongSlidePartNav({
    super.key,
    required this.partCount,
    required this.activePartIndex,
    required this.onSelectPart,
    required this.sectionLabel,
    this.onPrevious,
    this.onNext,
    this.fontSize = 10,
  });

  @override
  Widget build(BuildContext context) {
    if (partCount < 2) return const SizedBox.shrink();
    final colors = context.colors;
    final isDark = context.isDark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
      decoration: BoxDecoration(
        // Opaque-ish so the chips stay readable over projected artwork or a
        // dark theme background in the monitor preview.
        color: colors.surface.withAlpha(isDark ? 215 : 240),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.borderSubtle, width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onPrevious != null)
            _Chevron(
              icon: Icons.chevron_left,
              tooltip: 'Previous slide',
              onTap: onPrevious!,
            ),
          for (var i = 0; i < partCount; i++) _chip(context, i),
          if (onNext != null)
            _Chevron(
              icon: Icons.chevron_right,
              tooltip: 'Next slide',
              onTap: onNext!,
            ),
        ],
      ),
    );
  }

  Widget _chip(BuildContext context, int index) {
    final colors = context.colors;
    final isActive = index == activePartIndex;

    return Tooltip(
      message: 'Go to $sectionLabel, part ${index + 1} of $partCount',
      waitDuration: const Duration(milliseconds: 350),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onSelectPart(index),
          child: Padding(
            // The visual chip stays compact; the transparent strip above and
            // below gives a mid-service finger a ~24px target.
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: isActive
                    ? colors.goldPrimary
                    : colors.surfaceVariant.withAlpha(
                        context.isDark ? 200 : 255,
                      ),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: isActive
                      ? colors.goldPrimary
                      : colors.borderSubtle.withAlpha(90),
                  width: 0.8,
                ),
              ),
              child: Text(
                '${index + 1}',
                style: OutfitStyle.get(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w800,
                  color: isActive ? colors.liveBadgeText : colors.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small transport chevron that matches the chip row's weight.
class _Chevron extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _Chevron({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 350),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1),
            child: Icon(icon, size: 15, color: colors.textSecondary),
          ),
        ),
      ),
    );
  }
}
