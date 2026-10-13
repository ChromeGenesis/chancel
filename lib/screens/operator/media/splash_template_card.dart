import 'package:flutter/material.dart';

import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

/// One church splash template in the Service Deck's grid.
///
/// The template's own render is the hero — it *is* the preview, name, tagline,
/// emblem and background included — and a footer strip carries what a wall of
/// thumbnails cannot: what the template is called and which layout family it
/// uses. The previous card was a bare preview inside a border, which at grid
/// scale read as an empty black tile with a few letters in it.
class SplashTemplateCard extends StatelessWidget {
  /// Template name as saved; the caller falls back to [styleLabel] when empty.
  final String title;

  /// Layout family ("Cross Clean", "Badge", …) — the only place the operator
  /// can see which arrangement a saved splash uses.
  final String styleLabel;

  /// Built-in templates are the shipped presets; user templates can be edited
  /// and deleted.
  final bool isBuiltIn;

  /// Armed = on the projector's splash switch (gold), live = on screen now
  /// (green). Both are stated in words on the badge, never by colour alone.
  final bool isSelected;
  final bool isLive;
  final bool isFocused;

  final Widget preview;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;

  const SplashTemplateCard({
    super.key,
    required this.title,
    required this.styleLabel,
    required this.isBuiltIn,
    required this.isSelected,
    required this.isLive,
    required this.preview,
    required this.onTap,
    required this.onEdit,
    this.onDelete,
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

        return GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            decoration: BoxDecoration(
              color: colors.surface.withAlpha(isDark ? 130 : 190),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color:
                    accent?.withAlpha(190) ??
                    colors.border.withAlpha(isDark ? 35 : 22),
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
                // ── Preview ──────────────────────────────────────────────────
                Expanded(
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(11),
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Container(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xFF101827), Color(0xFF030712)],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: preview,
                              ),
                            ),
                          ),
                        ),
                        // Top-LEFT: the template's own emblem sits centred and
                        // its name under that, so a top-right badge landed on
                        // the artwork instead of beside it.
                        if (isLive || isSelected)
                          Positioned(
                            top: 6,
                            left: 6,
                            child: isLive
                                ? const LiveBadge.live()
                                : const ArmedBadge(),
                          ),
                      ],
                    ),
                  ),
                ),

                // ── Footer: identity, and the actions that change it ────────
                Container(
                  height: 40,
                  padding: const EdgeInsets.only(left: 8, right: 4),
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
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: accent ?? colors.foreground,
                              ),
                            ),
                            Text(
                              isBuiltIn
                                  ? '$styleLabel · Built-in'
                                  : '$styleLabel · Custom',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: OutfitStyle.get(
                                fontSize: 9,
                                color: colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Reserved slot, not a floating overlay: the actions fade
                      // in on hover, and the reserved width is what keeps the
                      // template name from jumping when they do.
                      SizedBox(
                        width: 56,
                        child: AnimatedOpacity(
                          opacity: showActions ? 1 : 0,
                          duration: const Duration(milliseconds: 130),
                          child: IgnorePointer(
                            ignoring: !showActions,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (onDelete != null)
                                  _CardAction(
                                    icon: Icons.delete_outline,
                                    tooltip: 'Delete template',
                                    color: colors.roseDanger,
                                    onTap: onDelete!,
                                  ),
                                _CardAction(
                                  icon: Icons.edit_outlined,
                                  tooltip: 'Edit template',
                                  color: colors.goldPrimary,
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
        );
      },
    );
  }
}

/// Compact footer action button. 26x26 with a 13px glyph — matched to the
/// footer's 40px height so the row never pushes the card's own layout around.
class _CardAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  const _CardAction({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(icon, size: 13, color: color),
        ),
      ),
    );
  }
}
