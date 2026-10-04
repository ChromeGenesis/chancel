import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/artist_directory.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';

/// Which facet the popover is editing. Both facet datasets are supplied up
/// front; the user switches tabs inside the popover (see [_FacetTabs]) — no
/// hidden shortcuts required.
enum FilterPopoverMode { artist, language }

/// Data + callbacks for one facet (artist or language).
class FilterFacet {
  final List<ArtistEntry> entries;
  final Set<String> selectedKeys;
  final ValueChanged<String> onToggle;
  final VoidCallback onClearAll;

  const FilterFacet({
    required this.entries,
    required this.selectedKeys,
    required this.onToggle,
    required this.onClearAll,
  });
}

/// Glassmorphic multi-select filter popover with Artists/Languages tabs.
///
/// UX contract:
/// - Anchored to the RIGHT of [anchorOffset] (the funnel icon) so it never
///   covers the main search field or the song tiles.
/// - No-blur glass per the app-wide rule: solid `colors.surface` fill +
///   hairline border + shadow (same recipe as GlassModalShell).
/// - Facet tabs at the top switch between Artists and Languages — the
///   discoverable path; the Ctrl+Y/Ctrl+G shortcuts remain as accelerators.
/// - Toggling applies immediately behind the open popover (multi-picking).
/// - Keyboard: Up/Down move, Enter toggles the highlighted row, Tab
///   switches facet, Esc closes. Space is left to the search field so
///   multi-word queries ("kirk franklin") type normally.
Future<void> showArtistFilterPopover(
  BuildContext context, {
  required FilterFacet artistFacet,
  required FilterFacet languageFacet,
  required FilterPopoverMode initialMode,
  required Offset anchorOffset,
}) {
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss Filter Popover',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (ctx, animation, secondaryAnimation) {
      return _FilterPopover(
        artistFacet: artistFacet,
        languageFacet: languageFacet,
        initialMode: initialMode,
        anchorOffset: anchorOffset,
        animation: animation,
      );
    },
  );
}

class _FilterPopover extends StatefulWidget {
  final FilterFacet artistFacet;
  final FilterFacet languageFacet;
  final FilterPopoverMode initialMode;
  final Offset anchorOffset;
  final Animation<double> animation;

  const _FilterPopover({
    required this.artistFacet,
    required this.languageFacet,
    required this.initialMode,
    required this.anchorOffset,
    required this.animation,
  });

  @override
  State<_FilterPopover> createState() => _FilterPopoverState();
}

