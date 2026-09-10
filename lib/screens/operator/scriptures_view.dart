import 'dart:async';
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart';

import '../../services/bible_engine.dart';
import '../../services/bible_engine_interlinear.dart';
import '../../services/deepgram_live_service.dart';
import '../../services/display_sync.dart';
import '../../services/settings_service.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass_widgets.dart';
import 'scriptures/live_speech_strip.dart';
import 'scriptures/scripture_sheets.dart';
import 'scriptures/spoken_references_strip.dart';
import 'scriptures/verse_card.dart';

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

  /// Live Deepgram interim hypothesis. A ValueListenable so the 5–15 Hz
  /// interim ticks rebuild only the speech strip, not the whole workspace.
  final ValueListenable<String> currentInterim;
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

  /// Per-verse interlinear data, populated by the parent when KJV S is active.
  final Map<String, List<InterlinearWord>>? interlinearCache;

  /// Called by this view when new search results land so the parent can
  /// fetch interlinear data for them (KJV S mode) — otherwise result tiles
  /// render without Strong's numbers until individually tapped.
  final Future<void> Function(List<VerseItem> verses)? onResultsHydrate;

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
    required this.currentInterim,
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
    this.interlinearCache,
    this.onResultsHydrate,
  });

  static void _noop(bool value) {}

  @override
  State<ScripturesView> createState() => ScripturesViewState();
}

