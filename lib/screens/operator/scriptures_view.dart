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
  BibleTestamentFilter _testamentFilter = BibleTestamentFilter.all;

  @override
  void didUpdateWidget(ScripturesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeTranslation != widget.activeTranslation) {
      if (_searchController.text.trim().isNotEmpty) {
        _onSearchChanged(_searchController.text);
      }
    }
  }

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
      if (_searchResults.isNotEmpty || _isSearching) {
        setState(() {
          _searchResults = [];
          _isSearching = false;
        });
      }
      return;
    }

    // Do not call setState on every keystroke, let the debounce timer do it
    _debounceTimer = Timer(const Duration(milliseconds: 220), () async {
      if (!mounted) return;
      setState(() => _isSearching = true);
      
      final results = await BibleEngine.searchBible(
        trimmed,
        translation: widget.activeTranslation,
        testament: _testamentFilter,
      );
      
      if (mounted) {
        setState(() {
          _searchResults = results;
          _isSearching = false;
        });
      }
    });
  }

  void _onTestamentChanged(BibleTestamentFilter filter) {
    if (_testamentFilter == filter) return;
    setState(() {
      _testamentFilter = filter;
    });

    if (_searchController.text.trim().isNotEmpty) {
      _onSearchChanged(_searchController.text);
    } else {
      final currentBook = BibleEngine.findBook(widget.browseBook);
      if (currentBook != null && !filter.matchesBookIndex(currentBook.index)) {
        final newBook = filter == BibleTestamentFilter.nt ? 'Matthew' : 'Genesis';
        widget.onChapterChanged(newBook, 1);
      }
    }
  }

  List<BibleBookMeta> get _filteredBooks {
    switch (_testamentFilter) {
      case BibleTestamentFilter.all:
        return BibleEngine.books;
      case BibleTestamentFilter.ot:
        return BibleEngine.books.where((b) => b.isOldTestament).toList();
      case BibleTestamentFilter.nt:
        return BibleEngine.books.where((b) => b.isNewTestament).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final displaySync = DisplaySyncService.instance;
    final colors = context.colors;
    final isSearchMode = _searchController.text.trim().isNotEmpty;
    final booksList = _filteredBooks;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top Search Bar + Testament Filter + Book/Chapter Selectors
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
                  color: colors.foreground,
                ),
                decoration: glassInputDecoration(
                  context: context,
                  hintText:
                      "Search scriptures ('John 3:16', 'faith and love', 'Psalm 23')...",
                  prefixIcon: Icon(
                    Icons.search,
                    size: 18,
                    color: colors.primary,
                  ),
                  suffixIcon: _isSearching
                      ? Padding(
                          padding: const EdgeInsets.all(12),
                          child: SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: colors.primary,
                            ),
                          ),
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Testament Filter (All / OT / NT)
            GlassSegmentedControl<BibleTestamentFilter>(
              selectedValue: _testamentFilter,
              onValueChanged: _onTestamentChanged,
              children: const {
                BibleTestamentFilter.all: Text('All'),
                BibleTestamentFilter.ot: Text('OT'),
                BibleTestamentFilter.nt: Text('NT'),
              },
            ),
            const SizedBox(width: 8),

            // Book Selector
            SizedBox(
              width: 140,
              child: GlassSelect<String>(
                value: booksList.any((b) => b.name == widget.browseBook)
                    ? widget.browseBook
                    : booksList.first.name,
                items: booksList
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
              width: 85,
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
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () => widget.onCopyVerse(
                          displaySync.state.activeScripture!,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: colors.primary.withAlpha(45),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: colors.primary),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                displaySync.state.activeScripture!.reference,
                                style: GoogleFonts.outfit(
                                  color: colors.primary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                Icons.copy,
                                size: 13,
                                color: colors.primary,
                              ),
                            ],
                          ),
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
                                        ? colors.primary
                                        : colors.border.withAlpha(
                                            context.isDark ? 15 : 10,
                                          ),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: isLive
                                          ? colors.primary
                                          : colors.border.withAlpha(
                                              context.isDark ? 20 : 15,
                                            ),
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
                                          ? colors.scaffoldBackground
                                          : colors.textSecondary,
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
                              color: colors.textMuted,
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
                                      color: colors.primary.withAlpha(40),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: colors.primary.withAlpha(90),
                                      ),
                                    ),
                                    child: Text(
                                      item.reference,
                                      style: GoogleFonts.outfit(
                                        color: colors.primary,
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
                                        color: colors.foreground,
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
                                    ? colors.primary
                                    : colors.primary.withAlpha(30),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: colors.primary.withAlpha(90),
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  '${item.verse}',
                                  style: GoogleFonts.outfit(
                                    color: isLive
                                        ? colors.scaffoldBackground
                                        : colors.primary,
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
                                  color: colors.foreground,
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
