import 'package:flutter/material.dart';

import '../glass_widgets.dart';

/// How many lyric rows fit on one projected slide, with the picker for it.
///
/// Shared by Settings → Projector & Screens and the monitor's output styling:
/// both write the same [DisplayThemeConfig.slideLines], so offering different
/// counts (or different labels) in the two places is how an operator ends up
/// with a setting they cannot find again.
class LinesPerSlideSelect extends StatelessWidget {
  /// Offered counts, largest text first. 5 is the default — see
  /// [DisplayThemeConfig.slideLines].
  static const List<int> choices = [2, 3, 4, 5, 6];

  /// Human label for a count, e.g. "5 lines (Default)".
  static String labelFor(int lines) => switch (lines) {
    2 => '2 lines (Largest)',
    3 => '3 lines',
    4 => '4 lines',
    5 => '5 lines (Default)',
    _ => '$lines lines (Densest)',
  };

  final int value;
  final ValueChanged<int> onChanged;

  /// Optional caption above the field; the monitor's controls already sit
  /// under an "OUTPUT STYLING" heading and pass nothing.
  final String? label;

  const LinesPerSlideSelect({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
  });

  @override
  Widget build(BuildContext context) {
    return GlassSelect<int>(
      label: label,
      value: value,
      items: [
        for (final lines in choices)
          GlassSelectItem(value: lines, label: labelFor(lines)),
      ],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    );
  }
}
