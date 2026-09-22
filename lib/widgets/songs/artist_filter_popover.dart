import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/artist_directory.dart';
import '../../services/theme_service.dart';
import '../shared/text_style_cache.dart';

/// Which facet the popover is editing. Same glass component serves both —
/// the UX contract (multi-select, live apply, keyboard) is identical.
enum FilterPopoverMode {
  artist('Filter artists...', 'Dismiss Artist Filter'),
  language('Filter languages...', 'Dismiss Language Filter');

  final String searchHint;
  final String barrierLabel;
  const FilterPopoverMode(this.searchHint, this.barrierLabel);
}

/// Glassmorphic multi-select artist/language filter popover.
///
/// UX contract (see artist-filter plan):
/// - Anchored below [anchorOffset] (the funnel icon's global position).
/// - Own search box narrows the list live (diacritic-insensitive).
/// - Toggling an entry calls [onToggle] immediately — the list behind the
///   popover filters while the popover stays open for multi-picking.
/// - Keyboard: Up/Down move, Space/Enter toggle, Esc closes.
/// - "Clear all" appears only when at least one entry is selected.
Future<void> showArtistFilterPopover(
  BuildContext context, {
  required List<ArtistEntry> artists,
  required Set<String> selectedKeys,
  required ValueChanged<String> onToggle,
  required VoidCallback onClearAll,
  required Offset anchorOffset,
  FilterPopoverMode mode = FilterPopoverMode.artist,
}) {
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: mode.barrierLabel,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (ctx, animation, secondaryAnimation) {
      return _ArtistFilterPopover(
        artists: artists,
        selectedKeys: selectedKeys,
        onToggle: onToggle,
        onClearAll: onClearAll,
        anchorOffset: anchorOffset,
        animation: animation,
        mode: mode,
      );
    },
  );
}

class _ArtistFilterPopover extends StatefulWidget {
  final List<ArtistEntry> artists;
  final Set<String> selectedKeys;
  final ValueChanged<String> onToggle;
  final VoidCallback onClearAll;
  final Offset anchorOffset;
  final Animation<double> animation;
  final FilterPopoverMode mode;

  const _ArtistFilterPopover({
    required this.artists,
    required this.selectedKeys,
    required this.onToggle,
    required this.onClearAll,
    required this.anchorOffset,
    required this.animation,
    this.mode = FilterPopoverMode.artist,
  });

  @override
  State<_ArtistFilterPopover> createState() => _ArtistFilterPopoverState();
}