class ScripturesViewState extends State<ScripturesView> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ScrollController _stepperScrollController = ScrollController();
  final GlobalKey<GlassSelectState<String>> translationSelectKey =
      GlobalKey<GlassSelectState<String>>();
  List<VerseItem> _searchResults = [];
  bool _isSearching = false;
  bool _isSearchMode = false;

  // ── Strong's definition-search mode ─────────────────────────────────
  // When active, the search field queries the Strong's lexicon (FTS5 over
  // Greek/Hebrew definitions) instead of verse text. Results render as
  // lexicon tiles; a "H430"/"G2316" query routes to the concordance.
  bool _isStrongsMode = false;
  List<StrongsEntry> _strongsResults = [];
  static final RegExp _strongsIdPattern = RegExp(
    r'^([HG])\d{1,5}$',
    caseSensitive: false,
  );
  // Variable-interval debounce: 30ms for direct references (e.g. "John 3:16")
  // vs 100ms for keyword/phrase queries. DebouncedSearchField only supports a
  // fixed delay, so we manage this timer manually.
  Timer? _debounceTimer;

  // ── Auto-scroll to live verse ────────────────────────────────────────
  // Render-object keys per browse card (reference → key) so the viewport can
  // reveal the live verse precisely when it is already built.
  final Map<String, GlobalKey> _cardKeys = {};

  /// Verse awaiting a viewport reveal (chapter load still in flight).
  String? _pendingScrollRef;

  /// Last live reference we auto-scrolled to — guards against re-scrolling
  /// on unrelated displaySync notifications.
  String _lastAutoScrolledRef = '';

  bool get isTranslationDropdownOpen =>
      translationSelectKey.currentState?.isOpen ?? false;

  void openTranslationDropdown({
    bool selectNext = false,
    bool selectPrev = false,
  }) {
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
    if (!identical(oldWidget.browseVerses, widget.browseVerses)) {
      _pruneCardKeys();
      // Chapter finished loading for a pending cross-chapter navigation —
      // now the target verse exists and can be revealed.
      if (_pendingScrollRef != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToPending());
      }
    }
    if (!identical(oldWidget.chapterVerses, widget.chapterVerses)) {
      final liveRef =
          DisplaySyncService.instance.state.activeScripture?.reference ?? '';
      if (liveRef.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _scrollToActiveStepperVerse(liveRef),
        );
      }
    }
  }

  void _pruneCardKeys() {
    _cardKeys.removeWhere(
      (ref, _) =>
          widget.browseVerses.indexWhere((v) => v.reference == ref) == -1,
    );
  }

  /// Automatically scrolls the horizontal verse stepper to center the active verse.
  void _scrollToActiveStepperVerse(String liveRef) {
    if (!_stepperScrollController.hasClients || widget.chapterVerses.isEmpty) {
      return;
    }
    final idx = widget.chapterVerses.indexWhere((v) => v.reference == liveRef);
    if (idx == -1) return;

    // Approximate width per verse button (padding + text + border + gap ~ 36px)
    final targetOffset = (idx * 36.0) - 100.0;
    final clamped = targetOffset.clamp(
      0.0,
      _stepperScrollController.position.maxScrollExtent,
    );
    _stepperScrollController.animateTo(
      clamped,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  /// Reveals [_pendingScrollRef] in the browse list. Fast paths first:
  /// first verse → top, last verse → bottom, otherwise precise
  /// ensureVisible when the card is built; proportional jump + one-frame
  /// refine for far off-screen targets (chapter crossings).
  void _scrollToPending() {
    final ref = _pendingScrollRef;
    if (ref == null || !mounted || !_scrollController.hasClients) return;
    final idx = widget.browseVerses.indexWhere((v) => v.reference == ref);
    if (idx == -1) {
      return; // chapter load still in flight; retried on didUpdateWidget
    }
    void consumeKey() {
      _pendingScrollRef = null;
      // The key entry is consumed; drop it so only the pending target card
      // ever carries a GlobalKey (#73).
      _cardKeys.remove(ref);
    }

    void reveal(BuildContext? ctx) {
      if (ctx == null || !mounted) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: 0.15,
      );
    }

    if (idx == 0) {
      _scrollController.jumpTo(0);
      _pendingScrollRef = null;
      return;
    }
    final ctx = _cardKeys[ref]?.currentContext;
    if (ctx != null) {
      reveal(ctx);
      consumeKey();
      return;
    }
    final count = widget.browseVerses.length;
    if (idx >= count - 1) {
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      _pendingScrollRef = null;
      return;
    }
    // Far off-screen: coarse proportional estimate lands near the target,
    // then the next frame corrects precisely once the card is built. The
    // pending ref stays set through that frame so the rebuilt card is keyed
    // and therefore findable by the refine pass.
    final max = _scrollController.position.maxScrollExtent;
    _scrollController.jumpTo(max * idx / (count - 1));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) reveal(_cardKeys[ref]?.currentContext);
      consumeKey();
    });
  }

  /// Tapping a Strong's number opens the full lexicon sheet locally AND
  /// mirrors a compact spotlight of that word onto the projector — but only
  /// when the tapped verse is the one currently live in interlinear mode.
  /// Tapping the same number again clears the spotlight.
  void _handleStrongsTap(VerseItem verse, String strongsId) {
    showStrongsSheet(
      context,
      strongsId,
      onSelectReference: (reference) => _selectReference(reference),
    );
    final sync = DisplaySyncService.instance;
    final s = sync.state;
    if (s.contentType == ContentType.scripture &&
        s.showInterlinear &&
        s.activeScripture?.reference == verse.reference) {
      sync.toggleActiveStrongs(strongsId);
    }
  }

  /// Selects a reference string (e.g. from the Strong's concordance list) by
  /// resolving it to a full verse, then routing through the normal
  /// verse-chosen flow (updates search field, pushes selection, scrolls).
  Future<void> _selectReference(String reference) async {
    final parsed = BibleEngine.parseReferenceString(reference);
    if (parsed == null) return;
    final text = await BibleEngine.getVerseText(
      reference,
      translation: _effectiveTranslation,
    );
    if (!mounted) return;
    _onVerseChosen(
      VerseItem(
        reference: reference,
        book: parsed.bookMeta.name,
        chapter: parsed.chapter,
        verse: parsed.verseStart,
        text: text,
        translation: _effectiveTranslation,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    DisplaySyncService.instance.addListener(_onDisplaySyncChanged);
  }

  @override
  void dispose() {
    DisplaySyncService.instance.removeListener(_onDisplaySyncChanged);
    _activeScriptureRef.dispose();
    _debounceTimer?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    _stepperScrollController.dispose();
    super.dispose();
  }

  /// Active live-verse reference as a value notifier — the verse list's
  /// builder listens to THIS instead of the whole displaySync, whose
  /// notifications far outnumber reference changes. Together with the
  /// ref-gated listener below this makes a verse change exactly one scoped
  /// rebuild pass instead of two full-view ones.
  final ValueNotifier<String> _activeScriptureRef = ValueNotifier<String>('');

  void _onDisplaySyncChanged() {
    final activeScripture = DisplaySyncService.instance.state.activeScripture;
    final liveRef = activeScripture?.reference ?? '';
    if (liveRef.isNotEmpty && liveRef != _lastAutoScrolledRef) {
      _lastAutoScrolledRef = liveRef;
      _activeScriptureRef.value = liveRef;
      _isSearchMode = false;
      _searchResults = [];
      _isSearching = false;
      _pendingScrollRef = liveRef;
      _searchController.text = liveRef;
      _searchController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: liveRef.length,
      );
      if (mounted) setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _scrollToPending();
        _scrollToActiveStepperVerse(liveRef);
      });
    }
  }

  /// Whether the current translation is the virtual Strong's interlinear.
  bool get _isStrongs => widget.activeTranslation.toUpperCase() == 'KJV S';

  /// For search queries, KJV S maps to KJV.
  String get _effectiveTranslation =>
      _isStrongs ? 'KJV' : widget.activeTranslation.toUpperCase();

  /// Look up interlinear words for a verse (null if not in Strong's mode).
  List<InterlinearWord>? _interlinearFor(VerseItem verse) {
    if (!_isStrongs || widget.interlinearCache == null) return null;
    final key = '${verse.book}|${verse.chapter}|${verse.verse}';
    return widget.interlinearCache![key];
  }

  Future<List<VerseItem>> _runSearch(String query) async {
    final searchSetting = SettingsService.instance.searchTranslation;
    final targetCode = _effectiveTranslation;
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
          _isSearching ||
          _isSearchMode ||
          _strongsResults.isNotEmpty) {
        setState(() {
          _searchResults = [];
          _isSearching = false;
          _isSearchMode = false;
          _strongsResults = [];
        });
      }
      return;
    }

    // Strong's mode has its own search path (lexicon FTS / concordance).
    if (_isStrongsMode) {
      _runStrongsSearch(trimmed);
      return;
    }

    _isSearchMode = true;
    final isDirectRef = BibleEngine.parseReferenceString(trimmed) != null;
    final debounceDuration = isDirectRef
        ? const Duration(milliseconds: 30)
        : const Duration(milliseconds: 100);

    _debounceTimer = Timer(debounceDuration, () async {
      final seq = ++_searchSeq;
      if (mounted) setState(() => _isSearching = true);
      final results = await _runSearch(trimmed);
      if (mounted && seq == _searchSeq) {
        setState(() {
          _searchResults = results;
          _isSearching = false;
        });
        // Hydrate interlinear data for the fresh results so their tiles
        // show Strong's numbers without needing a tap first.
        widget.onResultsHydrate?.call(results);
      }
    });
  }

  /// Strong's-mode search: a "H430"/"G2316" query jumps straight to that
  /// lexicon sheet; anything else runs the FTS definition search.
  void _runStrongsSearch(String query) {
    final seq = ++_searchSeq;
    _isSearchMode = true;
    setState(() {
      _isSearching = true;
      _strongsResults = [];
    });
    final directId = _strongsIdPattern.firstMatch(query);
    if (directId != null) {
      final id = query.toUpperCase();
      _debounceTimer = Timer(const Duration(milliseconds: 30), () async {
        final entry = await BibleInterlinear.lookupStrongs(id);
        if (!mounted || seq != _searchSeq) return;
        setState(() => _isSearching = false);
        if (entry != null) {
          showStrongsSheet(
            context,
            id,
            onSelectReference: (r) => _selectReference(r),
          );
        }
      });
      return;
    }
    _debounceTimer = Timer(const Duration(milliseconds: 120), () async {
      final results = await BibleInterlinear.searchDefinitions(
        query,
        language: switch (widget.testamentFilter) {
          BibleTestamentFilter.ot => 'hebrew',
          BibleTestamentFilter.nt => 'greek',
          _ => null,
        },
      );
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _strongsResults = results;
        _isSearching = false;
      });
    });
  }

  void _toggleStrongsMode() {
    setState(() {
      _isStrongsMode = !_isStrongsMode;
      _isSearchMode = false;
      _isSearching = false;
      _searchResults = [];
      _strongsResults = [];
    });
    final text = _searchController.text.trim();
    if (_isStrongsMode && text.isNotEmpty) {
      _runStrongsSearch(text);
    }
  }

  void _onVerseChosen(VerseItem item) {
    _debounceTimer?.cancel();
    _searchSeq++;
    _isSearchMode = false;
    _searchResults = [];
    _isSearching = false;
    _searchController.text = item.reference;
    _searchController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: item.reference.length,
    );
    _lastAutoScrolledRef = item.reference;
    _pendingScrollRef = item.reference;
    widget.onSelectVerse(item);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToPending();
      _scrollToActiveStepperVerse(item.reference);
    });
    if (mounted) setState(() {});
  }

  /// Enter in the search box: the top-ranked result is the one the operator
  /// wants, so push it to the display immediately. If the debounce hasn't
  /// fired yet (search still in flight), run the search right away and then
  /// select the top hit.
  void _onSearchSubmitted() {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;
    if (_isStrongsMode) {
      // In Strong's mode, Enter opens the first lexicon hit (a direct
      // H/G id search re-runs so the sheet opens even mid-debounce).
      if (_strongsIdPattern.firstMatch(query) != null) {
        _runStrongsSearch(query);
        return;
      }
      if (_strongsResults.isNotEmpty) {
        showStrongsSheet(
          context,
          _strongsResults.first.id,
          onSelectReference: (r) => _selectReference(r),
        );
        return;
      }
      _runStrongsSearch(query);
      return;
    }
    if (_searchResults.isNotEmpty) {
      _onVerseChosen(_searchResults.first);
      return;
    }
    _debounceTimer?.cancel();
    final seq = ++_searchSeq;
    setState(() {
      _isSearching = true;
      _isSearchMode = true;
    });
    _runSearch(query).then((results) {
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _searchResults = results;
        _isSearching = false;
      });
      widget.onResultsHydrate?.call(results);
      if (results.isNotEmpty) {
        _onVerseChosen(results.first);
      }
    });
  }

  void _onTestamentChanged(BibleTestamentFilter filter) {
    if (widget.testamentFilter == filter) return;
    widget.onTestamentFilterChanged(filter);
    final text = _searchController.text.trim();
    // In Strong's mode the testament filter scopes the lexicon search
    // (OT → Hebrew, NT → Greek), so a re-run is always meaningful there.
    if (text.isNotEmpty) {
      _onSearchChanged(text);
    }
  }

  /// Last settled (final) line from Deepgram — shown in the live speech strip.
  String get _latestFinal => widget.transcriptHistory.isNotEmpty
      ? widget.transcriptHistory.last.text
      : '';

  /// Strong's lexicon search results — one tile per Greek/Hebrew entry
  /// (id + transliteration + KJV renderings). Tapping opens the lexicon
  /// sheet, which carries the concordance list.
  Widget _buildStrongsResults(RhemaColors colors) {
    if (_strongsResults.isEmpty && !_isSearching) {
      return Center(
        child: Text(
          'No Strong\'s entries found for "${_searchController.text}"',
          style: OutfitStyle.get(color: colors.textMuted, fontSize: 13),
        ),
      );
    }
    return ListView.separated(
      controller: _scrollController,
      itemCount: _strongsResults.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (ctx, idx) {
        final entry = _strongsResults[idx];
        final langColor = entry.isHebrew
            ? const Color(0xFF4FC3F7)
            : const Color(0xFFEF5350);
        return GlassMorphicCard(
          onTap: () => showStrongsSheet(
            ctx,
            entry.id,
            onSelectReference: (r) => _selectReference(r),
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

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isSearchMode =
        _isSearchMode && _searchController.text.trim().isNotEmpty;
    final displaySync = DisplaySyncService.instance;

    // The top controls (search, filters, dropdown) and speech strips do not
    // depend on displaySync at all. Only the verse list and stepper bar react
    // to the live verse — scoped to a reference-change notifier so display
    // sync notifications that don't change the verse rebuild nothing here.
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
                hintText: _isStrongsMode
                    ? "Search Strong's ('love', 'create', 'H430', 'G2316')..."
                    : "Search scriptures ('John 3:16', 'faith and love', 'Psalm 23')...",
                onChanged: _onSearchChanged,
                onSubmitted: _onSearchSubmitted,
                isLoading: _isSearching,
                fontSize: 13,
              ),
            ),
            const SizedBox(width: 8),

            // Strong's lexicon search toggle — flips the search field
            // between verse search and lexicon/concordance search.
            GlassChip(
              label: 'Strong\'s',
              icon: const Icon(Icons.translate),
              isSelected: _isStrongsMode,
              onTap: _toggleStrongsMode,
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

            // Translation Selector Dropdown (Anchored to top toolbar)
            SizedBox(
              width: 105,
              child: GlassSelect<String>(
                key: translationSelectKey,
                value: widget.activeTranslation.toUpperCase(),
                menuWidth: 260,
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
                    value: 'KJV S',
                    label: 'KJV S',
                    subtitle: 'KJV w/ Strong\'s Numbers',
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

        // Live speech strip (only while the AI mic is listening). Scoped to
        // the interim notifier so per-word ticks don't rebuild the view.
        if (widget.isListening) ...[
          ValueListenableBuilder<String>(
            valueListenable: widget.currentInterim,
            builder: (context, interim, _) => LiveSpeechStrip(
              isListening: widget.isListening,
              finalLine: _latestFinal,
              interim: interim.trim(),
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
          ),
          const SizedBox(height: 8),
        ],

        // Spoken References — detected citations above the verse list.
        SpokenReferencesStrip(
          verses: widget.detectedVerses,
          onSelectVerse: widget.onSelectVerse,
        ),

        // Verse Cards List + Stepper — rebuilt only when the live reference
        // changes (via _activeScriptureRef), not on every displaySync notify.
        Expanded(
          child: ValueListenableBuilder<String>(
            valueListenable: _activeScriptureRef,
            builder: (context, _, _) {
              final activeScripture = displaySync.state.activeScripture;

              return Column(
                children: [
                  Expanded(
                    child: Scrollbar(
                      controller: _scrollController,
                      child: _isStrongsMode && isSearchMode
                          ? _buildStrongsResults(colors)
                          : isSearchMode
                          ? (_searchResults.isEmpty && !_isSearching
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
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(height: 8),
                                    itemBuilder: (ctx, idx) {
                                      final item = _searchResults[idx];
                                      final isLive =
                                          activeScripture?.reference ==
                                          item.reference;
                                      return VerseCard(
                                        verse: item,
                                        isLive: isLive,
                                        onTap: () => _onVerseChosen(item),
                                        onCopy: () => widget.onCopyVerse(item),
                                        interlinearWords: _interlinearFor(item),
                                        onTapStrongs: (id) =>
                                            _handleStrongsTap(item, id),
                                      );
                                    },
                                  ))
                          : ListView.separated(
                              controller: _scrollController,
                              itemCount: widget.browseVerses.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (ctx, idx) {
                                final item = widget.browseVerses[idx];
                                final isLive =
                                    activeScripture?.reference ==
                                    item.reference;
                                final card = VerseCard(
                                  verse: item,
                                  isLive: isLive,
                                  onTap: () => _onVerseChosen(item),
                                  onCopy: () => widget.onCopyVerse(item),
                                  leading: VerseCardLeading.number,
                                  interlinearWords: _interlinearFor(item),
                                  onTapStrongs: (id) =>
                                      _handleStrongsTap(item, id),
                                );
                                // Only the pending scroll target carries a
                                // GlobalKey (#73) — one per verse card made
                                // every rebuild expensive and defeated
                                // element reuse.
                                if (item.reference != _pendingScrollRef) {
                                  return card;
                                }
                                return KeyedSubtree(
                                  key: _cardKeys.putIfAbsent(
                                    item.reference,
                                    () => GlobalKey(),
                                  ),
                                  child: card,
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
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
                                    onTap: () =>
                                        widget.onCopyVerse(activeScripture),
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 140,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.primary.withAlpha(
                                          isHovered ? 65 : 45,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: colors.primary,
                                        ),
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
                                  child: Listener(
                                    onPointerSignal: (pointerSignal) {
                                      if (pointerSignal is PointerScrollEvent &&
                                          _stepperScrollController.hasClients) {
                                        final delta =
                                            pointerSignal.scrollDelta.dy != 0
                                            ? pointerSignal.scrollDelta.dy
                                            : pointerSignal.scrollDelta.dx;
                                        if (delta != 0) {
                                          final newOffset =
                                              (_stepperScrollController.offset +
                                                      delta)
                                                  .clamp(
                                                    0.0,
                                                    _stepperScrollController
                                                        .position
                                                        .maxScrollExtent,
                                                  );
                                          _stepperScrollController.jumpTo(
                                            newOffset,
                                          );
                                        }
                                      }
                                    },
                                    child: ScrollConfiguration(
                                      behavior: ScrollConfiguration.of(context)
                                          .copyWith(
                                            dragDevices: {
                                              PointerDeviceKind.touch,
                                              PointerDeviceKind.mouse,
                                              PointerDeviceKind.trackpad,
                                              PointerDeviceKind.stylus,
                                            },
                                          ),
                                      child: ListView.separated(
                                        controller: _stepperScrollController,
                                        scrollDirection: Axis.horizontal,
                                        physics: const ClampingScrollPhysics(),
                                        itemCount: widget.chapterVerses.length,
                                        separatorBuilder: (_, _) =>
                                            const SizedBox(width: 4),
                                        itemBuilder: (ctx, idx) {
                                          final v = widget.chapterVerses[idx];
                                          final isLive =
                                              activeScripture.reference ==
                                              v.reference;
                                          return HoverBuilder(
                                            builder: (context, isHovered) {
                                              return GestureDetector(
                                                onTap: () => _onVerseChosen(v),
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
                                                        ? colors.border
                                                              .withAlpha(
                                                                context.isDark
                                                                    ? 30
                                                                    : 22,
                                                              )
                                                        : colors.border
                                                              .withAlpha(
                                                                context.isDark
                                                                    ? 15
                                                                    : 10,
                                                              ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                    border: Border.all(
                                                      color: isLive
                                                          ? colors.primary
                                                          : isHovered
                                                          ? colors.border
                                                                .withAlpha(
                                                                  context.isDark
                                                                      ? 50
                                                                      : 40,
                                                                )
                                                          : colors.border
                                                                .withAlpha(
                                                                  context.isDark
                                                                      ? 20
                                                                      : 15,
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
                                                          ? colors
                                                                .scaffoldBackground
                                                          : colors
                                                                .textSecondary,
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
