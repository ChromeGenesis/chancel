import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/models.dart';
import '../../services/bible_engine.dart';
import '../../services/deepgram_live_service.dart';
import '../../services/display_sync.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass_widgets.dart';

/// Merged "Scriptures" workspace: the scripture browser/search is the main
/// surface, with live speech tucked in compactly — a slim transcript strip
/// when listening (expandable to the full session transcript) and a pinned
/// "Spoken References" queue of detected citations above the verse list.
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

  // Live speech (merged in from the former AI tab).
  final bool isListening;
  final bool autoPush;
  final ValueChanged<bool> onAutoPushChanged;
  final List<TranscriptItem> transcriptHistory;
  final String currentInterim;
  final List<DetectedCitation> detectedVerses;
  final BibleTestamentFilter testamentFilter;
  final ValueChanged<BibleTestamentFilter> onTestamentFilterChanged;

  // Correction visibility: whether the LLM pass is active, a batch is in
  // flight, and the most recent raw→corrected result (surfaced in the strip).
  final bool correctionEnabled;
  final bool correctionBusy;
  final String? correctionRaw;
  final String? correctionText;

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
    this.isListening = false,
    this.autoPush = false,
    required this.onAutoPushChanged,
    this.transcriptHistory = const [],
    this.currentInterim = '',
    this.detectedVerses = const [],
    this.testamentFilter = BibleTestamentFilter.all,
    required this.onTestamentFilterChanged,
    this.correctionEnabled = false,
    this.correctionBusy = false,
    this.correctionRaw,
    this.correctionText,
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
        testament: widget.testamentFilter,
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
    if (widget.testamentFilter == filter) return;
    widget.onTestamentFilterChanged(filter);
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
    switch (widget.testamentFilter) {
      case BibleTestamentFilter.all:
        return BibleEngine.books;
      case BibleTestamentFilter.ot:
        return BibleEngine.books.where((b) => b.isOldTestament).toList();
      case BibleTestamentFilter.nt:
        return BibleEngine.books.where((b) => b.isNewTestament).toList();
    }
  }

  // ── Live speech helpers ────────────────────────────────────────────────

  /// The last settled (final) line from Deepgram — this is what the operator
  /// wants to see, as opposed to the live interim hypothesis.
  String get _latestFinal => widget.transcriptHistory.isNotEmpty
      ? widget.transcriptHistory.last.text
      : '';

  void _openTranscriptSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final colors = ctx.colors;
        final history = widget.transcriptHistory;
        return Container(
          height: MediaQuery.of(ctx).size.height * 0.6,
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surface.withAlpha(245),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.borderGlass, width: 1.0),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(100),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.radio,
                    size: 15,
                    color: colors.roseDanger,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Live Session Transcript',
                    style: GoogleFonts.outfit(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: colors.foreground,
                    ),
                  ),
                  const Spacer(),
                  GlassIconButton(
                    icon: Icons.copy_rounded,
                    tooltip: 'Copy all transcript',
                    size: 28,
                    iconSize: 14,
                    onPressed: () {
                      final buffer = StringBuffer();
                      for (final item in history) {
                        buffer.writeln('[${item.time}] ${item.text}');
                      }
                      if (widget.currentInterim.trim().isNotEmpty) {
                        buffer.writeln('[live] ${widget.currentInterim}');
                      }
                      Clipboard.setData(
                        ClipboardData(text: buffer.toString().trim()),
                      );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                  ),
                  const SizedBox(width: 6),
                  GlassIconButton(
                    icon: Icons.close,
                    tooltip: 'Close',
                    size: 28,
                    iconSize: 14,
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: SelectableRegion(
                  focusNode: FocusNode(),
                  selectionControls: materialTextSelectionControls,
                  child: history.isEmpty && widget.currentInterim.isEmpty
                      ? Center(
                          child: Text(
                            'No speech captured yet.',
                            style: GoogleFonts.outfit(
                              color: colors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        )
                      : ListView(
                          children: [
                            for (final item in history)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 3,
                                ),
                                child: RichText(
                                  text: TextSpan(
                                    children: [
                                      TextSpan(
                                        text: '[${item.time}] ',
                                        style: GoogleFonts.firaCode(
                                          color: colors.textMuted,
                                          fontSize: 11,
                                        ),
                                      ),
                                      TextSpan(
                                        text: item.text,
                                        style: GoogleFonts.outfit(
                                          color: colors.textSecondary,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            if (widget.currentInterim.trim().isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 3,
                                ),
                                child: Text(
                                  '● [live] ${widget.currentInterim}',
                                  style: GoogleFonts.firaCode(
                                    color: colors.textGold,
                                    fontStyle: FontStyle.italic,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLiveStrip(BuildContext context) {
    final colors = context.colors;
    final finalLine = _latestFinal;
    final interim = widget.currentInterim.trim();
    return GlassMorphicCard(
      borderRadius: 12,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      style: const GlassCardStyle(
        backgroundAlpha: 40,
        borderAlpha: 45,
        blurSigma: 10,
      ),
      child: Row(
        children: [
          Icon(
            widget.isListening ? Icons.radio : Icons.mic_none,
            size: 14,
            color: widget.isListening ? colors.roseDanger : colors.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Deepgram's settled final line
                Text(
                  finalLine.isEmpty ? 'Listening…' : finalLine,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    color: colors.textSecondary,
                  ),
                ),
                // Live interim hypothesis (only while being recognized)
                if (interim.isNotEmpty)
                  Text(
                    '● $interim',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.firaCode(
                      fontSize: 10,
                      fontStyle: FontStyle.italic,
                      color: colors.textGold,
                    ),
                  ),
                if (widget.correctionBusy) ...[
                  const SizedBox(height: 2),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 10,
                        height: 10,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.5,
                          color: colors.primary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'correcting…',
                        style: GoogleFonts.firaCode(
                          fontSize: 10,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ] else if (widget.correctionText != null &&
                    widget.correctionText != widget.correctionRaw) ...[
                  const SizedBox(height: 2),
                  Text(
                    '✦ corrected: ${widget.correctionText}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.firaCode(
                      fontSize: 10,
                      color: colors.emeraldLive,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            widget.autoPush ? 'Auto-push ON' : 'Manual',
            style: GoogleFonts.outfit(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: widget.autoPush ? colors.primary : colors.textMuted,
            ),
          ),
          const SizedBox(width: 4),
          Switch(
            value: widget.autoPush,
            activeThumbColor: colors.primary,
            onChanged: widget.onAutoPushChanged,
          ),
          if (widget.correctionEnabled) ...[
            const SizedBox(width: 4),
            Tooltip(
              message: 'Transcript correction ON',
              child: Icon(
                Icons.auto_fix_high,
                size: 14,
                color: colors.primary.withAlpha(190),
              ),
            ),
          ],
          const SizedBox(width: 4),
          GlassIconButton(
            icon: Icons.open_in_full,
            size: 28,
            iconSize: 14,
            tooltip: 'Full transcript',
            onPressed: () => _openTranscriptSheet(context),
          ),
        ],
      ),
    );
  }

  /// Compact single-row chip strip of detected spoken references. The full
  /// verse text is one hover away (tooltip) and the full list lives in a
  /// bottom sheet — so spoken refs stay visible without stealing vertical
  /// space from the chapter content.
  Widget _buildSpokenReferences(BuildContext context) {
    final colors = context.colors;
    final verses = widget.detectedVerses;
    if (verses.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.auto_awesome, size: 14, color: colors.primary),
            const SizedBox(width: 6),
            Text(
              'Spoken (${verses.length})',
              style: GoogleFonts.outfit(
                fontWeight: FontWeight.bold,
                fontSize: 11,
                color: colors.foreground,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SizedBox(
                height: 32,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: verses.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (ctx, idx) {
                    final item = verses[idx];
                    final isLive =
                        DisplaySyncService.instance.state.activeScripture
                                ?.reference ==
                            item.reference;
                    return Tooltip(
                      message: '${item.reference}\n"${item.text}"',
                      waitDuration: const Duration(milliseconds: 500),
                      child: GestureDetector(
                        onTap: () => widget.onSelectVerse(
                          VerseItem(
                            reference: item.reference,
                            book: item.reference.split(' ').first,
                            chapter: 1,
                            verse: 1,
                            text: item.text,
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isLive
                                ? colors.goldPrimary.withAlpha(28)
                                : colors.primary.withAlpha(20),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isLive
                                  ? colors.goldPrimary
                                  : colors.primary.withAlpha(70),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                item.reference,
                                style: GoogleFonts.outfit(
                                  color: isLive
                                      ? colors.textGold
                                      : colors.primary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                item.time,
                                style: GoogleFonts.firaCode(
                                  fontSize: 9,
                                  color: colors.textMuted,
                                ),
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
            const SizedBox(width: 8),
            GlassIconButton(
              icon: Icons.list_alt,
              size: 28,
              iconSize: 14,
              tooltip: 'All spoken references',
              onPressed: () => _openSpokenSheet(context),
            ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  /// Bottom sheet with the full list of spoken references (reference, verse
  /// text, time). Tapping a card selects that verse.
  void _openSpokenSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final colors = ctx.colors;
        final verses = widget.detectedVerses;
        return Container(
          height: MediaQuery.of(ctx).size.height * 0.6,
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surface.withAlpha(245),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.borderGlass, width: 1.0),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(100),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome, size: 15, color: colors.primary),
                  const SizedBox(width: 6),
                  Text(
                    'Spoken References (${verses.length})',
                    style: GoogleFonts.outfit(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: colors.foreground,
                    ),
                  ),
                  const Spacer(),
                  GlassIconButton(
                    icon: Icons.close,
                    tooltip: 'Close',
                    size: 28,
                    iconSize: 14,
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.separated(
                  itemCount: verses.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (ctx, idx) {
                    final item = verses[idx];
                    final isLive =
                        DisplaySyncService.instance.state.activeScripture
                                ?.reference ==
                            item.reference;
                    return GlassMorphicCard(
                      isSelected: isLive,
                      borderRadius: 10,
                      padding: const EdgeInsets.all(10),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        widget.onSelectVerse(
                          VerseItem(
                            reference: item.reference,
                            book: item.reference.split(' ').first,
                            chapter: 1,
                            verse: 1,
                            text: item.text,
                          ),
                        );
                      },
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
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
                                fontSize: 11,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              item.text,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.outfit(
                                fontSize: 11,
                                color: colors.textSecondary,
                                height: 1.3,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            item.time,
                            style: GoogleFonts.firaCode(
                              fontSize: 10,
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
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

            // Testament Filter (All / OT / NT) — shared with speech detection
            GlassSegmentedControl<BibleTestamentFilter>(
              selectedValue: widget.testamentFilter,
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

        // Live speech strip (only while the AI mic is listening)
        if (widget.isListening) ...[
          _buildLiveStrip(context),
          const SizedBox(height: 8),
        ],

        // Spoken References — detected citations take precedence over the
        // verse list but stay compact and collapsible.
        _buildSpokenReferences(context),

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
                                  Tooltip(
                                    message: 'Copy verse',
                                    child: GestureDetector(
                                      onTap: () => widget.onCopyVerse(item),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: colors.primary.withAlpha(40),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          border: Border.all(
                                            color:
                                                colors.primary.withAlpha(90),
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
                            Tooltip(
                              message: 'Copy verse',
                              child: GestureDetector(
                                onTap: () => widget.onCopyVerse(item),
                                child: Container(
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
