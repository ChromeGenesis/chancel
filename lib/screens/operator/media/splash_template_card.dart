import 'package:flutter/material.dart';

import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

/// One church splash template in the Service Deck's grid.
///
/// The body is the template's own staged preview ([SplashPreviewStage],
/// supplied by the caller as [preview]) because the artwork *is* the reason
/// to pick one splash over another; the footer is a quiet two-line caption
/// and the shared [PresetCardIconButton] actions, like the sibling preset
/// cards. Nothing else is painted on the stage — an earlier pass put a
/// category pill in the top corner of every card and it read as decoration
/// generated to fill space, duplicating the footer title it sat above.
///
/// The footer must not repeat the preview. Every built-in ships with the
/// same church name and tagline, so a footer titled with the saved name read
/// "Mcfan Sanctuary" five times under five lockups. [title] is therefore
/// the layout's name for built-ins and the saved name for customs — the one
/// field that actually differs between cards that share a style — and
/// [subtitle] is a short origin line ("Built-in preset", "Clean · Custom")
/// that fits on one line instead of truncating a catalogue description
/// with an ellipsis.
class SplashTemplateCard extends StatelessWidget {
  /// Footer headline: the style label for built-ins, the saved template
  /// name for customs (the caller falls back to the style label when a
  /// custom name is empty).
  final String title;

  /// Footer sub-line: short origin metadata that fits on one line
  /// ("Built-in preset", or a custom template's style + origin).
  final String subtitle;

  /// Armed = on the projector's splash switch (gold), live = on screen now
  /// (green). Both are stated in words on the badge, never by colour alone.
  final bool isSelected;
  final bool isLive;
  final bool isFocused;

  /// The staged lockup. Fills the stage area edge to edge; the only thing
  /// painted over it is the armed/live badge, and only on the one card
  /// that owns that state.
  final Widget preview;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;

  const SplashTemplateCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.preview,
    required this.onTap,
    required this.onEdit,
    this.onDelete,
    this.isSelected = false,
    this.isLive = false,
    this.isFocused = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return HoverBuilder(
      builder: (context, isHovered) {
        final accent = isLive
            ? colors.live
            : isSelected
            ? colors.goldPrimary
            : isFocused
            ? colors.primary
            : null;
        // The armed card keeps its actions on screen: it is the one the
        // operator is most likely to be editing, and hiding them behind a
        // hover made "how do I rename this?" a hunt.
        final showActions = isHovered || isFocused || isSelected;

        return Semantics(
          button: true,
          selected: isSelected,
          label: isLive
              ? '$title splash, live on screen'
              : isSelected
              ? '$title splash, armed'
              : 'Broadcast the $title splash',
          child: GestureDetector(
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              decoration: BoxDecoration(
                color: colors.surface.withAlpha(isDark ? 130 : 190),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color:
                      accent?.withAlpha(190) ??
                      colors.border.withAlpha(
                        isHovered ? (isDark ? 80 : 55) : (isDark ? 38 : 24),
                      ),
                  width: accent != null ? 1.5 : 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(accent != null ? 150 : 70),
                    blurRadius: accent != null ? 14 : 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  // ── Stage: the lockup on its projector backdrop ────────
                  Expanded(
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(11),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          preview,
                          // A short top scrim keeps the state badge readable
                          // over bright presets (Midnight Gold paints an
                          // amber centre right where the badge sits).
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            height: 34,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.black.withAlpha(110),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),
                          ),
                          // Only the armed/live card gets a badge, top
                          // right, in the dark falloff of the backdrop.
                          // ArmedBadge, not LiveBadge.armed: the latter
                          // paints the green live colour under an ARMED
                          // label.
                          if (isLive || isSelected)
                            Positioned(
                              top: 6,
                              right: 6,
                              child: isLive
                                  ? const LiveBadge.live()
                                  : const ArmedBadge(),
                            ),
                        ],
                      ),
                    ),
                  ),

                  // ── Footer: identity, and the actions that change it ──
                  Container(
                    height: 48,
                    padding: const EdgeInsets.only(left: 10, right: 6),
                    decoration: BoxDecoration(
                      color: colors.surface.withAlpha(isDark ? 90 : 130),
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(11),
                      ),
                      border: Border(
                        top: BorderSide(
                          color: colors.border.withAlpha(isDark ? 30 : 20),
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: OutfitStyle.get(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: accent ?? colors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: OutfitStyle.get(
                                  fontSize: 10,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Reserved slot, not a floating overlay: the actions
                        // fade in on hover, and the reserved width is what
                        // keeps the template name from jumping when they do.
                        // Two 30px preset-card buttons need 60px; 64 leaves
                        // the row's own padding breathing room.
                        SizedBox(
                          width: 64,
                          child: AnimatedOpacity(
                            opacity: showActions ? 1 : 0,
                            duration: const Duration(milliseconds: 130),
                            child: IgnorePointer(
                              ignoring: !showActions,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  if (onDelete != null)
                                    PresetCardIconButton(
                                      icon: Icons.delete_outline,
                                      tooltip: 'Delete template',
                                      color: colors.roseDanger,
                                      onTap: onDelete!,
                                    ),
                                  PresetCardIconButton(
                                    icon: Icons.edit_outlined,
                                    tooltip: 'Edit template',
                                    onTap: onEdit,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
