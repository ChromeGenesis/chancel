import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/models.dart';
import '../../services/bible_engine.dart';
import '../../services/display_sync.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass_widgets.dart';

class ScripturesView extends StatefulWidget {
  final String activeTranslation;
  final ValueChanged<VerseItem> onSelectVerse;
  final VoidCallback onPrevVerse;
  final VoidCallback onNextVerse;
  final List<VerseItem> recentVerses;
  final String browseBook;
  final int browseChapter;
  final List<VerseItem> browseVerses;
  final List<VerseItem> chapterVerses;
  final void Function(String book, int chapter) onChapterChanged;
  final void Function(VerseItem verse) onCopyVerse;

  const ScripturesView({
    super.key,
    required this.activeTranslation,
    required this.onSelectVerse,
    required this.onPrevVerse,
    required this.onNextVerse,
    required this.recentVerses,
    required this.browseBook,
    required this.browseChapter,
    required this.browseVerses,
    required this.chapterVerses,
    required this.onChapterChanged,
    required this.onCopyVerse,
  });

  @override
  State<ScripturesView> createState() => _ScripturesViewState();
}

class _ScripturesViewState extends State<ScripturesView> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  List<VerseItem> _searchResults = [];
  bool _isSearching = false;
  Timer? _debounceTimer;

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      return;
    }

    setState(() => _isSearching = true);
    _debounceTimer = Timer(const Duration(milliseconds: 180), () async {
      final results = await BibleEngine.searchBible(
        trimmed,
        translation: widget.activeTranslation,
      );
      if (mounted) {
        setState(() {
          _searchResults = results;
          _isSearching = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final displaySync = DisplaySyncService.instance;
    final isDark = context.isDark;
    final isSearchMode = _searchController.text.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top Search Bar + Book/Chapter Selectors
        Row(
          children: [
            // Search Input with Debounce & Instant In-Memory Indexing
            Expanded(
              flex: 5,
              child: TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                style: GoogleFonts.outfit(
                  fontSize: 13,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
                decoration: glassInputDecoration(
                  context: context,
                  hintText:
                      "Search scriptures ('John 3:16', 'faith and love', 'Psalm 23')...",
                  prefixIcon: const Icon(
                    Icons.search,
                    size: 18,
                    color: Color(0xFFF59E0B),
                  ),
                  suffixIcon: _isSearching
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFFF59E0B),
                            ),
                          ),
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(width: 10),

            // Book Selector
            SizedBox(
              width: 150,
              child: GlassSelect<String>(
                value: widget.browseBook,
                items: BibleEngine.books
                    .map((b) => GlassSelectItem(value: b.name, label: b.name))
                    .toList(),
                onChanged: (val) {
                  if (val != null) {
                    widget.onChapterChanged(val, 1);
                  }
                },
              ),
            ),
            const SizedBox(width: 8),

            // Chapter Selector
            SizedBox(
              width: 90,
              child: GlassSelect<int>(
                value: widget.browseChapter,
                items: List.generate(
                  BibleEngine.findBook(widget.browseBook)?.chapters ?? 1,
                  (idx) =>
                      GlassSelectItem(value: idx + 1, label: 'Ch ${idx + 1}'),
                ),
                onChanged: (val) {
                  if (val != null) {
                    widget.onChapterChanged(widget.browseBook, val);
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Recent Verses Chip Strip
        if (widget.recentVerses.isNotEmpty) ...[
          SizedBox(
            height: 28,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: widget.recentVerses.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (ctx, idx) {
                final v = widget.recentVerses[idx];
                final isLive =
                    displaySync.state.activeScripture?.reference == v.reference;
                return GlassChip(
                  label: v.reference,
                  isSelected: isLive,
                  onTap: () => widget.onSelectVerse(v),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
        ],

        // Stepper Bar: Prev / Current / Next + Quick Verse Hop
        if (displaySync.state.contentType == ContentType.scripture &&
            displaySync.state.activeScripture != null) ...[
          GlassMorphicCard(
            borderRadius: 12,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            style: const GlassCardStyle(
              backgroundAlpha: 40,
              borderAlpha: 45,
              blurSigma: 10,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    GlassIconButton(
                      icon: Icons.chevron_left,
                      size: 28,
                      iconSize: 18,
                      tooltip: 'Previous Verse (Arrow Left)',
                      onPressed: widget.onPrevVerse,
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withAlpha(45),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFF59E0B)),
                      ),
                      child: Text(
                        displaySync.state.activeScripture!.reference,
                        style: GoogleFonts.outfit(
                          color: const Color(0xFFF59E0B),
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GlassIconButton(
                      icon: Icons.chevron_right,
                      size: 28,
                      iconSize: 18,
                      tooltip: 'Next Verse (Arrow Right)',
                      onPressed: widget.onNextVerse,
                    ),
                  ],
                ),

                // Quick Verse Numbers in Chapter
                if (widget.chapterVerses.isNotEmpty)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 14),
                      child: SizedBox(
                        height: 28,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: widget.chapterVerses.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 4),
                          itemBuilder: (ctx, idx) {
                            final v = widget.chapterVerses[idx];
                            final isLive =
                                displaySync.state.activeScripture?.reference ==
                                v.reference;
                            return MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                onTap: () => widget.onSelectVerse(v),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 140),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isLive
                                        ? const Color(0xFFF59E0B)
                                        : (isDark
                                              ? Colors.white.withAlpha(15)
                                              : Colors.black.withAlpha(10)),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: isLive
                                          ? const Color(0xFFF59E0B)
                                          : (isDark
                                                ? Colors.white.withAlpha(20)
                                                : Colors.black.withAlpha(15)),
                                    ),
                                  ),
                                  child: Text(
                                    '${v.verse}',
                                    style: GoogleFonts.outfit(
                                      fontSize: 11,
                                      fontWeight: isLive
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                      color: isLive
                                          ? const Color(0xFF0F172A)
                                          : (isDark
                                                ? Colors.white70
                                                : const Color(0xFF334155)),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],

        // Verse Cards List
        Expanded(
          child: Scrollbar(
            controller: _scrollController,
            child: isSearchMode
                ? (_searchResults.isEmpty && !_isSearching
                      ? Center(
                          child: Text(
                            'No matching verses found for "${_searchController.text}"',
                            style: GoogleFonts.outfit(
                              color: isDark
                                  ? Colors.white38
                                  : const Color(0xFF94A3B8),
                              fontSize: 13,
                            ),
                          ),
                        )
                      : ListView.separated(
                          controller: _scrollController,
                          itemCount: _searchResults.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (ctx, idx) {
                            final item = _searchResults[idx];
                            final isLive =
                                displaySync.state.activeScripture?.reference ==
                                item.reference;
                            return GlassMorphicCard(
                              isSelected: isLive,
                              onTap: () => widget.onSelectVerse(item),
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(
                                        0xFFF59E0B,
                                      ).withAlpha(40),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: const Color(
                                          0xFFF59E0B,
                                        ).withAlpha(90),
                                      ),
                                    ),
                                    child: Text(
                                      item.reference,
                                      style: GoogleFonts.outfit(
                                        color: const Color(0xFFF59E0B),
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      item.text,
                                      style: GoogleFonts.outfit(
                                        fontSize: 13,
                                        color: isDark
                                            ? Colors.white
                                            : const Color(0xFF0F172A),
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  GlassIconButton(
                                    icon: Icons.copy,
                                    size: 28,
                                    iconSize: 14,
                                    tooltip: 'Copy verse text',
                                    onPressed: () => widget.onCopyVerse(item),
                                  ),
                                ],
                              ),
                            );
                          },
                        ))
                : ListView.separated(
                    controller: _scrollController,
                    itemCount: widget.browseVerses.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (ctx, idx) {
                      final item = widget.browseVerses[idx];
                      final isLive =
                          displaySync.state.activeScripture?.reference ==
                          item.reference;
                      return GlassMorphicCard(
                        isSelected: isLive,
                        onTap: () => widget.onSelectVerse(item),
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: isLive
                                    ? const Color(0xFFF59E0B)
                                    : const Color(0xFFF59E0B).withAlpha(30),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: const Color(0xFFF59E0B).withAlpha(90),
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  '${item.verse}',
                                  style: GoogleFonts.outfit(
                                    color: isLive
                                        ? const Color(0xFF0F172A)
                                        : const Color(0xFFF59E0B),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                item.text,
                                style: GoogleFonts.outfit(
                                  fontSize: 13,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0F172A),
                                  height: 1.35,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            GlassIconButton(
                              icon: Icons.copy,
                              size: 28,
                              iconSize: 14,
                              tooltip: 'Copy verse text',
                              onPressed: () => widget.onCopyVerse(item),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}
