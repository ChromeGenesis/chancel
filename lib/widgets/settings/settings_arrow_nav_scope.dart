import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Wraps one interactive settings row so the modal's arrow-key scope can
/// focus and activate it. ↑/↓ move between rows, ←/→ activate the focused
/// row (cycle a segmented control, open a dropdown, flip a switch).
///
/// A simpler alternative — Flutter's `FocusTraversalGroup` directional
/// traversal — walks every focusable including TextFields, which fights
/// normal text editing. This registry keeps arrow semantics intentional:
/// value controls cycle, text fields behave like text fields.
class ArrowNavigableRow extends StatefulWidget {
  /// Cycles the wrapped control's value one step, if supported.
  /// Pass null for rows that only support focus movement (text fields).
  final VoidCallback? onActivate;

  /// Builds the row contents; receives the current focus state so the
  /// visuals can highlight while arrow-focused.
  final Widget Function(BuildContext context, bool focused) builder;

  const ArrowNavigableRow({super.key, this.onActivate, required this.builder});

  @override
  State<ArrowNavigableRow> createState() => _ArrowNavigableRowState();
}

class _ArrowNavigableRowState extends State<ArrowNavigableRow> {
  _SettingsArrowNavScopeState? _scope;

  // Named activateRow (not activate) — State.activate is a lifecycle method.
  void activateRow() {
    // Activate = cycle the control's value. Focus stays on this row: a
    // segmented control just changes a value in place; a dropdown opens its
    // overlay (which grabs its own key handling) and returns focus on close.
    widget.onActivate?.call();
  }

  /// Triggers a rebuild of just this row so its focus visuals refresh even
  /// when the modal parent's onChanged rebuild doesn't reach it.
  void markNeedsRowRebuild() => setState(() {});

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final newScope = SettingsArrowNavScope._maybeOf(context);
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
    final focused = _scope?.isFocused(this) ?? false;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: focused
              ? Theme.of(context).colorScheme.primary.withAlpha(140)
              : Colors.transparent,
          width: 1.2,
        ),
      ),
      child: widget.builder(context, focused),
    );
  }
}

/// Provides arrow-key navigation over every [ArrowNavigableRow] beneath it.
/// ↑/↓ move row focus; ←/→ activate the focused row. Rows register in tree
/// order during [didChangeDependencies] — the same order they appear on
/// screen, so navigation tracks the visual layout including both columns
/// of the settings modal (left column rows before right column rows).
class SettingsArrowNavScope extends StatefulWidget {
  final Widget child;

  /// Called after focus moves or a row activates so the parent rebuilds
  /// and the focused row's visuals refresh.
  final VoidCallback onChanged;

  const SettingsArrowNavScope({
    super.key,
    required this.child,
    required this.onChanged,
  });

  static _SettingsArrowNavScopeState? _maybeOf(BuildContext context) {
    _SettingsArrowNavScopeState? scope;
    context.visitAncestorElements((el) {
      if (el is StatefulElement && el.state is _SettingsArrowNavScopeState) {
        scope = el.state as _SettingsArrowNavScopeState;
        return false;
      }
      return true;
    });
    return scope;
  }

  @override
  State<SettingsArrowNavScope> createState() => _SettingsArrowNavScopeState();
}

class _SettingsArrowNavScopeState extends State<SettingsArrowNavScope> {
  // Rows in registration order = visual order. Each row registers once per
  // mount and unregisters on dispose, so the list tracks the live tree.
  final List<_ArrowNavigableRowState> _rows = [];
  int _focusedIndex = 0;

  void register(_ArrowNavigableRowState row) {
    _rows.add(row);
  }

  void unregister(_ArrowNavigableRowState row) {
    final idx = _rows.indexOf(row);
    if (idx != -1) {
      _rows.removeAt(idx);
      if (_focusedIndex >= _rows.length) {
        _focusedIndex = _rows.isEmpty ? 0 : _rows.length - 1;
      }
    }
  }

  bool isFocused(_ArrowNavigableRowState row) =>
      _rows.isNotEmpty && _rows[_focusedIndex] == row;

  void _move(int delta) {
    if (_rows.isEmpty) return;
    _focusedIndex = (_focusedIndex + delta + _rows.length) % _rows.length;
    widget.onChanged();
    // Focus visuals live in the rows, which render under this scope. The
    // modal parent rebuilds via onChanged, but rows may not all depend on
    // that chain (scrolled-out sections can be pruned by the builder), so
    // repaint the rows directly to guarantee the highlight updates.
    for (final row in _rows) {
      if (row.mounted) row.markNeedsRowRebuild();
    }
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        _move(1);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowUp:
        _move(-1);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowLeft:
      case LogicalKeyboardKey.arrowRight:
        if (_rows.isEmpty) return KeyEventResult.ignored;
        _rows[_focusedIndex].activateRow();
        widget.onChanged();
        return KeyEventResult.handled;
      default:
        return KeyEventResult.ignored;
    }
  }

  @override
  Widget build(BuildContext context) {
    // autofocus pulls focus into the modal so arrow keys reach it even when
    // no field inside has been clicked yet.
    return Focus(autofocus: true, onKeyEvent: _handleKey, child: widget.child);
  }
}
