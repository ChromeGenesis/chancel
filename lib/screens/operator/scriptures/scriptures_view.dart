import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../services/bible_engine.dart';
import '../../../services/bible_engine_interlinear.dart';
import '../../../services/extension_service.dart';
import '../../../services/deepgram_live_service.dart';
import '../../../services/display_sync.dart';
import '../../../services/settings_service.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';
import 'live_speech_strip.dart';
import 'scripture_sheets.dart';
import 'spoken_references_strip.dart';
import 'strongs_results_list.dart';
import 'verse_card.dart';
import 'verse_stepper_bar.dart';

/// The search state a chapter resolution interrupted.
///
/// Holds the *result list itself* rather than just the query: Ctrl+Z has to
/// put back the exact hits the operator was reading through. Re-running the
/// query instead would be a different list — ranking shifts with the index,
/// and the filter is part of what made these results these results.
class _ScriptureSearchSnapshot {
  const _ScriptureSearchSnapshot({
    required this.query,
    required this.results,
    required this.strongsResults,
    required this.testamentFilter,
    required this.scrollOffset,
  });

  final String query;
  final List<VerseItem> results;
  final List<StrongsEntry> strongsResults;
  final BibleTestamentFilter testamentFilter;

  /// Viewport offset of the results list, or null when there was no attached
  /// scroll position to measure.
  final double? scrollOffset;
}

/// Merged "Scriptures" workspace: the scripture browser/search is the main
/// surface, with live speech tucked in compactly — a slim transcript strip
/// when listening (expandable to the full session transcript) and a pinned
/// "Spoken References" queue of detected citations above the verse list.
class ScripturesView extends StatefulWidget {
  final String activeTranslation;
  final ValueChanged<String>? onSelectTranslation;

  /// Fired as ↑/↓ move the translation highlight — the operator console
  /// re-renders in the browsed translation (workspace list + Live Monitor)
  /// WITHOUT touching the projector. Distinct from [onSelectTranslation],
  /// which is the explicit commit (Enter / row tap) that does go live.
  final ValueChanged<String>? onBrowseTranslation;
  final ValueChanged<VerseItem> onSelectVerse;
  final VoidCallback onPrevVerse;
  final VoidCallback onNextVerse;

  /// Ensures the live verse's chapter is loaded before the view returns to it.
  final VoidCallback? onReturnToLiveVerse;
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
    this.onBrowseTranslation,
    required this.onSelectVerse,
    required this.onPrevVerse,
    required this.onNextVerse,
    this.onReturnToLiveVerse,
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

  /// True once a search result has been confirmed (row tap, Enter, stepper
  /// arrow) or a live verse has landed — i.e. the list is showing a resolved
  /// CHAPTER, not the filtered output of the search bar.
  ///
  /// The search field keeps displaying the selected verse's reference in that
  /// state, which makes its text look like a pending query. Programmatic
  /// re-evaluations of that text (translation switch, testament filter)
  /// therefore have to know it is display text, not input: re-running it would
  /// flip [_isSearchMode] back on and collapse the chapter to a one-result
  /// search. Set by [_onVerseChosen] / [_onDisplaySyncChanged], cleared only
  /// by a genuine edit in the search field (see [_onSearchChanged]).
  bool _chapterContextResolved = false;

  @visibleForTesting
  bool get hasResolvedChapterContext => _chapterContextResolved;

  /// The search this view walked away from when the operator confirmed a
  /// result and the list resolved onto its chapter. Ctrl+Z restores it.
  ///
  /// Invariant: non-null exactly when the view is parked in a chapter that the
  /// operator reached by confirming a search hit. Three exits clear it, and
  /// each is load-bearing — a stale survivor would yank Ctrl+Z back to an old
  /// search while the operator is busy writing a new one:
  ///  * [_onSearchChanged] on a genuine edit supersedes the abandoned search,
  ///  * [_toggleStrongsMode] changes what the field even searches,
  ///  * [_captureSearchState] runs on every verse confirmation, so browsing a
  ///    chapter by hand is a deliberate exit too.
  ///
  /// Single-shot by design — [undoSearchResolution] consumes it. See that
  /// method for why leaving the key free for native text undo matters here.
  _ScriptureSearchSnapshot? _searchSnapshot;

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

  /// Query that [_searchResults] actually answer.
  ///
  /// Results are no longer torn down on every keystroke (see
  /// [_onSearchChanged]), so a list on screen can belong to text the operator
  /// has already moved past. Anything that *consumes* results — Enter above
  /// all — has to check this first instead of taking `_searchResults.first`.
  String _resultsQuery = '';

