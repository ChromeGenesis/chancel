import 'dart:async';
import 'package:flutter/material.dart';
import '../shared/text_style_cache.dart';

import '../../services/theme_service.dart';
import 'glass_input.dart';

/// A reusable frosted-glass search field with debounce, clear button, and
/// optional loading indicator suffix.
///
/// Replaces the three copy-pasted `TextField + glassInputDecoration + suffix`
/// blocks in `songs_view.dart`, `scriptures_view.dart`, and
/// `media_alerts_deck.dart`.
///
/// Usage:
/// ```dart
/// GlassSearchField(
///   controller: _searchController,
///   hintText: 'Search songs & hymns...',
///   onChanged: _onSearchChanged,
/// )
/// ```
class GlassSearchField extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;
  final FocusNode? focusNode;

  /// When true, shows a `CircularProgressIndicator` in the suffix slot instead
  /// of the clear button. Useful for async search (e.g. scriptures view).
  final bool isLoading;

  /// Extra text style overrides.
  final double fontSize;

  const GlassSearchField({
    super.key,
    required this.controller,
    required this.hintText,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.isLoading = false,
    this.fontSize = 13.0,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    Widget? suffix;
    if (isLoading) {
      suffix = Padding(
        padding: const EdgeInsets.all(12),
        child: SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2, color: colors.primary),
        ),
      );
    } else if (controller.text.isNotEmpty) {
      suffix = IconButton(
        icon: const Icon(Icons.close, size: 15),
        color: colors.textMuted,
        splashRadius: 14,
        onPressed: () {
          controller.clear();
          onChanged?.call('');
        },
      );
    }

    return TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      onSubmitted: onSubmitted != null ? (_) => onSubmitted!() : null,
      style: OutfitStyle.get(fontSize: fontSize, color: colors.foreground),
      decoration: glassInputDecoration(
        context: context,
        hintText: hintText,
        prefixIcon: Icon(Icons.search, size: 17, color: colors.primary),
        suffixIcon: suffix,
      ),
    );
  }
}

/// A debounced variant of [GlassSearchField] that handles the
/// `Timer`-debounce lifecycle internally.
///
/// Callers pass [onDebouncedChanged] and optionally [debounceMs].
/// The internal timer is cancelled on dispose — no extra work needed
/// in the parent state.
class DebouncedSearchField extends StatefulWidget {
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onDebouncedChanged;
  final VoidCallback? onSubmitted;
  final FocusNode? focusNode;
  final bool isLoading;
  final int debounceMs;
  final double fontSize;

  const DebouncedSearchField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.onDebouncedChanged,
    this.onSubmitted,
    this.focusNode,
    this.isLoading = false,
    this.debounceMs = 200,
    this.fontSize = 13.0,
  });

  @override
  State<DebouncedSearchField> createState() => _DebouncedSearchFieldState();
}

class _DebouncedSearchFieldState extends State<DebouncedSearchField> {
  Timer? _timer;

  void _onChanged(String value) {
    _timer?.cancel();
    if (value.trim().isEmpty) {
      if (mounted) widget.onDebouncedChanged(value);
    } else {
      _timer = Timer(Duration(milliseconds: widget.debounceMs), () {
        if (mounted) widget.onDebouncedChanged(value);
      });
    }
    // Trigger rebuild so the clear button shows/hides immediately.
    setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GlassSearchField(
      controller: widget.controller,
      focusNode: widget.focusNode,
      hintText: widget.hintText,
      onChanged: _onChanged,
      onSubmitted: widget.onSubmitted,
      isLoading: widget.isLoading,
      fontSize: widget.fontSize,
    );
  }
}
