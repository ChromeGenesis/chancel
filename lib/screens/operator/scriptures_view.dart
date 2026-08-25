import 'dart:async';
import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/bible_engine.dart';
import '../../services/bible_engine_interlinear.dart';
import '../../services/deepgram_live_service.dart';
import '../../services/display_sync.dart';
import '../../services/settings_service.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass_widgets.dart';
import 'scriptures_view_widgets.dart';

/// Merged "Scriptures" workspace: the scripture browser/search is the main
/// surface, with live speech tucked in compactly — a slim transcript strip
/// when listening (expandable to the full session transcript) and a pinned
/// "Spoken References" queue of detected citations above the verse list.
class ScripturesView extends StatefulWidget {
  final String activeTranslation;
  final ValueChanged<String>? onSelectTranslation;
  final ValueChanged<VerseItem> onSelectVerse;
  final VoidCallback onPrevVerse;
  final VoidCallback onNextVerse;
  final List<VerseItem> browseVerses;
  final List<VerseItem> chapterVerses;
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

  // Quick correction toggle (the strip's CORRECT pill) + whether a key is
  // configured so the pill can warn when it's on but can't actually run.
  final ValueChanged<bool> onCorrectionChanged;
  final bool correctionKeyConfigured;
  final FocusNode? searchFocusNode;

  // Interlinear projection: controlled by the operator screen so the
  // state lives at the top level and drives both the verse card display
  // and the TV projector interlinear render.
  final bool showInterlinear;
  final VoidCallback onToggleInterlinear;

  const ScripturesView({
    super.key,
    required this.activeTranslation,
    this.onSelectTranslation,
    required this.onSelectVerse,
    required this.onPrevVerse,
    required this.onNextVerse,
    required this.browseVerses,
    required this.chapterVerses,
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
    this.onCorrectionChanged = _noop,
    this.correctionKeyConfigured = false,
    this.searchFocusNode,
    this.showInterlinear = false,
    this.onToggleInterlinear = _noopVoid,
  });

  static void _noopVoid() {}

  static void _noop(bool value) {}

  @override
  State<ScripturesView> createState() => ScripturesViewState();
}

