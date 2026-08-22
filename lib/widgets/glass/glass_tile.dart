import 'package:flutter/material.dart';

import '../../services/theme_service.dart';
import '../shared/hover_builder.dart';
import '../shared/text_style_cache.dart';

/// Individual glass tile for menus, settings, and list views.
class GlassTile extends StatelessWidget {
  final Widget? prefix;
  final Widget title;
  final Widget? subtitle;
  final Widget? details;
  final Widget? suffix;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  const GlassTile({
    super.key,
    this.prefix,
    required this.title,
    this.subtitle,
    this.details,
    this.suffix = const Icon(
      Icons.chevron_right_rounded,
      size: 18,
      color: Colors.white70,
    ),
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 16.0, vertical: 14.0),
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;

    return HoverBuilder(
      builder: (context, isHovered) {
        final bgAlpha = isHovered ? (isDark ? 55 : 45) : (isDark ? 25 : 20);
        final bgColor = colors.surface.withAlpha(bgAlpha);

        return GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            padding: padding,
            decoration: BoxDecoration(color: bgColor),
            child: Row(
              children: [
                if (prefix != null) ...[
                  IconTheme(
                    data: IconThemeData(color: colors.primary, size: 20),
                    child: Center(
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: Center(child: prefix),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DefaultTextStyle(
                        style: OutfitStyle.get(
                          color: colors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                        child: title,
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        DefaultTextStyle(
                          style: OutfitStyle.get(
                            color: colors.textMuted,
                            fontSize: 12,
                            fontWeight: FontWeight.w300,
                          ),
                          child: subtitle!,
                        ),
                      ],
                    ],
                  ),
                ),
                if (details != null) ...[
                  const SizedBox(width: 8),
                  DefaultTextStyle(
                    style: OutfitStyle.get(
                      color: colors.goldPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    child: details!,
                  ),
                ],
                if (suffix != null) ...[
                  const SizedBox(width: 8),
                  suffix!,
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Group container for bundling multiple [GlassTile] items with frosted glass borders and separators.
class GlassTileGroup extends StatelessWidget {
  final Widget? label;
  final List<Widget> children;
  final double borderRadius;
  final bool showDividers;

  const GlassTileGroup({
    super.key,
    this.label,
    required this.children,
    this.borderRadius = 14.0,
    this.showDividers = true,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: DefaultTextStyle(
              style: OutfitStyle.get(
                color: colors.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
              ),
              child: label!,
            ),
          ),
        ],
        ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          clipBehavior: Clip.antiAlias,
          child: Container(
            decoration: BoxDecoration(
              color: colors.surface.withAlpha(180),
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(color: colors.borderGlass, width: 1.0),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: _buildTiles(colors),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildTiles(RhemaColors colors) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      items.add(children[i]);
      if (showDividers && i < children.length - 1) {
        items.add(
          Divider(height: 1, thickness: 0.5, indent: 48, color: colors.divider),
        );
      }
    }
    return items;
  }
}
