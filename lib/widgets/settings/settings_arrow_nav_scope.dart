import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../glass/glass_select.dart';

/// Wraps one interactive settings row so the modal's arrow-key scope can
/// focus and activate it. ↑/↓ move between rows, ←/→ activate the focused
/// row (cycle a segmented control, open a dropdown, flip a switch).
///
/// A simpler alternative — Flutter's `FocusTraversalGroup` directional
/// traversal — walks every focusable including TextFields, which fights
/// normal text editing. This registry keeps arrow semantics intentional:
/// value controls cycle, text fields behave like text fields.
class ArrowNavigableRow extends StatefulWidget {
  /// Cycles the wrapped control's value one step, if supported. Ignored by
  /// the direction (callers that care about ← vs → should use
  /// [onActivateDirectional] instead). Pass null for rows that only support
  /// focus movement (text fields).
  final VoidCallback? onActivate;

  /// Direction-aware variant of [onActivate]: `forward` is true for → and
  /// false for ←. Use it when the value has a real order (sliders, lists).
  /// When set, it takes precedence over [onActivate].
  final void Function(bool forward)? onActivateDirectional;

  /// Builds the row contents; receives the current focus state so the
  /// visuals can highlight while arrow-focused.
  final Widget Function(BuildContext context, bool focused) builder;

  const ArrowNavigableRow({
    super.key,
    this.onActivate,
    this.onActivateDirectional,
    required this.builder,
  });

  @override
  State<ArrowNavigableRow> createState() => _ArrowNavigableRowState();
}

class _ArrowNavigableRowState extends State<ArrowNavigableRow>
    implements _ArrowNavRow {
  _SettingsArrowNavScopeState? _scope;
  bool _focused = false;

  // ── _ArrowNavRow ──────────────────────────────────────────────────────
  // The scope drives these directly, so focus visuals stay correct even
  // when the modal parent's rebuild chain doesn't reach this row.

  @override
  void showFocus() {
    // The scope defers some of these moves to a post-frame callback (see
    // unregister), and a row can be disposed before that frame lands.
    if (!mounted || _focused) return;
    setState(() => _focused = true);
  }

  @override
  void hideFocus() {
    if (!mounted || !_focused) return;
    setState(() => _focused = false);
  }

  @override
  void ensureVisible() {
    if (!mounted) return;
    // Keep the highlighted row on screen when its section is scrolled away
    // (e.g. the correction fields at the bottom of the right column).
    Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOutCubic,
      alignment: 0.2,
    );
  }

  @override
  void activateValue({required bool forward}) {
    // Named activateValue — `activate` collides with the State lifecycle
    // method, which also made it a @mustCallSuper override.
    final directional = widget.onActivateDirectional;
    if (directional != null) {
      directional(forward);
      return;
    }
    widget.onActivate?.call();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final newScope = context
        .findAncestorStateOfType<_SettingsArrowNavScopeState>();
    if (newScope != _scope) {
      _scope?.unregister(this);
      _scope = newScope;
      _scope?.register(this);
    }
  }

  @override
  void dispose() {
    _scope?.unregister(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: _focused
              ? Theme.of(context).colorScheme.primary.withAlpha(140)
              : Colors.transparent,
          width: 1.2,
        ),
      ),
      child: widget.builder(context, _focused),
    );
  }
}

/// Interface the [SettingsArrowNavScope] uses to drive one registered row.
/// Implemented by [_ArrowNavigableRowState]; keeps the scope's registry
/// type-safe instead of storing raw `State` objects.
abstract class _ArrowNavRow {
  void showFocus();
  void hideFocus();
  void ensureVisible();
  void activateValue({required bool forward});
}

/// Provides arrow-key navigation over every [ArrowNavigableRow] beneath it.
/// ↑/↓ move row focus; ←/→ activate the focused row. Rows register in tree
/// order during [didChangeDependencies] — the same order they appear on
/// screen, so navigation tracks the visual layout including both columns
/// of the settings modal (left column rows before right column rows).
///
/// Key handling runs through a [HardwareKeyboard] handler scoped to this
/// widget's lifetime (registered in initState, removed in dispose), so it
/// only ever intercepts keys while the settings modal is open — never
/// while another workspace has focus.
class SettingsArrowNavScope extends StatefulWidget {
  final Widget child;

  /// Called after focus moves or a row activates, for parents that render
  /// something derived from the focus state. Rows repaint themselves, so
  /// this is optional — a whole-modal setState per keypress is not needed.
  final VoidCallback? onChanged;

  const SettingsArrowNavScope({super.key, required this.child, this.onChanged});

  @override
  State<SettingsArrowNavScope> createState() => _SettingsArrowNavScopeState();
}

