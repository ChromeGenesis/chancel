import 'package:flutter/material.dart';

import '../../services/theme_service.dart';

/// Individual glass tile for menus, settings, and list views.
class GlassTile extends StatefulWidget {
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
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  });

  @override
  State<GlassTile> createState() => _GlassTileState();
}

class _GlassTileState extends State<GlassTile> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bgAlpha = _isPressed ? 45 : (_isHovered ? 25 : 0);

    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) {
          setState(() => _isPressed = false);
          widget.onTap?.call();
        },
        onTapCancel: () => setState(() => _isPressed = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          color: Colors.white.withAlpha(bgAlpha),
          padding: widget.padding,
          child: Row(
            children: [
              if (widget.prefix != null) ...[
                SizedBox(
                  width: 24,
                  child: Align(
                    alignment: Alignment.center,
                    child: IconTheme(
                      data: IconThemeData(color: colors.goldPrimary, size: 18),
                      child: widget.prefix!,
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
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                      child: widget.title,
                    ),
                    if (widget.subtitle != null) ...[
                      const SizedBox(height: 2),
                      DefaultTextStyle(
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w300,
                        ),
                        child: widget.subtitle!,
                      ),
                    ],
                  ],
                ),
              ),
              if (widget.details != null) ...[
                const SizedBox(width: 8),
                DefaultTextStyle(
                  style: TextStyle(
                    color: colors.goldPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  child: widget.details!,
                ),
              ],
              if (widget.suffix != null) ...[
                const SizedBox(width: 8),
                widget.suffix!,
              ],
            ],
          ),
        ),
      ),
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
              style: TextStyle(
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