  // Variable-interval debounce: a little shorter for direct references (e.g.
  // "John 3:16"), which resolve in 1–2 ms, than for keyword/phrase queries
  // (10–30 ms of FTS). DebouncedSearchField only supports a fixed delay, so we
  // manage this timer manually.
  //
  // Both tiers used to be far tighter (30 ms / 100 ms), which fired a full
  // search cycle on essentially every keystroke while a reference was being
  // typed — and the intermediate prefixes ("rev", "rev 12:") are not
  // references yet, so each one paid the whole FTS path and rebuilt the
  // results list. At ~120 ms the search waits for a natural pause between
  // keys, which is what makes typing a verse address feel smooth again.
  static const Duration _kDirectRefDebounce = Duration(milliseconds: 120);
  static const Duration _kQueryDebounce = Duration(milliseconds: 150);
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

  /// Single source of truth for what ↑/↓ mean on the scripture toolbar.
  ///
  /// Returns true when the GLOBAL hardware-key handler must consume the
  /// event: the menu was closed, so open it on the active translation.
  ///
  /// Returns false when the key must fall through to the open menu's own
  /// Focus node instead. That fall-through is the whole fix for the
  /// "arrow keys skip a translation" bug: Flutter delivers a key to
  /// HardwareKeyboard handlers AND the focus tree independently
  /// (HardwareKeyboard.handleKeyEvent OR-s the two results instead of
  /// short-circuiting), so nudging the highlight here as well advanced it
  /// TWICE per press and made the list oscillate, skipping every other
  /// row. Exactly one owner per keypress.
  ///
  /// Opening deliberately does NOT pre-shift the start index: the first
  /// press must land on the row below the active translation, not one past
  /// it. (The Ctrl+←/→ toolbar cycle wants the opposite and therefore calls
  /// [GlassSelectState.openDropdown] directly with selectNext/selectPrev.)
  bool handleTranslationArrowKey({required bool forward}) {
    if (isTranslationDropdownOpen) return false;
    translationSelectKey.currentState?.openDropdown();
    return true;
  }

  void openTranslationDropdown() {
    translationSelectKey.currentState?.openDropdown();
  }

  /// Cycles the scripture toolbar: Strong's toggle → testament filter
  /// (All → OT → NT) → translation dropdown. Driven by Ctrl+←/→ from the
  /// operator's global key handler ([OperatorScreenState._handleGlobalKeyEvent]).
  /// Returns true when the cycle changed something.
  bool cycleToolbar({required bool forward}) {
    // Strong's mode: ←/​→ toggles it off before the testament moves.
    if (_isStrongsMode) {
      _toggleStrongsMode();
      return true;
    }

    // An already-open translation dropdown participates in the same cycle:
    // ←/→ walk its items; at either end the press is a no-op (the menu
    // stays open for Enter or ↑/↓).
    final select = translationSelectKey.currentState;
    if (select != null && select.isOpen) {
      select.advanceHighlight(forward: forward);
      return true;
    }

    // Testament filter: All → OT → NT (forward), no wrap — pressing past
    // the last slot falls through to the translation dropdown, matching the
    // documented cycle. (A wrap-around here made that branch unreachable.)
    const order = [
      BibleTestamentFilter.all,
      BibleTestamentFilter.ot,
      BibleTestamentFilter.nt,
    ];
    final idx = order.indexOf(widget.testamentFilter);
    final nextIdx = idx + (forward ? 1 : -1);
    if (nextIdx >= 0 && nextIdx < order.length) {
      _onTestamentChanged(order[nextIdx]);
      return true;
    }

    // Past the last testament slot: open the translation dropdown with the
    // highlight just past the current translation, in the cycle direction.
    translationSelectKey.currentState?.openDropdown(
      selectNext: forward,
      selectPrev: !forward,
    );
    return true;
  }

  int _searchSeq = 0;