class ScripturesViewState extends State<ScripturesView> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final GlobalKey<GlassSelectState<String>> translationSelectKey =
      GlobalKey<GlassSelectState<String>>();
  List<VerseItem> _searchResults = [];
  bool _isSearching = false;
  // Variable-interval debounce: 30ms for direct references (e.g. "John 3:16")
  // vs 100ms for keyword/phrase queries. DebouncedSearchField only supports a
  // fixed delay, so we manage this timer manually.
  Timer? _debounceTimer;

  // ── Interlinear mode ───────────────────────────────────────────────
  // widget.showInterlinear is now driven by widget.showInterlinear (operator screen).
  final Map<String, List<InterlinearWord>> _interlinearCache = {};

  // ── Definition search mode ──────────────────────────────────────────
  bool _searchDefinitions = false;
  List<StrongsEntry> _definitionResults = [];

  bool get isTranslationDropdownOpen =>
      translationSelectKey.currentState?.isOpen ?? false;

  void openTranslationDropdown({bool selectNext = false, bool selectPrev = false}) {
    translationSelectKey.currentState?.openDropdown(
      selectNext: selectNext,
      selectPrev: selectPrev,
    );
  }

  int _searchSeq = 0;

  @override
  void didUpdateWidget(ScripturesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeTranslation != widget.activeTranslation) {
      if (_searchController.text.trim().isNotEmpty) {
        _onSearchChanged(_searchController.text);
      }
    }
    // Load interlinear for new chapter if toggle is on
    if (widget.showInterlinear &&
        widget.chapterVerses != oldWidget.chapterVerses &&
        widget.chapterVerses.isNotEmpty) {
      _loadInterlinearForChapter(widget.chapterVerses);
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Loads interlinear data for all verses in the current chapter.
  Future<void> _loadInterlinearForChapter(List<VerseItem> verses) async {
    for (final v in verses) {
      final key = '${v.book}|${v.chapter}|${v.verse}';
      if (_interlinearCache.containsKey(key)) continue;
      final words = await BibleInterlinear.getVerseInterlinear(
        v.book,
        v.chapter,
        v.verse,
      );
      if (mounted) {
        setState(() => _interlinearCache[key] = words);
      }
    }
  }

  void _toggleInterlinear() {
    widget.onToggleInterlinear();
  }

  void _toggleSearchMode() {
    setState(() {
      _searchDefinitions = !_searchDefinitions;
      _searchResults = [];
      _definitionResults = [];
    });
    final query = _searchController.text.trim();
    if (query.isNotEmpty) {
      _onSearchChanged(query);
    }
  }

  List<InterlinearWord>? _getInterlinearWords(VerseItem verse) {
    if (!widget.showInterlinear) return null;
    final key = '${verse.book}|${verse.chapter}|${verse.verse}';
    return _interlinearCache[key];
  }

  Widget _buildDefinitionResults(BuildContext context, dynamic colors) {
    if (_isSearching) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    if (_definitionResults.isEmpty) {
      return Center(
        child: Text(
          _searchController.text.trim().isEmpty
              ? 'Type a word to search Strong\'s definitions'
              : 'No definitions found for "${_searchController.text}"',
          style: OutfitStyle.get(
            color: colors.textMuted,
            fontSize: 13,
          ),
        ),
      );
    }
    return ListView.separated(
      controller: _scrollController,
      itemCount: _definitionResults.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (ctx, idx) {
        final entry = _definitionResults[idx];
        final langColor = entry.isHebrew
            ? const Color(0xFF4FC3F7)
            : const Color(0xFFEF5350);
        return GlassMorphicCard(
          borderRadius: 10,
          padding: const EdgeInsets.all(10),
          onTap: () => showStrongsSheet(context, entry.id),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Strong's ID badge
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: langColor.withAlpha(25),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: langColor.withAlpha(70)),
                ),
                child: Text(
                  entry.id,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: langColor,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Lemma + transliteration
                    Row(
                      children: [
                        Text(
                          entry.lemma.isNotEmpty ? entry.lemma : entry.transliteration,
                          style: OutfitStyle.get(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: colors.foreground,
                          ),
                        ),
                        if (entry.transliteration.isNotEmpty &&
                            entry.lemma != entry.transliteration) ...[
                          const SizedBox(width: 6),
                          Text(
                            '(${entry.transliteration})',
                            style: OutfitStyle.get(
                              fontSize: 11,
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    // KJV renderings (short preview)
                    if (entry.kjvDef.isNotEmpty)
                      Text(
                        entry.kjvDef,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: OutfitStyle.get(
                          fontSize: 11,
                          color: colors.textSecondary,
                          height: 1.3,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<List<VerseItem>> _runSearch(String query) async {
    final searchSetting = SettingsService.instance.searchTranslation;
    final targetCode = widget.activeTranslation.toUpperCase();
    final searchCode = (searchSetting == 'AUTO' || searchSetting == 'CURRENT')
        ? targetCode
        : searchSetting.toUpperCase();

    return BibleEngine.searchBible(
      query,
      translation: searchCode,
      targetTranslation: targetCode,
      testament: widget.testamentFilter,
    );
  }

  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      _searchSeq++;
      if (_searchResults.isNotEmpty ||
          _definitionResults.isNotEmpty ||
          _isSearching) {
        setState(() {
          _searchResults = [];
          _definitionResults = [];
          _isSearching = false;
        });
      }
      return;
    }

    final debounceDuration = const Duration(milliseconds: 100);

    _debounceTimer = Timer(debounceDuration, () async {
      final seq = ++_searchSeq;
      if (mounted) setState(() => _isSearching = true);
      if (_searchDefinitions) {
        final results = await BibleInterlinear.searchDefinitions(trimmed);
        if (mounted && seq == _searchSeq) {
          setState(() {
            _definitionResults = results;
            _isSearching = false;
          });
        }
      } else {
        final isDirectRef = BibleEngine.parseReferenceString(trimmed) != null;
        if (isDirectRef) {
          // Direct references: run immediately for snappy feel
          final results = await _runSearch(trimmed);
          if (mounted && seq == _searchSeq) {
            setState(() {
              _searchResults = results;
              _isSearching = false;
            });
          }
        } else {
          final results = await _runSearch(trimmed);
          if (mounted && seq == _searchSeq) {
            setState(() {
              _searchResults = results;
              _isSearching = false;
            });
          }
        }
      }
    });
  }

  /// Enter in the search box: the top-ranked result is the one the operator
  /// wants, so push it to the display immediately. If the debounce hasn't
  /// fired yet (search still in flight), run the search right away and then
  /// select the top hit.
  void _onSearchSubmitted() {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;
    if (_searchResults.isNotEmpty) {
      widget.onSelectVerse(_searchResults.first);
      return;
    }
    _debounceTimer?.cancel();
    final seq = ++_searchSeq;
    setState(() => _isSearching = true);
    _runSearch(query).then((results) {
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _searchResults = results;
        _isSearching = false;
      });
      if (results.isNotEmpty) {
        widget.onSelectVerse(results.first);
      }
    });
  }

  void _onTestamentChanged(BibleTestamentFilter filter) {
    if (widget.testamentFilter == filter) return;
    widget.onTestamentFilterChanged(filter);
    if (_searchController.text.trim().isNotEmpty) {
      _onSearchChanged(_searchController.text);
    }
  }

  /// Last settled (final) line from Deepgram — shown in the live speech strip.
  String get _latestFinal => widget.transcriptHistory.isNotEmpty
      ? widget.transcriptHistory.last.text
      : '';

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final isSearchMode = _searchController.text.trim().isNotEmpty;
    final displaySync = DisplaySyncService.instance;

    // The top controls (search, filters, dropdown) and speech strips do not
    // depend on displaySync at all. Only the verse list and stepper bar need
    // to rebuild when the live verse changes — so we scope ListenableBuilder
    // tightly to just the Expanded area to avoid unnecessary rebuilds of the
    // entire Column on every display-sync notification.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top Search Bar + Testament Filter + Translation Selector
        Row(
          children: [
            Expanded(
              child: GlassSearchField(
                controller: _searchController,
                focusNode: widget.searchFocusNode,
                hintText: "Search scriptures ('John 3:16', 'faith and love', 'Psalm 23')...",
                onChanged: _onSearchChanged,
                onSubmitted: _onSearchSubmitted,
                isLoading: _isSearching,
                fontSize: 13,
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

            // Interlinear Toggle
            Tooltip(
              message: widget.showInterlinear
                  ? 'Hide Interlinear'
                  : 'Show Interlinear (Original Language)',
              child: GestureDetector(
                onTap: _toggleInterlinear,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: widget.showInterlinear
                        ? colors.goldPrimary.withAlpha(isDark ? 36 : 28)
                        : colors.inputBackground,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: widget.showInterlinear
                          ? colors.goldPrimary
                          : colors.inputBorder,
                      width: 1.0,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.translate,
                        size: 14,
                        color: widget.showInterlinear
                            ? colors.goldPrimary
                            : colors.textSecondary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'AB',
                        style: OutfitStyle.get(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: widget.showInterlinear
                              ? colors.goldPrimary
                              : colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Translation Selector Dropdown (Anchored to top toolbar)
            SizedBox(
              width: 105,
              child: GlassSelect<String>(
                key: translationSelectKey,
                value: widget.activeTranslation.toUpperCase(),
                menuWidth: 230,
                items: const [
                  GlassSelectItem(
                    value: 'NLT',
                    label: 'NLT',
                    subtitle: 'New Living Translation',
                    badge: 'Offline',
                  ),
                  GlassSelectItem(
                    value: 'NIV',
                    label: 'NIV',
                    subtitle: 'New International Version',
                    badge: 'Offline',
                  ),
                  GlassSelectItem(
                    value: 'KJV',
                    label: 'KJV',
                    subtitle: 'King James Version',
                    badge: 'Offline',
                  ),
                  GlassSelectItem(
                    value: 'NKJV',
                    label: 'NKJV',
                    subtitle: 'New King James Version',
                    badge: 'Offline',
                  ),
                  GlassSelectItem(
                    value: 'AMP',
                    label: 'AMP',
                    subtitle: 'Amplified Bible',
                    badge: 'Offline',
                  ),
                  GlassSelectItem(
                    value: 'MSG',
                    label: 'MSG',
                    subtitle: 'The Message',
                    badge: 'Offline',
                  ),
                  GlassSelectItem(
                    value: 'BSB',
                    label: 'BSB',
                    subtitle: 'Berean Standard Bible',
                    badge: 'Offline',
                  ),
                  GlassSelectItem(
                    value: 'ASV',
                    label: 'ASV',
                    subtitle: 'American Standard Version',
                    badge: 'Offline',
                  ),
                  GlassSelectItem(
                    value: 'ESV',
                    label: 'ESV',
                    subtitle: 'English Standard Version',
                    badge: 'Online',
                  ),
                  GlassSelectItem(
                    value: 'WEB',
                    label: 'WEB',
                    subtitle: 'World English Bible',
                    badge: 'Online',
                  ),
                ],
                onChanged: (val) {
                  if (val != null && widget.onSelectTranslation != null) {
                    widget.onSelectTranslation!(val);
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),

        // Search mode toggle (Scripture / Definitions)
        Row(
          children: [
            GlassSegmentedControl<bool>(
              selectedValue: _searchDefinitions,
              onValueChanged: (_) => _toggleSearchMode(),
              children: const {
                false: Text('Scripture'),
                true: Text('Definitions'),
              },
            ),
            const SizedBox(width: 8),
            if (_searchDefinitions)
              Expanded(
                child: Text(
                  'Search Strong\'s lexicon (e.g. "love", "God", "faith")',
                  style: OutfitStyle.get(
                    fontSize: 11,
                    color: colors.textMuted,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),

        // Live speech strip (only while the AI mic is listening)
        if (widget.isListening) ...[
          LiveSpeechStrip(
            isListening: widget.isListening,
            finalLine: _latestFinal,
            interim: widget.currentInterim.trim(),
            history: widget.transcriptHistory,
            correctionBusy: widget.correctionBusy,
            correctionText: widget.correctionText,
            correctionRaw: widget.correctionRaw,
            autoPush: widget.autoPush,
            onAutoPushChanged: widget.onAutoPushChanged,
            correctionEnabled: widget.correctionEnabled,
            onCorrectionChanged: widget.onCorrectionChanged,
            correctionKeyConfigured: widget.correctionKeyConfigured,
          ),
          const SizedBox(height: 8),
        ],

        // Spoken References — detected citations above the verse list.
        SpokenReferencesStrip(
          verses: widget.detectedVerses,
          onSelectVerse: widget.onSelectVerse,
        ),

        // Verse Cards List + Stepper — only this section reacts to displaySync.
        Expanded(
          child: ListenableBuilder(
            listenable: displaySync,
            builder: (context, _) {
              final activeScripture = displaySync.state.activeScripture;
              return Column(
                children: [
                  Expanded(
                    child: Scrollbar(
                      controller: _scrollController,
                      child: isSearchMode
                          ? (_searchDefinitions
                                ? _buildDefinitionResults(context, colors)
                                : (_searchResults.isEmpty && !_isSearching
                                      ? Center(
                                          child: Text(
                                            'No matching verses found for "${_searchController.text}"',
                                            style: OutfitStyle.get(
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
                                                activeScripture?.reference == item.reference;
                                            return VerseCard(
                                              verse: item,
                                              isLive: isLive,
                                              onTap: () => widget.onSelectVerse(item),
                                              onCopy: () => widget.onCopyVerse(item),
                                              interlinearWords: _getInterlinearWords(item),
                                              onTapStrongs: widget.showInterlinear
                                                  ? (id) => showStrongsSheet(context, id)
                                                  : null,
                                            );
                                          },
                                        )))                                : ListView.separated(
                              controller: _scrollController,
                              itemCount: widget.browseVerses.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 8),
                              itemBuilder: (ctx, idx) {
                                final item = widget.browseVerses[idx];
                                final isLive =
                                    activeScripture?.reference == item.reference;
                                return VerseCard(
                                  verse: item,
                                  isLive: isLive,
                                  onTap: () => widget.onSelectVerse(item),
                                  onCopy: () => widget.onCopyVerse(item),
                                  leading: VerseCardLeading.number,
                                  interlinearWords: _getInterlinearWords(item),
                                  onTapStrongs: widget.showInterlinear
                                      ? (id) => showStrongsSheet(context, id)
                                      : null,
                                );
                              },
                            ),
                    ),
                  ),

                  // Stepper Bar — docked at the base so selecting a verse
                  // never moves items under the cursor.
                  if (displaySync.state.contentType == ContentType.scripture &&
                      activeScripture != null) ...[
                    const SizedBox(height: 8),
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
                              HoverBuilder(
                                builder: (context, isHovered) {
                                  return GestureDetector(
                                    onTap: () => widget.onCopyVerse(activeScripture),
                                    child: AnimatedContainer(
                                      duration: const Duration(milliseconds: 140),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.primary.withAlpha(isHovered ? 65 : 45),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: colors.primary),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            activeScripture.reference,
                                            style: OutfitStyle.get(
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
                                  );
                                },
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
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(width: 4),
                                    itemBuilder: (ctx, idx) {
                                      final v = widget.chapterVerses[idx];
                                      final isLive =
                                          activeScripture.reference == v.reference;
                                      return HoverBuilder(
                                        builder: (context, isHovered) {
                                          return GestureDetector(
                                            onTap: () => widget.onSelectVerse(v),
                                            child: AnimatedContainer(
                                              duration: const Duration(
                                                milliseconds: 140,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 4,
                                              ),
                                              decoration: BoxDecoration(
                                                color: isLive
                                                    ? colors.primary
                                                    : isHovered
                                                        ? colors.border.withAlpha(
                                                            context.isDark ? 30 : 22,
                                                          )
                                                        : colors.border.withAlpha(
                                                            context.isDark ? 15 : 10,
                                                          ),
                                                borderRadius: BorderRadius.circular(6),
                                                border: Border.all(
                                                  color: isLive
                                                      ? colors.primary
                                                      : isHovered
                                                          ? colors.border.withAlpha(
                                                              context.isDark ? 50 : 40,
                                                            )
                                                          : colors.border.withAlpha(
                                                              context.isDark ? 20 : 15,
                                                            ),
                                                ),
                                              ),
                                              child: Text(
                                                v.verse.toString(),
                                                style: OutfitStyle.get(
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
                                          );
                                        },
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