class _SettingsArrowNavScopeState extends State<SettingsArrowNavScope> {
  // Rows in registration order = visual order. Each row registers once per
  // mount and unregisters on dispose, and the focus is tracked by row
  // identity (not index), so a list mutation mid-session — the correction
  // section toggling fields in/out — can never point the highlight at the
  // wrong row.
  final List<_ArrowNavRow> _rows = [];
  _ArrowNavRow? _focusedRow;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKey);
    super.dispose();
  }

  void register(_ArrowNavRow row) {
    _rows.add(row);
    // The first row to mount (tree order) becomes the initial focus, so the
    // modal opens with row 0 highlighted — the visible "arrows work here"
    // affordance.
    _focusedRow ??= row;
    if (identical(_focusedRow, row)) row.showFocus();
  }

  void unregister(_ArrowNavRow row) {
    final idx = _rows.indexOf(row);
    if (idx == -1) return;
    _rows.removeAt(idx);
    if (!identical(_focusedRow, row)) return;
    // Step the highlight to the neighbor that took this row's place so
    // removing a row never leaves a dangling focus or a dead highlight.
    _focusedRow = _rows.isEmpty
        ? null
        : _rows[idx.clamp(0, _rows.length - 1)];
    final next = _focusedRow;
    if (next == null) return;
    // Deferred on purpose: unregister runs from dispose(), i.e. while the
    // framework has the widget tree locked and no other element may be marked
    // dirty. Moving a highlight is purely visual, so doing it on the next
    // frame is identical to the operator and legal for the tree. Without this
    // the assertion fires the moment a pane is swapped — every arrow row in
    // the outgoing pane is disposed in the same frame (the settings rail
    // switching panes, or a search query replacing the panes with results).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_rows.contains(next)) return;
      next.showFocus();
    });
  }

  void _setFocused(_ArrowNavRow row) {
    if (identical(row, _focusedRow)) return;
    final old = _focusedRow;
    _focusedRow = row;
    old?.hideFocus();
    row.showFocus();
    row.ensureVisible();
    widget.onChanged?.call();
  }

  void _move(int delta) {
    if (_rows.isEmpty) return;
    final current = _rows.indexOf(_focusedRow!);
    final next =
        ((current == -1 ? 0 : current + delta) % _rows.length + _rows.length) %
        _rows.length;
    _setFocused(_rows[next]);
  }

  void _activate({required bool forward}) {
    _focusedRow?.activateValue(forward: forward);
    widget.onChanged?.call();
  }

  /// True when the primary focus sits inside a text field — arrow keys then
  /// belong to the caret, not to row navigation.
  bool _isEditingText() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText ||
        ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool _handleKey(KeyEvent event) {
    // Nested dialogs/sheets own the keyboard while they are on screen.
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    // Escape inside a focused text field drops text-field focus back onto
    // the row scope. Without this, clicking into the Deepgram API key field
    // trapped keyboard users — arrows went to the caret and no key could
    // return to row navigation without a mouse click.
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        _isEditingText()) {
      FocusManager.instance.primaryFocus?.unfocus();
      return true;
    }

    if (event is! KeyDownEvent) return false;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowUp:
      case LogicalKeyboardKey.arrowDown:
      case LogicalKeyboardKey.arrowLeft:
      case LogicalKeyboardKey.arrowRight:
        break;
      default:
        return false;
    }
    // An open GlassSelect dropdown owns ↑/↓/Enter through its own Focus —
    // don't race it here or its highlight would never move.
    if (GlassSelect.isAnyDropdownOpen) return false;
    // Inside a focused text field, ←/→ (and the caret generally) stay with
    // the text. But ↑/↓ always belong to ROW navigation — pressing ↑/↓ in
    // the API-key field exits the field (unfocus) and steps to the next
    // row, so a keyboard user is never trapped inside a TextField.
    if (_isEditingText()) {
      switch (event.logicalKey) {
        case LogicalKeyboardKey.arrowUp:
          FocusManager.instance.primaryFocus?.unfocus();
          _move(-1);
          return true;
        case LogicalKeyboardKey.arrowDown:
          FocusManager.instance.primaryFocus?.unfocus();
          _move(1);
          return true;
      }
      return false;
    }
    // Key auto-repeat arrives as KeyRepeatEvent, not KeyDownEvent —
    // suppressing it here keeps held-arrow presses from cycling values
    // faster than the handlers can settle (dropdowns open/close, theme
    // switches relayout the modal). One step per physical press.
    if (event is KeyRepeatEvent) return true;

    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        _move(1);
        return true;
      case LogicalKeyboardKey.arrowUp:
        _move(-1);
        return true;
      case LogicalKeyboardKey.arrowRight:
        _activate(forward: true);
        return true;
      case LogicalKeyboardKey.arrowLeft:
        _activate(forward: false);
        return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}