class _FilterPopoverState extends State<_FilterPopover> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final ScrollController _listController = ScrollController();
  late FilterPopoverMode _mode = widget.initialMode;
  int _highlightedIndex = 0;
  List<ArtistEntry> _visible = const [];

  FilterFacet get _facet => _mode == FilterPopoverMode.artist
      ? widget.artistFacet
      : widget.languageFacet;

  @override
  void initState() {
    super.initState();
    _recompute();
    _searchController.addListener(_recompute);
  }

  void _recompute() => setState(_applyFilter);

  /// Recomputes the visible rows from the search text; must run inside
  /// `setState`. Empty query short-circuits to the full (already sorted)
  /// directory with no per-keystroke allocation.
  void _applyFilter() {
    final q = ArtistDirectory.foldArtist(_searchController.text);
    _visible = q.isEmpty
        ? _facet.entries
        : _facet.entries
              .where((a) => a.matchKey.contains(q))
              .toList(growable: false);
    if (_highlightedIndex >= _visible.length) {
      _highlightedIndex = _visible.isEmpty ? 0 : _visible.length - 1;
    }
  }

  void _switchMode(FilterPopoverMode mode) {
    if (mode == _mode) return;
    // Single setState: [_applyFilter] reads [_mode] through [_facet], so
    // running it inside the same closure avoids a second rebuild pass.
    setState(() {
      _mode = mode;
      _highlightedIndex = 0;
      _applyFilter();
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
    // Tab flips facet — the keyboard mirror of the visible tabs.
    if (key == LogicalKeyboardKey.tab) {
      _switchMode(
        _mode == FilterPopoverMode.artist
            ? FilterPopoverMode.language
            : FilterPopoverMode.artist,
      );
      return KeyEventResult.handled;
    }
    // Enter toggles the highlighted row. Space is deliberately NOT handled
    // here: this handler wraps the autofocused search field, so consuming
    // Space would make multi-word queries impossible to type.
    if (key == LogicalKeyboardKey.enter) {
      if (_visible.isNotEmpty) {
        _facet.onToggle(_visible[_highlightedIndex].matchKey);
      }
      return KeyEventResult.handled;
    }
    if (_visible.isEmpty) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(
        () => _highlightedIndex = math.min(
          _highlightedIndex + 1,
          _visible.length - 1,
        ),
      );
      _scrollToHighlighted();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      setState(() => _highlightedIndex = math.max(_highlightedIndex - 1, 0));
      _scrollToHighlighted();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _scrollToHighlighted() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_listController.hasClients) return;
      const tileExtent = 36.0;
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
    const width = 300.0;
    const maxHeight = 440.0;

    // Open BELOW the anchor (funnel icon), nudged right so the panel never
    // covers the main search field or the funnel button itself.
    double left = widget.anchorOffset.dx + 44;
    double top = widget.anchorOffset.dy + 42;
    if (left + width > screenSize.width - 12) {
      left = screenSize.width - width - 12;
    }
    if (left < 12) left = 12;
    if (top + maxHeight > screenSize.height - 12) {
      top = math.max(12.0, screenSize.height - maxHeight - 12);
    }

    return Stack(
      children: [
        Positioned(
          left: left,
          top: top,
          child: FadeTransition(
            opacity: widget.animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.96, end: 1.0).animate(
                CurvedAnimation(
                  parent: widget.animation,
                  curve: Curves.easeOutCubic,
                ),
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: Container(
                  width: width,
                  constraints: const BoxConstraints(maxHeight: maxHeight),
                  decoration: BoxDecoration(
                    // No-blur glass: fully opaque surface fill (a popover
                    // over scrolling tiles must not let content bleed
                    // through) + hairline glass border + shadow, per the
                    // app-wide zero-blur rule.
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: colors.borderGlass, width: 1),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(isDark ? 150 : 60),
                        blurRadius: 28,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      _FacetTabs(
                        mode: _mode,
                        onSwitch: _switchMode,
                        artistCount: widget.artistFacet.selectedKeys.length,
                        languageCount: widget.languageFacet.selectedKeys.length,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
                        child: Focus(
                          onKeyEvent: (_, event) =>
                              _handleKey(_searchFocus, event),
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
                              hintText: _mode == FilterPopoverMode.artist
                                  ? 'Filter artists...'
                                  : 'Filter languages...',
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
                      Expanded(
                        child: _visible.isEmpty
                            ? Center(
                                child: Text(
                                  'No matches',
                                  style: OutfitStyle.get(
                                    fontSize: 11,
                                    color: colors.textSecondary,
                                  ),
                                ),
                              )
                            : ShaderMask(
                                shaderCallback: (bounds) =>
                                    const LinearGradient(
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
                                  itemExtent: 36,
                                  itemBuilder: (ctx, idx) {
                                    final entry = _visible[idx];
                                    final isSelected = _facet.selectedKeys
                                        .contains(entry.matchKey);
                                    final isHighlighted =
                                        idx == _highlightedIndex;
                                    return InkWell(
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: () =>
                                          _facet.onToggle(entry.matchKey),
                                      child: Container(
                                        margin: const EdgeInsets.symmetric(
                                          vertical: 1,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isHighlighted
                                              ? colors.goldPrimary.withAlpha(18)
                                              : Colors.transparent,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            AnimatedSwitcher(
                                              duration: const Duration(
                                                milliseconds: 120,
                                              ),
                                              child: Icon(
                                                isSelected
                                                    ? Icons.check_box_rounded
                                                    : Icons
                                                          .check_box_outline_blank_rounded,
                                                key: ValueKey(isSelected),
                                                size: 16,
                                                color: isSelected
                                                    ? colors.goldPrimary
                                                    : colors.textSecondary
                                                          .withAlpha(120),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                entry.name,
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
                                              '${entry.songCount}',
                                              style: OutfitStyle.get(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w600,
                                                color: colors.textSecondary
                                                    .withAlpha(
                                                      isSelected ? 200 : 120,
                                                    ),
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
                      Container(
                        height: 36,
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
                            if (_facet.selectedKeys.isNotEmpty)
                              TextButton(
                                onPressed: _facet.onClearAll,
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
                                '${_facet.selectedKeys.length} selected',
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

/// Artists / Languages tab strip at the top of the popover. Each tab shows
/// a small badge with its active-selection count so open facets are visible
/// at a glance from the other tab.
class _FacetTabs extends StatelessWidget {
  final FilterPopoverMode mode;
  final ValueChanged<FilterPopoverMode> onSwitch;
  final int artistCount;
  final int languageCount;

  const _FacetTabs({
    required this.mode,
    required this.onSwitch,
    required this.artistCount,
    required this.languageCount,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    // Segment content for the shared GlassSegmentedControl (AGENTS.md §6:
    // segmented pills go through the shared widget, never a hand-rolled
    // copy). The selected segment is a solid gold pill, so foreground
    // colors are set explicitly (the control only themes via
    // IconTheme/DefaultTextStyle). The badge flips to a dark-on-gold
    // treatment when its segment is selected.
    Widget tab(FilterPopoverMode m, String label, IconData icon, int count) {
      final active = mode == m;
      final fg = active ? colors.scaffoldBackground : colors.textSecondary;
      return Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: 12,
            color: active ? fg : colors.textSecondary.withAlpha(170),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: OutfitStyle.get(
              fontSize: 11.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: fg,
            ),
          ),
          if (count > 0) ...[
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 0.5),
              decoration: BoxDecoration(
                color: active
                    ? colors.scaffoldBackground.withAlpha(70)
                    : colors.textSecondary.withAlpha(35),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                '$count',
                style: OutfitStyle.get(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  color: fg,
                ),
              ),
            ),
          ],
        ],
      );
    }

    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: colors.borderSubtle.withAlpha(70)),
        ),
      ),
      child: Center(
        child: GlassSegmentedControl<FilterPopoverMode>(
          selectedValue: mode,
          onValueChanged: onSwitch,
          children: {
            FilterPopoverMode.artist: tab(
              FilterPopoverMode.artist,
              'Artists',
              Icons.person_outline_rounded,
              artistCount,
            ),
            FilterPopoverMode.language: tab(
              FilterPopoverMode.language,
              'Languages',
              Icons.translate_rounded,
              languageCount,
            ),
          },
        ),
      ),
    );
  }
}
