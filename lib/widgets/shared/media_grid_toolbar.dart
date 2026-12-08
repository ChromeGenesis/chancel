import 'package:flutter/material.dart';

import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'media_grid_query.dart';

/// Shared search + filter + sort toolbar for media grids (photos, videos).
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

  /// Active filter id (see [MediaGridFilter]).
  final String filter;

  /// Tags present in this grid's library, offered as filter chips.
  final List<String> availableTags;

  /// Library entries whose file is missing — drives the Favourites/Missing
  /// chips' counts and hides chips that would always be empty.
  final int missingCount;
  final int favouriteCount;
  final ValueChanged<String>? onFilterChanged;

  const MediaGridToolbar({
    super.key,
    required this.controller,
    this.focusNode,
    required this.hintText,
    required this.sortBy,
    required this.onSearchChanged,
    required this.onSortChanged,
    this.filter = MediaGridFilter.all,
    this.availableTags = const [],
    this.missingCount = 0,
    this.favouriteCount = 0,
    this.onFilterChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final chips = <Widget>[
      GlassChip(
        label: 'All',
        isSelected: filter == MediaGridFilter.all,
        onTap: () => onFilterChanged?.call(MediaGridFilter.all),
      ),
      if (favouriteCount > 0)
        GlassChip(
          label: '★ Favourites ($favouriteCount)',
          isSelected: filter == MediaGridFilter.favourites,
          onTap: () => onFilterChanged?.call(MediaGridFilter.favourites),
        ),
      if (missingCount > 0)
        GlassChip(
          label: 'Missing ($missingCount)',
          isSelected: filter == MediaGridFilter.missing,
          onTap: () => onFilterChanged?.call(MediaGridFilter.missing),
        ),
      for (final tag in availableTags)
        GlassChip(
          label: tag,
          isSelected: filter == MediaGridFilter.tag(tag),
          onTap: () => onFilterChanged?.call(MediaGridFilter.tag(tag)),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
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
                  GlassSelectItem(value: 'mostUsed', label: 'Most Used'),
                  GlassSelectItem(value: 'lastUsed', label: 'Recently Used'),
                ],
                onChanged: (val) {
                  if (val != null) onSortChanged(val);
                },
              ),
            ),
          ],
        ),
        // Filter chips: a Wrap so a library with many tags folds onto a second
        // row instead of clipping the last ones away.
        if (onFilterChanged != null &&
            (chips.length > 1 || filter != MediaGridFilter.all)) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: chips),
        ],
      ],
    );
  }
}