  @override
  void didUpdateWidget(ScripturesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeTranslation != widget.activeTranslation) {
      // The parent already reloads browseVerses/chapterVerses for the new
      // translation on every change path (browse, commit, settings), so the
      // chapter view needs nothing from here. Re-running the search-bar text
      // is actively wrong once a result is confirmed: that text is the
      // selected verse's reference, and re-evaluating it drops the operator
      // out of the chapter into a single-result search.
      if (!_chapterContextResolved &&
          _searchController.text.trim().isNotEmpty) {
        _onSearchChanged(_searchController.text, userInitiated: false);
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
      _resultsQuery = '';
      _isSearching = false;
      // A live push parks the view in a chapter; the abandoned search must
      // stop being a Ctrl+Z target.
      _searchSnapshot = null;
      _pendingScrollRef = liveRef;
      _searchController.text = liveRef;
      _searchController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: liveRef.length,
      );
      // The list is about to render the chapter around the live verse, so the
      // reference now sitting in the search field is display text.
      _chapterContextResolved = true;
      if (mounted) setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _scrollToPending();
        _scrollToActiveStepperVerse(liveRef);
      });
    }
  }

  List<GlassSelectItem<String>> _translationItems() {
    final codes = <String>{
      ...BibleEngine.offlineTranslations,
      ...ExtensionService.instance.cachedTranslationCodes,
    }.toList()..sort();
    return codes
        .map(
          (code) => GlassSelectItem<String>(
            value: code,
            label: code,
            subtitle: BibleEngine.translationLabel(code),
            badge: BibleEngine.translationKind(code),
          ),
        )
        .toList();
  }

  bool get _isStrongs => widget.activeTranslation.toUpperCase() == 'KJV S';

  /// For search queries, KJV S maps to KJV.
  String get _effectiveTranslation => _isStrongs
      ? 'KJV'
      : BibleEngine.displayTranslationCode(widget.activeTranslation);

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
        : BibleEngine.displayTranslationCode(searchSetting);

    return BibleEngine.searchBible(
      query,
      translation: searchCode,
      targetTranslation: targetCode,
      testament: widget.testamentFilter,
    );
  }

  /// Search-bar evaluation.
  ///
  /// [userInitiated] is true when the operator actually edited the field —
  /// the only event that means the text is a live query again and may
  /// collapse a resolved chapter back into search results. Programmatic
  /// callers (translation switch, testament filter) pass false so a resolved
  /// chapter stays resolved.
  void _onSearchChanged(String query, {bool userInitiated = true}) {
    if (userInitiated) {
      _chapterContextResolved = false;
      // Supersede any search still in flight so it cannot land on the state
      // the operator is typing towards. (The timer below bumps the sequence
      // again when it actually runs; both bumps are needed — this one covers
      // the debounce window, where no new search exists yet.)
      _searchSeq++;
      // The list on screen is deliberately left alone. Clearing it here cost a
      // full rebuild and an empty flash on every keystroke, and the previous
      // tiles are replaced ~120 ms later anyway. [_resultsQuery] keeps Enter
      // from acting on tiles that no longer answer the field.
      // A real edit means the operator has moved on from the search they
      // abandoned, so that search is no longer an undo target. This is also
      // what keeps Ctrl+Z working as text undo while they type: the operator
      // screen only claims the key when a snapshot exists.
      _searchSnapshot = null;
    }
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
          _resultsQuery = '';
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

    _debounceTimer = Timer(
      isDirectRef ? _kDirectRefDebounce : _kQueryDebounce,
      () async {
        final seq = ++_searchSeq;
        // No "searching" setState here on purpose: a verse search finishes in
        // 1–30 ms, so a spinner frame is a repaint the operator never gets
        // value from — and on a low-end GPU a full-window repaint is the most
        // expensive thing per keystroke. The results themselves are the
        // feedback.
        final results = await _runSearch(trimmed);
        if (!mounted || seq != _searchSeq) return;
        _resultsQuery = trimmed;
        // Identical results mean identical tiles: skip the repaint entirely
        // (a cached or repeated query would otherwise redraw the whole list).
        final unchanged = _isSameResults(_searchResults, results);
        if (unchanged && !_isSearching) return;
        setState(() {
          if (!unchanged) _searchResults = results;
          _isSearching = false;
        });
        if (unchanged) return;
        // Hydrate interlinear data for the fresh results so their tiles
        // show Strong's numbers without needing a tap first.
        _hydrateResults(results);
      },
    );
  }

  /// True when [next] would render exactly the tiles already on screen —
  /// same count, same references, same order. Verse text is derived from the
  /// same reference + translation, so the references fully identify a tile.
  static bool _isSameResults(List<VerseItem> current, List<VerseItem> next) {
    if (current.length != next.length) return false;
    for (var i = 0; i < current.length; i++) {
      if (current[i].reference != next[i].reference) return false;
    }
    return true;
  }

  /// Requests interlinear data for the given verses — only when the operator
  /// can actually see it.
  ///
  /// The parent hydrates unconditionally on every result set, which meant an
  /// ordinary KJV/ASV search paid one synchronous SQLite query per result
  /// (≈1 ms each, up to 50 per keystroke) plus a full operator-screen rebuild
  /// when the controller notified — for annotations this view then threw away
  /// (see [_interlinearFor]). In Strong's mode the request is a no-op for
  /// engines/tiles that already hold the words.
  void _hydrateResults(List<VerseItem> verses) {
    if (!_isStrongs) return;
    widget.onResultsHydrate?.call(verses);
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
      // Flipping the mode makes the field a lexicon query again.
      _chapterContextResolved = false;
      // Same reasoning as a fresh edit: switching what the field searches
      // makes the abandoned search unrecoverable-by-accident, so drop it.
      _searchSnapshot = null;
      _isSearchMode = false;
      _isSearching = false;
      _searchResults = [];
      _resultsQuery = '';
      _strongsResults = [];
    });
    final text = _searchController.text.trim();
    if (_isStrongsMode && text.isNotEmpty) {
      _runStrongsSearch(text);
    }
  }

  void _onVerseChosen(VerseItem item) {
    _captureSearchState();
    _debounceTimer?.cancel();
    _searchSeq++;
    // From here on the field shows a reference, not a query: the chapter the
    // parent loads for this verse owns the list.
    _chapterContextResolved = true;
    _isSearchMode = false;
    _searchResults = [];
    _resultsQuery = '';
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

  /// Records the live search state before [_onVerseChosen] replaces it with a
  /// resolved chapter, so Ctrl+Z can put the operator back where they were.
  ///
  /// Only arms when the field genuinely holds a live query. The same method
  /// fires from a chapter card tap and from the stepper, where there is no
  /// search to return to — arming there would hand the operator an undo that
  /// "restores" an empty shell.
  void _captureSearchState() {
    final query = _searchController.text.trim();
    // A results list that no longer answers the field (it survived the edit
    // that superseded it) is not a search worth restoring: Ctrl+Z would put
    // back tiles labelled with a query they were never ranked for.
    if (!_isSearchMode || query.isEmpty || _resultsQuery != query) {
      _searchSnapshot = null;
      return;
    }
    _searchSnapshot = _ScriptureSearchSnapshot(
      query: query,
      // Shallow copies (≤50 verses, ≤20 lexicon entries), so the snapshot
      // cannot be mutated out from under the undo by a later in-place change
      // to the search paths. They only reassign today, but the lists are long
      // lived and a silent corruption here would be near-impossible to spot.
      results: List<VerseItem>.of(_searchResults),
      strongsResults: List<StrongsEntry>.of(_strongsResults),
      testamentFilter: widget.testamentFilter,
      scrollOffset: _scrollController.hasClients
          ? _scrollController.position.pixels
          : null,
    );
  }

  /// Ctrl+Z: put back the search the operator left when they confirmed a
  /// result — the results list, the query, the viewport and the filter they
  /// were searching under.
  ///
  /// View-only on purpose. The chosen verse stays live on the projector:
  /// undoing the operator's glance back at their results must not pull a verse
  /// off air mid-service. The chapter the parent loaded stays loaded too, it
  /// is simply not the list on screen any more.
  ///
  /// Returns false when there is nothing to undo, which is the operator
  /// screen's cue to leave the key to the focused text field's native undo.
  bool undoSearchResolution() {
    final snapshot = _searchSnapshot;
    if (snapshot == null) return false;
    _searchSnapshot = null;
    _debounceTimer?.cancel();
    // Bump the sequence so a search still in flight cannot land on top of the
    // state just restored.
    _searchSeq++;
    _pendingScrollRef = null;
    // The field holds the operator's own query again, so it is live input
    // once more: translation switches and filter changes must re-evaluate it.
    _chapterContextResolved = false;
    _isSearchMode = true;
    _isSearching = false;
    _searchResults = snapshot.results;
    _resultsQuery = snapshot.query;
    _strongsResults = snapshot.strongsResults;
    _searchController.text = snapshot.query;
    // Caret at the end rather than selected: this is a query the operator
    // wrote, and a full selection is the tell of display text, not input.
    _searchController.selection = TextSelection.collapsed(
      offset: snapshot.query.length,
    );
    // Push the filter through the parent directly instead of via
    // _onTestamentChanged: that helper re-evaluates the field text, which is
    // now the restored query, which would throw away the results just restored
    // and re-rank them against a different filter.
    if (snapshot.testamentFilter != widget.testamentFilter) {
      widget.onTestamentFilterChanged(snapshot.testamentFilter);
    }
    setState(() {});
    // The results list re-attaches to the shared scroll controller, and an
    // offset only means something once it has laid out.
    final offset = snapshot.scrollOffset;
    if (offset != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;
        // The restored list is not the list that was measured — a long
        // results list can leave the offset past the end of a short one.
        _scrollController.jumpTo(
          offset.clamp(0.0, _scrollController.position.maxScrollExtent),
        );
      });
    }
    // The interlinear cache is capped and may have evicted these while the
    // chapter was on screen; re-requesting is idempotent.
    _hydrateResults(snapshot.results);
    return true;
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
    // Only tiles that answer the text in the field may be confirmed: results
    // survive the keystrokes that superseded them.
    if (_searchResults.isNotEmpty && _resultsQuery == query) {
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
        _resultsQuery = query;
        _isSearching = false;
      });
      _hydrateResults(results);
      if (results.isNotEmpty) {
        _onVerseChosen(results.first);
      }
    });
  }

  /// Leaves search results and shows the live passage again without firing
  /// anything. The projector keeps the same verse; only the workspace moves.
  void _returnToLiveVerse() {
    final live = DisplaySyncService.instance.liveState.activeScripture;
    if (live == null) return;
    _debounceTimer?.cancel();
    _searchSeq++;
    _isSearchMode = false;
    _searchResults = [];
    _resultsQuery = '';
    _isSearching = false;
    _strongsResults = [];
    _chapterContextResolved = true;
    _searchSnapshot = null;
    _searchController.text = live.reference;
    _searchController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: live.reference.length,
    );
    _lastAutoScrolledRef = live.reference;
    _pendingScrollRef = live.reference;
    widget.onReturnToLiveVerse?.call();
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollToPending();
      _scrollToActiveStepperVerse(live.reference);
    });
  }

  void _onTestamentChanged(BibleTestamentFilter filter) {
    if (widget.testamentFilter == filter) return;
    widget.onTestamentFilterChanged(filter);
    final text = _searchController.text.trim();
    // In Strong's mode the testament filter scopes the lexicon search
    // (OT → Hebrew, NT → Greek), so a re-run is always meaningful there.
    // Otherwise a resolved chapter must survive the filter change too — same
    // reasoning as the translation switch: the field holds a reference, and
    // re-running it would collapse the chapter back to one search hit.
    if (text.isNotEmpty && !_chapterContextResolved) {
      _onSearchChanged(text, userInitiated: false);
    }
  }

  /// Last settled (final) line from Deepgram — shown in the live speech strip.
  String get _latestFinal => widget.transcriptHistory.isNotEmpty
      ? widget.transcriptHistory.last.text
      : '';

  @override
  Widget build(BuildContext context) {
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
            AnimatedBuilder(
              animation: ExtensionService.instance,
              builder: (context, _) => SizedBox(
                width: 105,
                child: GlassSelect<String>(
                  key: translationSelectKey,
                  value: BibleEngine.displayTranslationCode(
                    widget.activeTranslation,
                  ),
                  menuWidth: 260,
                  items: _translationItems(),
                  onHighlightChanged: (val) =>
                      widget.onBrowseTranslation?.call(val),
                  onChanged: (val) {
                    if (val != null && widget.onSelectTranslation != null) {
                      widget.onSelectTranslation!(val);
                    }
                  },
                ),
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
                  if (isSearchMode && activeScripture != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: GlassChip(
                          label:
                              'Back to live verse · ${activeScripture.reference}',
                          icon: const Icon(Icons.my_location_rounded, size: 12),
                          isSelected: true,
                          tooltip: 'Show the live verse in its chapter',
                          onTap: _returnToLiveVerse,
                        ),
                      ),
                    ),
                  Expanded(
                    child: Scrollbar(
                      controller: _scrollController,
                      child: _isStrongsMode && isSearchMode
                          ? StrongsResultsList(
                              results: _strongsResults,
                              scrollController: _scrollController,
                              onSelectReference: _selectReference,
                              query: _searchController.text,
                              isSearching: _isSearching,
                            )
                          : isSearchMode
                          ? (_searchResults.isEmpty && !_isSearching
                                ? Center(
                                    child: Text(
                                      'No matching verses found for "${_searchController.text}"',
                                      style: OutfitStyle.get(
                                        color: context.colors.textMuted,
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
                    VerseStepperBar(
                      activeScripture: activeScripture,
                      chapterVerses: widget.chapterVerses,
                      stepperController: _stepperScrollController,
                      onPrevVerse: widget.onPrevVerse,
                      onNextVerse: widget.onNextVerse,
                      onSelectVerse: _onVerseChosen,
                      onCopyVerse: widget.onCopyVerse,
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