class _ArtistFilterPopoverState extends State<_ArtistFilterPopover> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final ScrollController _listController = ScrollController();
  int _highlightedIndex = 0;
  List<ArtistEntry> _visible = const [];

  @override
  void initState() {
    super.initState();
    _recompute();
    _searchController.addListener(_recompute);
  }

  void _recompute() {
    final q = ArtistDirectory.foldArtist(_searchController.text);
    setState(() {
      _visible = q.isEmpty
          ? widget.artists
          : widget.artists
                .where((a) => a.matchKey.contains(q))
                .toList(growable: false);
      if (_highlightedIndex >= _visible.length) {
        _highlightedIndex = _visible.isEmpty ? 0 : _visible.length - 1;
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    _listController.dispose();
    super.dispose();
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }
    if (_visible.isEmpty) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() => _highlightedIndex = math.min(
            _highlightedIndex + 1,
            _visible.length - 1,
          ));
      _scrollToHighlighted();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      setState(() => _highlightedIndex = math.max(_highlightedIndex - 1, 0));
      _scrollToHighlighted();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.enter) {
      widget.onToggle(_visible[_highlightedIndex].matchKey);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _scrollToHighlighted() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_listController.hasClients) return;
      const tileExtent = 34.0;
      final targetTop = _highlightedIndex * tileExtent;
      final targetBottom = targetTop + tileExtent;
      final current = _listController.offset;
      final extent = _listController.position.viewportDimension;
      if (targetTop < current) {
        _listController.jumpTo(targetTop);
      } else if (targetBottom > current + extent) {
        _listController.jumpTo(targetBottom - extent);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final screenSize = MediaQuery.of(context).size;

    const width = 250.0;
    const searchHeight = 44.0;
    const footerHeight = 40.0;
    final listHeight = math.min(_visible.length * 34.0 + 8, 320.0);
    final height = searchHeight + listHeight + footerHeight;

    double left = widget.anchorOffset.dx - width + 34;
    double top = widget.anchorOffset.dy + 40;
    if (left < 12) left = 12;
    if (left + width > screenSize.width - 12) {
      left = screenSize.width - width - 12;
    }
    if (top + height > screenSize.height - 12) {
      top = math.max(12.0, screenSize.height - height - 12);
    }

    // Glass aesthetic (matches GlassCard/GlassModalShell): translucent
    // surface fill, hairline glass border, ambient shadow. No opaque panel.
    final bgColor = colors.surfaceGlass;

    return Stack(
      children: [
        Positioned(
          left: left,
          top: top,
          child: FadeTransition(
            opacity: widget.animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.96, end: 1.0).animate(
                CurvedAnimation(parent: widget.animation, curve: Curves.easeOutCubic),
              ),
              child: Material(
                color: Colors.transparent,
                child: Container(
                  width: width,
                  height: height,
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.borderGlass, width: 1),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(isDark ? 150 : 40),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      // Artist search box
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
                        child: Focus(
                          onKeyEvent: (_, event) => _handleKey(_searchFocus, event),
                          child: TextField(
                            controller: _searchController,
                            focusNode: _searchFocus,
                            autofocus: true,
                            style: OutfitStyle.get(
                              fontSize: 12,
                              color: colors.foreground,
                            ),
                            decoration: InputDecoration(
                              isDense: true,
                              hintText: widget.mode.searchHint,
                              hintStyle: OutfitStyle.get(
                                fontSize: 12,
                                color: colors.textSecondary.withAlpha(180),
                              ),
                              prefixIcon: Icon(
                                Icons.search_rounded,
                                size: 15,
                                color: colors.textSecondary,
                              ),
                              prefixIconConstraints: const BoxConstraints(
                                minWidth: 32,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              filled: true,
                              fillColor: colors.inputBackground,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(
                                  color: colors.inputBorder,
                                  width: 1,
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(
                                  color: colors.inputBorder,
                                  width: 1,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(
                                  color: colors.goldPrimary,
                                  width: 1.4,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Artist list
                      SizedBox(
                        height: listHeight,
                        child: _visible.isEmpty
                            ? Center(
                                child: Text(
                                  'No artists match',
                                  style: OutfitStyle.get(
                                    fontSize: 11,
                                    color: colors.textSecondary,
                                  ),
                                ),
                              )
                            : ShaderMask(
                                // Fade list edges under the panel rounding,
                                // matching the settings-column affordance.
                                shaderCallback: (bounds) => const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.transparent,
                                    Colors.white,
                                    Colors.white,
                                    Colors.transparent,
                                  ],
                                  stops: [0, 0.04, 0.94, 1],
                                ).createShader(bounds),
                                blendMode: BlendMode.dstIn,
                                child: ListView.builder(
                                controller: _listController,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
                                itemCount: _visible.length,
                                itemExtent: 34,
                                itemBuilder: (ctx, idx) {
                                  final artist = _visible[idx];
                                  final isSelected = widget.selectedKeys
                                      .contains(artist.matchKey);
                                  final isHighlighted = idx == _highlightedIndex;
                                  return InkWell(
                                    borderRadius: BorderRadius.circular(6),
                                    onTap: () => widget.onToggle(artist.matchKey),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isHighlighted
                                            ? colors.goldPrimary.withAlpha(24)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            isSelected
                                                ? Icons.check_box_rounded
                                                : Icons.check_box_outline_blank_rounded,
                                            size: 15,
                                            color: isSelected
                                                ? colors.goldPrimary
                                                : colors.textSecondary
                                                      .withAlpha(140),
                                          ),
                                          const SizedBox(width: 7),
                                          Expanded(
                                            child: Text(
                                              artist.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: OutfitStyle.get(
                                                fontSize: 12,
                                                fontWeight: isSelected
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                                color: isSelected
                                                    ? colors.goldPrimary
                                                    : colors.foreground,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            '${artist.songCount}',
                                            style: OutfitStyle.get(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              color: colors.textSecondary
                                                  .withAlpha(150),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                                ),
                              ),
                      ),
                      // Footer: Clear all
                      Container(
                        height: footerHeight - 4,
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(
                              color: colors.borderSubtle.withAlpha(90),
                              width: 1,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            if (widget.selectedKeys.isNotEmpty)
                              TextButton(
                                onPressed: () {
                                  widget.onClearAll();
                                },
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                ),
                                child: Text(
                                  'Clear all',
                                  style: OutfitStyle.get(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: colors.roseDanger,
                                  ),
                                ),
                              ),
                            const Spacer(),
                            Padding(
                              padding: const EdgeInsets.only(right: 12),
                              child: Text(
                                '${widget.selectedKeys.length} selected',
                                style: OutfitStyle.get(
                                  fontSize: 10.5,
                                  color: colors.textSecondary.withAlpha(170),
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
            ),
          ),
        ),
      ],
    );
  }
}
