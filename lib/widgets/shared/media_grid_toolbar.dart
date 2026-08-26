import 'package:flutter/material.dart';

import '../../services/theme_service.dart';
import '../glass_widgets.dart';

/// Shared search + sort toolbar for media grids (photos, videos).
///
/// Eliminates duplicated search field + sort dropdown patterns
/// across media grid views.
class MediaGridToolbar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hintText;
  final String sortBy;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onSortChanged;

  const MediaGridToolbar({
    super.key,
    required this.controller,
    this.focusNode,
    required this.hintText,
    required this.sortBy,
    required this.onSearchChanged,
    required this.onSortChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Row(
      children: [
        Expanded(
          child: GlassSearchField(
            controller: controller,
            focusNode: focusNode,
            hintText: hintText,
            fontSize: 11,
            onChanged: (v) => onSearchChanged(v.trim()),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 165,
          child: GlassSelect<String>(
            value: sortBy,
            prefixIcon: Icon(Icons.sort, size: 14, color: colors.primary),
            items: const [
              GlassSelectItem(value: 'newest', label: 'Recently Added'),
              GlassSelectItem(value: 'oldest', label: 'Oldest First'),
              GlassSelectItem(value: 'name', label: 'Name (A-Z)'),
            ],
            onChanged: (val) {
              if (val != null) onSortChanged(val);
            },
          ),
        ),
      ],
    );
  }
}
