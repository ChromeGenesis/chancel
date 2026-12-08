import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';
import 'scripture_sheets.dart';

/// Strong's lexicon search results — one tile per Greek/Hebrew entry
/// (id + transliteration + KJV renderings). Tapping opens the lexicon
/// sheet, which carries the concordance list.
class StrongsResultsList extends StatelessWidget {
  final List<StrongsEntry> results;
  final ScrollController scrollController;
  final ValueChanged<String> onSelectReference;
  final String query;
  final bool isSearching;

  const StrongsResultsList({
    super.key,
    required this.results,
    required this.scrollController,
    required this.onSelectReference,
    required this.query,
    this.isSearching = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (results.isEmpty && !isSearching) {
      return Center(
        child: Text(
          'No Strong\'s entries found for "$query"',
          style: OutfitStyle.get(color: colors.textMuted, fontSize: 13),
        ),
      );
    }
    return ListView.separated(
      controller: scrollController,
      itemCount: results.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (ctx, idx) {
        final entry = results[idx];
        final langColor = entry.isHebrew
            ? const Color(0xFF4FC3F7)
            : const Color(0xFFEF5350);
        return GlassMorphicCard(
          onTap: () => showStrongsSheet(
            ctx,
            entry.id,
            onSelectReference: onSelectReference,
          ),
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: langColor.withAlpha(30),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: langColor.withAlpha(90)),
                ),
                child: Text(
                  entry.id,
                  style: FiraCodeStyle.get(
                    color: langColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          entry.lemma,
                          style: OutfitStyle.get(
                            color: langColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (entry.transliteration.isNotEmpty)
                          Text(
                            entry.transliteration,
                            style: OutfitStyle.get(
                              color: colors.textSecondary,
                              fontStyle: FontStyle.italic,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                    if (entry.kjvDef.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        entry.kjvDef,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: OutfitStyle.get(
                          color: colors.textSecondary,
                          fontSize: 11,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
