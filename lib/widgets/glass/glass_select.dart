import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/theme_service.dart';
import '../shared/text_style_cache.dart';

/// Gap between the select field and its dropdown menu.
const double _kMenuGap = 4.0;

/// Custom sleek glass selector dropdown to eliminate standard Material dropdowns.
class GlassSelect<T> extends StatefulWidget {
  // Open-menu count across all GlassSelect instances. The settings modal's
  // arrow-nav scope defers arrow keys to an open dropdown's own Focus via
  // [GlassSelect.isAnyDropdownOpen] so the two key handlers never race.
  static int _openCount = 0;

  /// True while any [GlassSelect] dropdown menu is on screen.
  static bool get isAnyDropdownOpen => _openCount > 0;

  final T value;
  final List<GlassSelectItem<T>> items;
  final ValueChanged<T?> onChanged;

  /// Fired when the open menu's highlight moves, and once on open with the
  /// row the menu starts on.
  ///
  /// This is the *browse* channel: it reports intent without committing, so
  /// a caller can preview the highlighted value locally (e.g. re-render the
  /// scriptures workspace in that translation) while [onChanged] stays the
  /// explicit commit that reaches the projector.
  final ValueChanged<T>? onHighlightChanged;
  final String? label;
  final Widget? prefixIcon;
  final double? menuWidth;
  final double? menuMaxHeight;

  const GlassSelect({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.onHighlightChanged,
    this.label,
    this.prefixIcon,
    this.menuWidth,
    this.menuMaxHeight,
  });

  @override
  State<GlassSelect<T>> createState() => GlassSelectState<T>();
}

class GlassSelectState<T> extends State<GlassSelect<T>> {
  final LayerLink _layerLink = LayerLink();
  final GlobalKey<_GlassSelectDropdownOverlayState<T>> _overlayKey =
      GlobalKey<_GlassSelectDropdownOverlayState<T>>();
  final FocusNode _fieldFocusNode = FocusNode();
  // Focus owner captured when the menu opens, so a dismiss (Escape / outside
  // tap) can hand focus back where it came from. Without this, closing the
  // menu dropped focus on whatever ancestor happened to be focusable, which
  // in the scriptures workspace meant the operator's search box silently lost
  // focus the moment they pressed ↑/↓ to browse translations.
  FocusNode? _focusBeforeOpen;
  OverlayEntry? _overlayEntry;
  // Drives highlight navigation when the dropdown is already open.
  // Signalled by selectNextItem (+1) / selectPrevItem (-1).
  ValueNotifier<int>? _overlayNotifier;

  bool get isOpen => _overlayEntry != null;

  @override
  void dispose() {
    // Dispose order matters: tear the overlay down first and WITHOUT
    // setState — `mounted` is still true while `dispose` runs, so the
    // old `_removeOverlay(); _fieldFocusNode.dispose();` path called
    // setState on an already-defunct element and tripped a framework
    // assertion on every screen teardown that had a menu open.
    _removeOverlay(allowSetState: false);
    _fieldFocusNode.dispose();
    super.dispose();
  }

  /// The value last reported through [onHighlightChanged]. A parent that
  /// previews the browsed row will feed it straight back in as [value], and
  /// that echo must NOT be mistaken for an external change.
  T? _lastPreviewedValue;

