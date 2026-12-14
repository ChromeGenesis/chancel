import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/models.dart';
import '../../services/theme_service.dart';
import '../shared/text_style_cache.dart';

/// Opens the compact sort menu for the song library.
///
/// The menu is right-aligned under its trigger (the chip at the end of the
/// shelf-filter row) so it never covers the search field, and it flips above
/// the trigger when the library sits low on screen. No-blur glass per the
/// app-wide rule: opaque `colors.surface`, hairline border, soft shadow.
Future<void> showSongSortPopover(
  BuildContext context, {
  required SongSortOrder selected,
  required Offset anchorOffset,
  required Size anchorSize,
  required bool searchActive,
  required ValueChanged<SongSortOrder> onSelected,
}) {
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss Song Sort Menu',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (context, animation, secondaryAnimation) {
      return _SongSortMenu(
        selected: selected,
        anchorOffset: anchorOffset,
        anchorSize: anchorSize,
        searchActive: searchActive,
        onSelected: onSelected,
        animation: animation,
      );
    },
  );
}

class _SongSortMenu extends StatefulWidget {
  final SongSortOrder selected;
  final Offset anchorOffset;
  final Size anchorSize;
  final bool searchActive;
  final ValueChanged<SongSortOrder> onSelected;
  final Animation<double> animation;

  const _SongSortMenu({
    required this.selected,
    required this.anchorOffset,
    required this.anchorSize,
    required this.searchActive,
    required this.onSelected,
    required this.animation,
  });

  @override
  State<_SongSortMenu> createState() => _SongSortMenuState();
}

class _SongSortMenuState extends State<_SongSortMenu> {
  late int _highlighted = widget.selected.index;

  static const double _width = 212;
  static const double _rowHeight = 36;
  static const double _headerHeight = 30;
  static const double _footerHeight = 44;

  void _choose(SongSortOrder order) {
    widget.onSelected(order);
    Navigator.of(context).pop();
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final last = SongSortOrder.values.length - 1;
    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _choose(SongSortOrder.values[_highlighted]);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() => _highlighted = math.min(_highlighted + 1, last));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      setState(() => _highlighted = math.max(_highlighted - 1, 0));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home) {
      setState(() => _highlighted = 0);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end) {
      setState(() => _highlighted = last);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final screen = MediaQuery.sizeOf(context);

    final contentHeight =
        _headerHeight +
        (_rowHeight + 2) * SongSortOrder.values.length +
        (widget.searchActive ? _footerHeight : 0);

    // Right-align with the trigger so the menu grows leftwards, away from
    // the search field at the top of the column.
    double left = widget.anchorOffset.dx + widget.anchorSize.width - _width;
    left = left.clamp(12.0, math.max(12.0, screen.width - _width - 12));

    final below = widget.anchorOffset.dy + widget.anchorSize.height + 6;
    final openAbove = below + contentHeight > screen.height - 12;
    final top = openAbove
        ? math.max(12.0, widget.anchorOffset.dy - contentHeight - 6)
        : below;

    return Stack(
      children: [
        Positioned(
          left: left,
          top: top,
          child: FadeTransition(
            opacity: widget.animation,
            child: ScaleTransition(
              alignment: openAbove ? Alignment.bottomRight : Alignment.topRight,
              scale: Tween<double>(begin: 0.97, end: 1.0).animate(
                CurvedAnimation(
                  parent: widget.animation,
                  curve: Curves.easeOutCubic,
                ),
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: Container(
                  width: _width,
                  decoration: BoxDecoration(
                    // No-blur glass: opaque surface + hairline glass border +
                    // shadow, matching the artist filter popover.
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.borderGlass, width: 1),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(isDark ? 150 : 60),
                        blurRadius: 28,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Focus(
                    autofocus: true,
                    onKeyEvent: _handleKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 9, 14, 3),
                          child: Text(
                            'SORT BY',
                            style: OutfitStyle.get(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                              color: colors.textSecondary.withAlpha(170),
                            ),
                          ),
                        ),
                        for (var i = 0; i < SongSortOrder.values.length; i++)
                          _SortOptionRow(
                            order: SongSortOrder.values[i],
                            icon: _iconFor(SongSortOrder.values[i]),
                            isSelected:
                                SongSortOrder.values[i] == widget.selected,
                            isHighlighted: i == _highlighted,
                            onHover: () {
                              if (_highlighted == i) return;
                              setState(() => _highlighted = i);
                            },
                            onTap: () => _choose(SongSortOrder.values[i]),
                          ),
                        if (widget.searchActive)
                          Container(
                            padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                            decoration: BoxDecoration(
                              border: Border(
                                top: BorderSide(
                                  color: colors.borderSubtle.withAlpha(90),
                                ),
                              ),
                            ),
                            child: Text(
                              'Search results stay ranked by relevance.',
                              style: OutfitStyle.get(
                                fontSize: 10,
                                height: 1.3,
                                color: colors.textSecondary.withAlpha(170),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  static IconData _iconFor(SongSortOrder order) {
    return switch (order) {
      SongSortOrder.title => Icons.sort_by_alpha_rounded,
      SongSortOrder.artist => Icons.person_outline_rounded,
      SongSortOrder.mostUsed => Icons.local_fire_department_rounded,
      SongSortOrder.lastSung => Icons.history_rounded,
    };
  }
}

class _SortOptionRow extends StatelessWidget {
  final SongSortOrder order;
  final IconData icon;
  final bool isSelected;
  final bool isHighlighted;
  final VoidCallback onHover;
  final VoidCallback onTap;

  const _SortOptionRow({
    required this.order,
    required this.icon,
    required this.isSelected,
    required this.isHighlighted,
    required this.onHover,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final foreground = isSelected ? colors.goldPrimary : colors.foreground;

    return Semantics(
      button: true,
      selected: isSelected,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => onHover(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            height: 36,
            margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: isHighlighted
                  ? colors.goldPrimary.withAlpha(16)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 15,
                  color: isSelected
                      ? colors.goldPrimary
                      : colors.textSecondary.withAlpha(190),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    order.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OutfitStyle.get(
                      fontSize: 12,
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: foreground,
                    ),
                  ),
                ),
                if (isSelected)
                  Icon(
                    Icons.check_rounded,
                    size: 15,
                    color: colors.goldPrimary,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