  @override
  void didUpdateWidget(GlassSelect<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value == widget.value) return;
    // Preview echo: the owner re-rendered with the row we ourselves just
    // highlighted. Closing here would slam the menu shut on the very first
    // ↑/↓ press — the highlight would move and the menu would vanish in the
    // same frame, so browsing became impossible.
    if (isOpen && _lastPreviewedValue == widget.value) return;
    _removeOverlay();
  }

  void openDropdown({
    int? initialIndex,
    bool selectNext = false,
    bool selectPrev = false,
  }) {
    if (isOpen) {
      if (selectNext) {
        selectNextItem();
      } else if (selectPrev) {
        selectPrevItem();
      }
      return;
    }

    final currentIndex = widget.items.indexWhere(
      (it) => it.value == widget.value,
    );
    int startIndex = initialIndex ?? (currentIndex != -1 ? currentIndex : 0);
    if (selectNext && widget.items.isNotEmpty) {
      startIndex = (startIndex + 1) % widget.items.length;
    } else if (selectPrev && widget.items.isNotEmpty) {
      startIndex = (startIndex - 1 + widget.items.length) % widget.items.length;
    }

    final overlay = Overlay.of(context);
    final renderBox = context.findRenderObject() as RenderBox?;
    if (renderBox == null) return;
    final size = renderBox.size;

    // Fit the menu to the window viewport: flip upward when there is more room
    // above the field than below, and clamp the height so it never renders
    // past the window edge.
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    final overlayHeight = overlayBox?.size.height ?? 0;
    final targetTop = renderBox.localToGlobal(Offset.zero).dy;
    final spaceBelow = overlayHeight - targetTop - size.height - _kMenuGap;
    final spaceAbove = targetTop - _kMenuGap;
    final hasSubtitles = widget.items.any((it) => it.subtitle != null);
    final estimatedItemHeight = hasSubtitles ? 46.0 : 36.0;
    final desiredHeight = math.min(
      widget.menuMaxHeight ?? 280,
      widget.items.isEmpty
          ? 0.0
          : widget.items.length * estimatedItemHeight + 10,
    );
    final openUpward = spaceBelow < desiredHeight && spaceAbove > spaceBelow;
    final available = math.max(120.0, openUpward ? spaceAbove : spaceBelow);
    final effectiveMaxHeight = math.min(widget.menuMaxHeight ?? 280, available);

    _overlayNotifier = ValueNotifier<int>(0);
    // Remember who had focus so a dismiss can hand it back. The overlay's
    // own Focus node takes over once the menu is inserted.
    _focusBeforeOpen = FocusManager.instance.primaryFocus;

    _overlayEntry = OverlayEntry(
      builder: (ctx) => _GlassSelectDropdownOverlay<T>(
        key: _overlayKey,
        layerLink: _layerLink,
        targetSize: size,
        items: widget.items,
        selectedValue: widget.value,
        initialIndex: startIndex,
        customWidth: widget.menuWidth,
        maxHeight: effectiveMaxHeight,
        openUpward: openUpward,
        notifier: _overlayNotifier!,
        onHighlightChanged: (val) {
          _lastPreviewedValue = val;
          widget.onHighlightChanged?.call(val);
        },
        onSelect: (val) {
          _removeOverlay(restoreFocus: false);
          // Keep focus on the select field after committing — otherwise it
          // falls through to whatever focusable ancestor happens to be
          // nearest (e.g. the scriptures search field) and arrows appear to
          // "reset" into that field.
          _fieldFocusNode.requestFocus();
          widget.onChanged(val);
        },
        onDismiss: () => _removeOverlay(restoreFocus: true),
      ),
    );

    GlassSelect._openCount++;
    overlay.insert(_overlayEntry!);
    if (mounted) setState(() {});
  }

  void closeDropdown() {
    _lastPreviewedValue = null;
    _removeOverlay();
  }

  void selectNextItem() {
    _overlayNotifier?.value = (_overlayNotifier?.value ?? 0) + 1;
  }

  void selectPrevItem() {
    _overlayNotifier?.value = (_overlayNotifier?.value ?? 0) - 1;
  }

  /// Advances the open dropdown's highlight by one item WITHOUT wrapping.
  /// Returns false when there is no open menu, or the highlight is already
  /// at the first (backward) / last (forward) item — letting callers chain
  /// the cycle into adjacent controls (e.g. the scripture toolbar steps
  /// Strong's → All/OT/NT → dropdown items → back out).
  bool advanceHighlight({required bool forward}) {
    final overlay = _overlayKey.currentState;
    if (overlay == null) return false;
    return overlay.moveHighlight(forward ? 1 : -1, wrap: false);
  }

  void _removeOverlay({bool allowSetState = true, bool restoreFocus = false}) {
    if (_overlayEntry != null) {
      _overlayEntry?.remove();
      _overlayEntry?.dispose();
      _overlayEntry = null;
      // Clear the preview-echo guard: the menu is gone, so a later value
      // change is a genuine external one again.
      _lastPreviewedValue = null;
      _overlayNotifier?.dispose();
      _overlayNotifier = null;
      if (GlassSelect._openCount > 0) GlassSelect._openCount--;
      if (allowSetState && mounted) setState(() {});
      // Abandoning the browse must leave the operator exactly where they
      // were — still typing in the search box.
      if (restoreFocus) {
        final previous = _focusBeforeOpen;
        _focusBeforeOpen = null;
        if (previous != null && previous.canRequestFocus) {
          previous.requestFocus();
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final selectedItem = widget.items.firstWhere(
      (it) => it.value == widget.value,
      orElse: () => widget.items.first,
    );

    return CompositedTransformTarget(
      link: _layerLink,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.label != null) ...[
            Text(
              widget.label!,
              style: OutfitStyle.get(
                color: colors.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 5),
          ], // Focusable so a committed selection keeps primary focus HERE
          // instead of silently falling back to the nearest focusable
          // ancestor — in the scriptures workspace that ancestor is the
          // search TextField, which then trapped every subsequent arrow key.
          Focus(
            focusNode: _fieldFocusNode,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () {
                  _fieldFocusNode.requestFocus();
                  if (isOpen) {
                    closeDropdown();
                  } else {
                    openDropdown();
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: colors.inputBackground,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isOpen ? colors.goldPrimary : colors.inputBorder,
                      width: 1.0,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.prefixIcon != null) ...[
                              widget.prefixIcon!,
                              const SizedBox(width: 6),
                            ],
                            Flexible(
                              child: Text(
                                selectedItem.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: OutfitStyle.get(
                                  fontSize: 12,
                                  color: colors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        isOpen
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.unfold_more_rounded,
                        size: 16,
                        color: isOpen
                            ? colors.goldPrimary
                            : colors.textSecondary,
                      ),
                    ],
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

class _GlassSelectDropdownOverlay<T> extends StatefulWidget {
  final LayerLink layerLink;
  final Size targetSize;
  final List<GlassSelectItem<T>> items;
  final T selectedValue;
  final int initialIndex;
  final double? customWidth;
  final double maxHeight;
  final bool openUpward;
  final ValueNotifier<int> notifier;
  final ValueChanged<T> onSelect;
  final ValueChanged<T>? onHighlightChanged;
  final VoidCallback onDismiss;

  const _GlassSelectDropdownOverlay({
    super.key,
    required this.layerLink,
    required this.targetSize,
    required this.items,
    required this.selectedValue,
    required this.initialIndex,
    required this.customWidth,
    required this.maxHeight,
    required this.openUpward,
    required this.notifier,
    required this.onSelect,
    required this.onHighlightChanged,
    required this.onDismiss,
  });

  @override
  State<_GlassSelectDropdownOverlay<T>> createState() =>
      _GlassSelectDropdownOverlayState<T>();
}

class _GlassSelectDropdownOverlayState<T>
    extends State<_GlassSelectDropdownOverlay<T>> {
  late int _highlightedIndex;
  // Tracks the last notifier value so we can determine direction on each tick.
  late int _lastNotifierValue;
  final FocusNode _focusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _highlightedIndex = widget.initialIndex.clamp(0, widget.items.length - 1);
    _lastNotifierValue = widget.notifier.value;
    widget.notifier.addListener(_onNotifierChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
        _scrollToIndex(_highlightedIndex, animate: false);
        // Report the row the menu OPENED on. Callers preview this too, so a
        // menu opened directly onto a pre-shifted row (the Ctrl+←/→ toolbar
        // cycle uses openDropdown(selectNext:)) previews that row rather
        // than the stale committed value.
        _emitHighlight();
      }
    });
  }

  /// The value the highlight currently sits on.
  T? get highlightedValue =>
      widget.items.isEmpty ? null : widget.items[_highlightedIndex].value;

  /// Announces the highlighted row to the owner's browse channel.
  void _emitHighlight() {
    final value = highlightedValue;
    if (value != null) widget.onHighlightChanged?.call(value);
  }

  @override
  void dispose() {
    widget.notifier.removeListener(_onNotifierChanged);
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onNotifierChanged() {
    final newValue = widget.notifier.value;
    if (newValue > _lastNotifierValue) {
      _highlightNext();
    } else if (newValue < _lastNotifierValue) {
      _highlightPrev();
    }
    _lastNotifierValue = newValue;
  }

  void _scrollToIndex(int index, {bool animate = true}) {
    if (!_scrollController.hasClients || widget.items.isEmpty) return;
    final hasSubtitles = widget.items.any((it) => it.subtitle != null);
    final itemHeight = hasSubtitles ? 44.0 : 34.0;
    final targetOffset =
        (index * itemHeight) - (widget.maxHeight / 2) + (itemHeight / 2);
    final clampedOffset = targetOffset.clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );

    if (animate) {
      _scrollController.animateTo(
        clampedOffset,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
      );
    } else {
      _scrollController.jumpTo(clampedOffset);
    }
  }

  bool moveHighlight(int delta, {bool wrap = true}) {
    if (widget.items.isEmpty) return false;
    if (!wrap) {
      final next = _highlightedIndex + delta;
      if (next < 0 || next > widget.items.length - 1) return false;
    }
    setState(() {
      _highlightedIndex = (_highlightedIndex + delta) % widget.items.length;
      if (_highlightedIndex < 0) _highlightedIndex += widget.items.length;
    });
    _scrollToIndex(_highlightedIndex);
    // Browsing, not committing: the owner may re-render locally, but the
    // projector stays where it is until Enter / a row tap.
    _emitHighlight();
    return true;
  }

  void _highlightNext() => moveHighlight(1);

  void _highlightPrev() => moveHighlight(-1);

  void _confirmSelection() {
    if (widget.items.isEmpty) {
      widget.onDismiss();
      return;
    }
    final selected = widget.items[_highlightedIndex].value;
    widget.onSelect(selected);
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      _highlightNext();
      return KeyEventResult.handled;
    } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      _highlightPrev();
      return KeyEventResult.handled;
    } else if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      _confirmSelection();
      return KeyEventResult.handled;
    } else if (event.logicalKey == LogicalKeyboardKey.escape) {
      widget.onDismiss();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final hasSubtitles = widget.items.any((it) => it.subtitle != null);
    final fieldWidth = widget.targetSize.width;
    final minW = hasSubtitles ? 210.0 : fieldWidth;
    // Order the clamp limits before clamping. [double.clamp] throws when
    // lowerLimit > upperLimit, and a field wider than 320 px made the raw
    // `minW.clamp(fieldWidth, 320)` throw ArgumentError on every build — so
    // any wide GlassSelect (media sort, theme controls, cue pickers) showed
    // a red error box instead of its menu.
    final lower = math.min(fieldWidth, 320.0);
    final upper = math.max(fieldWidth, 320.0);
    final effectiveWidth = widget.customWidth ?? minW.clamp(lower, upper);

    return Stack(
      children: [
        // Outside dismiss tap catcher
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: widget.onDismiss,
            child: const SizedBox.expand(),
          ),
        ),
        // Dropdown menu anchored to target
        Positioned(
          width: effectiveWidth,
          child: CompositedTransformFollower(
            link: widget.layerLink,
            showWhenUnlinked: false,
            targetAnchor: widget.openUpward
                ? Alignment.topLeft
                : Alignment.bottomLeft,
            followerAnchor: widget.openUpward
                ? Alignment.bottomLeft
                : Alignment.topLeft,
            offset: Offset(0, widget.openUpward ? -_kMenuGap : _kMenuGap),
            child: Focus(
              focusNode: _focusNode,
              onKeyEvent: _handleKeyEvent,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  constraints: BoxConstraints(maxHeight: widget.maxHeight),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.borderGlass, width: 1.0),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(isDark ? 160 : 35),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                      BoxShadow(
                        color: colors.goldGlow.withAlpha(isDark ? 20 : 10),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Scrollbar(
                      controller: _scrollController,
                      child: ListView.builder(
                        controller: _scrollController,
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(
                          vertical: 5,
                          horizontal: 5,
                        ),
                        itemCount: widget.items.length,
                        itemBuilder: (ctx, i) {
                          final item = widget.items[i];
                          final isCurrent = item.value == widget.selectedValue;
                          final isHighlighted = i == _highlightedIndex;

                          return MouseRegion(
                            cursor: SystemMouseCursors.click,
                            onEnter: (_) {
                              if (_highlightedIndex != i) {
                                setState(() => _highlightedIndex = i);
                                _emitHighlight();
                              }
                            },
                            child: GestureDetector(
                              onTap: () => widget.onSelect(item.value),
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 2),
                                padding: EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: item.subtitle != null ? 6 : 7,
                                ),
                                decoration: BoxDecoration(
                                  color: isHighlighted
                                      ? colors.goldPrimary.withAlpha(
                                          isDark ? 36 : 28,
                                        )
                                      : (isCurrent
                                            ? colors.surfaceVariant.withAlpha(
                                                isDark ? 30 : 60,
                                              )
                                            : Colors.transparent),
                                  borderRadius: BorderRadius.circular(8),
                                  border: isHighlighted
                                      ? Border.all(
                                          color: colors.goldPrimary.withAlpha(
                                            isDark ? 90 : 70,
                                          ),
                                          width: 1.0,
                                        )
                                      : Border.all(
                                          color: Colors.transparent,
                                          width: 1.0,
                                        ),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  item.label,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: OutfitStyle.get(
                                                    fontSize: 12.5,
                                                    color: isHighlighted
                                                        ? colors.textGold
                                                        : colors.textPrimary,
                                                    fontWeight:
                                                        (isCurrent ||
                                                            isHighlighted)
                                                        ? FontWeight.w700
                                                        : FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                              if (item.badge != null) ...[
                                                const SizedBox(width: 7),
                                                Builder(
                                                  builder: (context) {
                                                    final isOffline =
                                                        item.badge == 'Offline';
                                                    return Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 5,
                                                            vertical: 1.5,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: isOffline
                                                            ? colors.emeraldLive
                                                                  .withAlpha(
                                                                    isDark
                                                                        ? 35
                                                                        : 25,
                                                                  )
                                                            : colors
                                                                  .borderSubtle,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              4,
                                                            ),
                                                        border: Border.all(
                                                          color: isOffline
                                                              ? colors
                                                                    .emeraldLive
                                                                    .withAlpha(
                                                                      isDark
                                                                          ? 90
                                                                          : 70,
                                                                    )
                                                              : colors
                                                                    .borderGlass,
                                                          width: 0.8,
                                                        ),
                                                      ),
                                                      child: Text(
                                                        item.badge!,
                                                        style: OutfitStyle.get(
                                                          fontSize: 9,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: isOffline
                                                              ? colors
                                                                    .emeraldLive
                                                              : colors
                                                                    .textSecondary,
                                                        ),
                                                      ),
                                                    );
                                                  },
                                                ),
                                              ],
                                            ],
                                          ),
                                          if (item.subtitle != null) ...[
                                            const SizedBox(height: 1.5),
                                            Text(
                                              item.subtitle!,
                                              style: OutfitStyle.get(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w500,
                                                color: isHighlighted
                                                    ? colors.textPrimary
                                                    : colors.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    if (isCurrent)
                                      Icon(
                                        Icons.check_rounded,
                                        size: 16,
                                        color: colors.goldPrimary,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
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
}

class GlassSelectItem<T> {
  final T value;
  final String label;
  final String? subtitle;
  final String? badge;

  const GlassSelectItem({
    required this.value,
    required this.label,
    this.subtitle,
    this.badge,
  });
}
