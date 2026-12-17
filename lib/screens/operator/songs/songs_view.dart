import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../models/models.dart';
import '../../../services/artist_directory.dart';
import '../../../services/display_sync.dart';
import '../../../services/recent_song_searches.dart';
import '../../../services/settings_service.dart';
import '../../../services/song_arrangement_service.dart';
import '../../../services/song_engine.dart';
import '../../../services/song_library_sorter.dart';
import '../../../services/song_search_ranker.dart';
import '../../../services/song_wishlist_service.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';
import '../../../widgets/songs/artist_filter_popover.dart';
import '../../../widgets/songs/new_song_modal.dart';
import '../../../widgets/songs/song_duplicates_modal.dart';
import '../../../widgets/songs/song_sort_popover.dart';
import '../../../widgets/songs/song_wishlist_modal.dart';
import '../../../widgets/songs/song_wishlist_save_action.dart';
import 'song_sections_pane.dart';

class SongsView extends StatefulWidget {
  final SongItem? selectedSong;
  final ValueChanged<SongItem> onSelectSong;
  final VoidCallback onSongAdded;
  final FocusNode? searchFocusNode;

  const SongsView({
    super.key,
    required this.selectedSong,
    required this.onSelectSong,
    required this.onSongAdded,
    this.searchFocusNode,
  });

  @override
  State<SongsView> createState() => SongsViewState();
}

class SongsViewState extends State<SongsView> {
  final TextEditingController _searchController = TextEditingController();
  final SongEngine _songEngine = SongEngine.instance;
  final ScrollController _listController = ScrollController();
  final Map<int, GlobalKey> _tileKeys = {};

  /// Owns arrow-key transport after a slide is fired. Without this, the
  /// search field keeps focus and ←/→ only move its caret.
  final FocusNode _sectionsFocusNode = FocusNode(debugLabel: 'song-sections');

  /// Anchor for the artist-filter popover (the funnel icon button).
  final GlobalKey _filterButtonKey = GlobalKey();

  // Precomputed lyric-match rows per search batch (#27): each visible tile
  // reads its match from here instead of walking every section/line per
  // rebuild on the UI thread.
  final Map<String, LyricMatchResult?> _lyricMatches = {};

  // Narrow sync listener (#26): the view only renders the live song slide,
  // so it rebuilds when that signature changes — not on every 4 Hz
  // DisplaySyncService notification (video progress, transport, etc.).
  late final _SongLiveSelector _songLiveSelector = _SongLiveSelector(
    DisplaySyncService.instance,
  );

  // 'all' | 'custom' | 'mostUsed' | 'recent'
  String _selectedFilter = 'all';

  /// Browse order for the full library, persisted by [SettingsService].
  /// Usage shelves ignore it: their whole point is the usage order.
  SongSortOrder _sortOrder = SettingsService.instance.songSortOrder;
  List<SongItem> _filteredSongs = [];

  /// True while the visible results came from the typo-tolerant fallback.
  /// The list explains that, and a guessed row is never auto-armed.
  bool _searchFuzzy = false;

  /// Row highlighted by Up/Down while [_searchFuzzy] results are showing.
  /// Moving it does not arm the song; Enter arms the highlighted row first.
  int? _fuzzyHighlightIndex;
  int _filterSeq = 0;

  /// Anchor for the sort popover (the compact chip in the shelf-filter row).
  final GlobalKey _sortButtonKey = GlobalKey();

  /// True for the two usage-driven shelves, which order the library by what
  /// the team actually sings instead of alphabetically. A text search on
  /// these shelves still ranks by relevance — see [_filterSongs].
  bool get _isUsageShelf =>
      _selectedFilter == 'mostUsed' || _selectedFilter == 'recent';

  /// Library rows for the active shelf, before any search query.
  List<SongItem> _shelfSongs() {
    final base = _selectedFilter == 'custom'
        ? _songEngine.customSongs
        : _songEngine.songs;
    final filtered = _applyArtistFilter(base);
    if (_isUsageShelf) {
      return _orderByUsage(filtered, byRecency: _selectedFilter == 'recent');
    }
    return SongLibrarySorter.sort(
      songs: filtered,
      order: _sortOrder,
      usageCount: _songEngine.usageCountFor,
      lastUsedAt: _songEngine.lastUsedAtFor,
    );
  }

  /// Usage ordering for the Most Used / Recent shelves.
  ///
  /// Most Used keeps never-fired songs at the tail in library order, so the
  /// shelf is still a browseable library after the familiar head. Recent
  /// drops them: "what have we sung lately" is only ever the fired set.
  List<SongItem> _orderByUsage(
    List<SongItem> songs, {
    required bool byRecency,
  }) {
    int stamp(SongItem s) => byRecency
        ? _songEngine.lastUsedAtFor(s.id)
        : _songEngine.usageCountFor(s.id);

    final used = <SongItem>[];
    final unused = <SongItem>[];
    for (final s in songs) {
      (stamp(s) > 0 ? used : unused).add(s);
    }
    used.sort((a, b) => stamp(b).compareTo(stamp(a)));
    return byRecency ? used : [...used, ...unused];
  }

  /// Pill text for a row on a usage shelf: fire count on Most Used, how long
  /// ago on Recent. The same annotations appear on the full shelves when the
  /// operator sorts by usage, so the order explains itself; null on rows with
  /// no history (or the plain title/artist orders), so the tile hides the pill
  /// rather than printing "×0".
  String? _usageLabelFor(SongItem song) {
    final showCount =
        _selectedFilter == 'mostUsed' ||
        (!_isUsageShelf && _sortOrder == SongSortOrder.mostUsed);
    if (showCount) {
      final count = _songEngine.usageCountFor(song.id);
      return count == 0 ? null : '×$count';
    }
    final showAge =
        _selectedFilter == 'recent' ||
        (!_isUsageShelf && _sortOrder == SongSortOrder.lastSung);
    if (showAge) {
      return formatRelativeAge(_songEngine.lastUsedAtFor(song.id));
    }
    return null;
  }

  /// Tooltip for the usage pill — the full story behind the short label.
  String? _usageTooltipFor(SongItem song) {
    final count = _songEngine.usageCountFor(song.id);
    if (count == 0) return null;
    final age = formatRelativeAge(_songEngine.lastUsedAtFor(song.id));
    final times = count == 1 ? 'Fired once' : 'Fired $count times';
    return age == null ? times : '$times · last $age';
  }

  // --- Artist filter state (see artist-filter plan) ---
  /// Folded artist match keys currently active as filters.
  final Set<String> _activeArtistKeys = {};

  /// Distinct-artist directory, cached on the library list identity (same
  /// pattern as SongEngine's title index) so it rebuilds only on library
  /// change, not per rebuild.
  List<ArtistEntry>? _artistDirectory;
  List<SongItem>? _artistDirectorySource;

  /// Dominant-artist suggestion chip for the current text search
  /// ("Only Frank Edwards (12) →"); null when no suggestion applies.
  ({String name, String matchKey, int count})? _suggestedArtist;

  List<ArtistEntry> _getArtistDirectory() {
    final source = _songEngine.songs;
    if (!identical(_artistDirectorySource, source)) {
      _artistDirectory = ArtistDirectory.buildDirectory([
        ...source,
        ..._songEngine.customSongs,
      ]);
      _artistDirectorySource = source;
    }
    return _artistDirectory!;
  }

  void _toggleArtistFilter(String matchKey) {
    setState(() {
      if (!_activeArtistKeys.remove(matchKey)) {
        _activeArtistKeys.add(matchKey);
      }
      _suggestedArtist = null;
    });
    _filterSongs();
  }

  void _clearArtistFilters() {
    if (_activeArtistKeys.isEmpty) return;
    setState(() {
      _activeArtistKeys.clear();
      _suggestedArtist = null;
    });
    _filterSongs();
  }

  void _showFilterPopover(FilterPopoverMode initialMode) {
    final box = _filterButtonKey.currentContext?.findRenderObject();
    final anchor = box is RenderBox && box.attached
        ? box.localToGlobal(Offset.zero)
        : Offset.zero;
    showArtistFilterPopover(
      context,
      artistFacet: FilterFacet(
        entries: _getArtistDirectory(),
        selectedKeys: _activeArtistKeys,
        onToggle: _toggleArtistFilter,
        onClearAll: _clearArtistFilters,
      ),
      languageFacet: FilterFacet(
        entries: _getLanguageDirectory(),
        selectedKeys: _activeLanguageKeys,
        onToggle: _toggleLanguageFilter,
        onClearAll: _clearLanguageFilters,
      ),
      initialMode: initialMode,
      anchorOffset: anchor,
    );
  }

  // --- Language filter state (same mechanics as artist filter) ---
  final Set<String> _activeLanguageKeys = {};

  /// Language directory, cached on the library list identity — mirrors
  /// [_getArtistDirectory]. Never rebuilt per call: the build scans every
  /// song's lyrics, so an uncached fallback here would re-scan the whole
  /// library each time the popover or a chip needed a label.
  List<ArtistEntry>? _languageDirectory;
  List<SongItem>? _languageDirectorySource;

  List<ArtistEntry> _getLanguageDirectory() {
    final source = _songEngine.songs;
    if (!identical(_languageDirectorySource, source)) {
      _languageDirectory = ArtistDirectory.buildLanguageDirectory([
        ...source,
        ..._songEngine.customSongs,
      ]);
      _languageDirectorySource = source;
    }
    return _languageDirectory!;
  }

  void _toggleLanguageFilter(String matchKey) {
    setState(() {
      if (!_activeLanguageKeys.remove(matchKey)) {
        _activeLanguageKeys.add(matchKey);
      }
      _suggestedArtist = null;
    });
    _filterSongs();
  }

  void _clearLanguageFilters() {
    if (_activeLanguageKeys.isEmpty) return;
    setState(() => _activeLanguageKeys.clear());
    _filterSongs();
  }

  void _showLanguageFilterPopover() =>
      _showFilterPopover(FilterPopoverMode.language);

  /// Display name for a folded language key, from the live directory.
  String _languageNameFor(String key) {
    // Cached directory lookup — this runs per language chip on every build;
    // rebuilding the directory here scanned the whole library's lyrics per
    // chip.
    for (final e in _getLanguageDirectory()) {
      if (e.matchKey == key) return e.name;
    }
    return key;
  }

  /// True when any filter facet is active — drives the funnel badge and
  /// the keyboard "clear all" shortcut.
  bool get _hasAnyFilter =>
      _activeArtistKeys.isNotEmpty || _activeLanguageKeys.isNotEmpty;

  /// Clears every filter facet (artist + language) in one go. Bound to
  /// Ctrl+L and the empty-state "Clear Filters" button.
  void _clearAllFilters() {
    if (!_hasAnyFilter) return;
    setState(() {
      _activeArtistKeys.clear();
      _activeLanguageKeys.clear();
      _suggestedArtist = null;
    });
    _filterSongs();
  }

  /// Public keyboard hook: opens the artist filter popover (Ctrl+Y).
  void openArtistFilter() => _showFilterPopover(FilterPopoverMode.artist);

  /// Public keyboard hook: opens the language filter popover (Ctrl+G).
  void openLanguageFilter() => _showLanguageFilterPopover();

  /// Public keyboard hook: clears all filters (Ctrl+L).
  void clearAllFilters() => _clearAllFilters();

  /// Public keyboard hook: opens duplicate review (Ctrl+D).
  ///
  /// Also reachable from Settings › Songs & Lyrics, which is where it now
  /// lives as a library maintenance task. It is kept here as well because only
  /// this view can re-read and re-filter the shelf on screen after a merge;
  /// the review modal re-scans itself either way.
  void openDuplicateReview() {
    SongDuplicatesModal.show(
      context,
      onMerged: () {
        widget.onSongAdded();
        _filterSongs();
      },
    );
  }

  /// Filtered + ordered copy of [songs] under the active artist AND
  /// language filters.
  List<SongItem> _applyArtistFilter(Iterable<SongItem> songs) {
    if (!_hasAnyFilter) return List<SongItem>.from(songs);
    return songs
        .where(
          (s) =>
              ArtistDirectory.songMatchesArtists(s, _activeArtistKeys) &&
              ArtistDirectory.songMatchesLanguages(s, _activeLanguageKeys),
        )
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _filteredSongs = _shelfSongs();

    // A song restored from the last session is still a metadata-only row:
    // its lyrics live in the extension cache. Without this the section pane
    // opens blank with just the title and a "0" badge until the operator
    // taps the song again.
    final restored = widget.selectedSong;
    if (restored != null && restored.sections.isEmpty) {
      unawaited(_selectSong(restored));
    }

    if (!_songEngine.isLoaded) {
      _songEngine.loadSongsAsync().then((_) {
        if (mounted) {
          _filterSongs();
          // The engine finished loading after the first resolve attempt —
          // give the restored song one more chance now that providers are
          // registered and their content cache is warm.
          final pending = widget.selectedSong;
          if (pending != null && pending.sections.isEmpty) {
            unawaited(_selectSong(pending));
          }
          if (widget.selectedSong == null && _songEngine.songs.isNotEmpty) {
            final activeSongId =
                DisplaySyncService.instance.state.activeSongSlide?.songId;
            final liveSong = activeSongId != null
                ? _songEngine.getSongById(activeSongId)
                : null;
            final toSelect =
                (liveSong != null &&
                    _songEngine.songs.any((s) => s.id == liveSong.id))
                ? liveSong
                : _songEngine.songs.first;
            unawaited(_selectSong(toSelect));
          }
        }
      });
    } else {
      if (widget.selectedSong == null && _filteredSongs.isNotEmpty) {
        final activeSongId =
            DisplaySyncService.instance.state.activeSongSlide?.songId;
        final liveSong = activeSongId != null
            ? _songEngine.getSongById(activeSongId)
            : null;
        final toSelect =
            (liveSong != null && _filteredSongs.any((s) => s.id == liveSong.id))
            ? liveSong
            : _filteredSongs.first;
        unawaited(_selectSong(toSelect));
      }
    }
  }

  /// Moves the highlighted song tile by [delta] (keyboard arrow navigation),
  /// keeping the newly selected tile scrolled into view.
  ///
  /// Close-match results move a visual highlight only; Enter arms it. Exact
  /// results keep the existing behavior of arming as the selection moves.
  void moveSelection(int delta) {
    if (_filteredSongs.isEmpty) return;
    if (_searchFuzzy) {
      final last = _filteredSongs.length - 1;
      final current = (_fuzzyHighlightIndex ?? 0).clamp(0, last);
      final next = (current + delta).clamp(0, last);
      if (next == current) return;
      setState(() => _fuzzyHighlightIndex = next);
      _ensureTileVisible(next);
      return;
    }
    final currentIndex = _filteredSongs.indexWhere(
      (s) => s.id == widget.selectedSong?.id,
    );
    final nextIndex = currentIndex == -1
        ? 0
        : (currentIndex + delta).clamp(0, _filteredSongs.length - 1);
    if (nextIndex == currentIndex) return;
    unawaited(_selectSong(_filteredSongs[nextIndex]));
    _ensureTileVisible(nextIndex);
  }

  /// Enter from the song search field. Close matches are armed on the first
  /// press and fired on the next; exact results keep the one-press behavior.
  void _submitSearch() {
    if (_filteredSongs.isEmpty) return;
    _rememberCurrentSearch();
    if (_searchFuzzy) {
      _armOrFireHighlighted();
      return;
    }
    final selected = widget.selectedSong;
    final song =
        (selected != null && _filteredSongs.any((s) => s.id == selected.id))
        ? selected
        : _filteredSongs.first;
    _projectSongLive(song);
  }

  /// Global Enter while focus is outside the search field with a close-match
  /// result list showing. Returns true when it handled the key.
  bool handleFuzzyEnter() {
    if (!_searchFuzzy || _filteredSongs.isEmpty) return false;
    _armOrFireHighlighted();
    return true;
  }

  void _armOrFireHighlighted() {
    _rememberCurrentSearch();
    final index = (_fuzzyHighlightIndex ?? 0).clamp(
      0,
      _filteredSongs.length - 1,
    );
    final song = _filteredSongs[index];
    if (widget.selectedSong?.id == song.id) {
      unawaited(_projectSongLive(song));
      return;
    }
    unawaited(_selectSong(song));
  }

  /// Esc in the Songs workspace: clear the active query and restore the shelf.
  bool clearSearchFromKeyboard() {
    if (_searchController.text.trim().isEmpty) return false;
    _searchController.clear();
    _filterSongs();
    return true;
  }

  void _ensureTileVisible(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_listController.hasClients) return;
      final tileContext = _tileKeys[index]?.currentContext;
      if (tileContext == null) {
        // Tile not built (far outside viewport) — jump proportionally.
        final position = _listController.position;
        final target =
            (index / _filteredSongs.length) * position.maxScrollExtent;
        _listController.animateTo(
          target.clamp(0.0, position.maxScrollExtent),
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOutCubic,
        );
        return;
      }
      // Minimal-scroll reveal: only move when the tile is clipped.
      final tileBox = tileContext.findRenderObject();
      final viewport = RenderAbstractViewport.of(tileBox);
      if (tileBox is! RenderBox) return;
      final offsetTop = viewport.getOffsetToReveal(tileBox, 0).offset;
      final offsetBottom = viewport.getOffsetToReveal(tileBox, 1.0).offset;
      final current = _listController.offset;
      final extent = _listController.position.viewportDimension;
      double target = current;
      if (offsetTop < current) {
        target = offsetTop;
      } else if (offsetBottom > current + extent) {
        target = offsetBottom;
      }
      if ((target - current).abs() < 0.5) return;
      _listController.animateTo(
        target.clamp(0.0, _listController.position.maxScrollExtent),
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOutCubic,
      );
    });
  }

  /// Opens the sort menu under the compact chip at the end of the shelf row.
  void _showSortPopover() {
    final box = _sortButtonKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached) return;
    showSongSortPopover(
      context,
      selected: _sortOrder,
      anchorOffset: box.localToGlobal(Offset.zero),
      anchorSize: box.size,
      searchActive: _searchController.text.trim().isNotEmpty,
      onSelected: _setSortOrder,
    );
  }

  /// Applies and persists a browse order. A live query keeps its relevance
  /// ranking — the new order is already there when the operator clears it.
  void _setSortOrder(SongSortOrder order) {
    if (_sortOrder == order) return;
    setState(() => _sortOrder = order);
    SettingsService.instance.songSortOrder = order;
    if (_searchController.text.trim().isNotEmpty) return;

    _filterSongs();
    // The list just regrouped under the operator; leaving the old scroll
    // offset would point at a now-unrelated row. Start the new order at the
    // top instead.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_listController.hasClients) return;
      _listController.jumpTo(0);
    });
  }

  /// [followTopResult] is true when the call comes from the search field:
  /// while the user is actively typing, the selection should track the
  /// best-ranked match, not stay parked on a previously chosen song that
  /// merely still matches the query further down the list.
  void _filterSongs({bool followTopResult = false}) {
    // Invalidate any in-flight search as soon as the query changes — including
    // when it becomes empty, otherwise late results can repopulate the list.
    _filterSeq++;
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      setState(() {
        _tileKeys.clear();
        _lyricMatches.clear();
        _suggestedArtist = null;
        _searchFuzzy = false;
        _fuzzyHighlightIndex = null;
        _filteredSongs = _shelfSongs();
      });
      return;
    }

    final seq = ++_filterSeq;
    _songEngine
        .searchSongsAsync(
          query,
          // The usage shelves search the whole library: while the operator is
          // typing, relevance outranks firing history, and narrowing to the
          // fired set would hide the song they are looking for.
          filter: _selectedFilter == 'custom' ? 'custom' : 'all',
          artistKeys: Set.of(_activeArtistKeys),
          languageKeys: Set.of(_activeLanguageKeys),
        )
        .then((result) {
          final results = result.songs;
          if (mounted && seq == _filterSeq) {
            setState(() {
              _tileKeys.clear();
              _filteredSongs = results;
              _searchFuzzy = result.fuzzy;
              _fuzzyHighlightIndex = result.fuzzy && results.isNotEmpty
                  ? 0
                  : null;
              _lyricMatches.clear();
              // Suggestion chip: only for a bare text search (no artist
              // filter yet) with a dominant artist near the top of the
              // ranked head.
              _suggestedArtist = _activeArtistKeys.isEmpty
                  ? ArtistDirectory.dominantArtist(results.take(12).toList())
                  : null;
            });
            if (results.isEmpty) return;
            // A close-match guess is never armed automatically; the keyboard
            // highlight plus Enter arms it deliberately instead.
            if (result.fuzzy) return;
            final selected = widget.selectedSong;
            final selectedInResults =
                selected != null && results.any((s) => s.id == selected.id);
            if (followTopResult || !selectedInResults) {
              unawaited(_selectSong(results.first));
              if (followTopResult) _ensureTileVisible(0);
            }
          }
        });
  }

  /// Active artist + language chips (each dismissible) + "Clear" + the
  /// smart suggestion chip when a dominant artist was detected for the query.
  Widget _buildArtistChipsRow(ChancelColors colors) {
    final directory = {for (final a in _getArtistDirectory()) a.matchKey: a};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_suggestedArtist != null && _activeArtistKeys.isEmpty)
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => _toggleArtistFilter(_suggestedArtist!.matchKey),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: colors.goldPrimary.withAlpha(28),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: colors.goldPrimary.withAlpha(120),
                    width: 1.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 12,
                      color: colors.goldPrimary,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Only ${_suggestedArtist!.name} (${_suggestedArtist!.count})',
                      style: OutfitStyle.get(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: colors.goldPrimary,
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 12,
                      color: colors.goldPrimary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_hasAnyFilter) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final key in _activeArtistKeys)
                _ArtistChip(
                  label: directory[key]?.name ?? key,
                  icon: Icons.person_outline_rounded,
                  onRemove: () => _toggleArtistFilter(key),
                ),
              for (final key in _activeLanguageKeys)
                _ArtistChip(
                  label: _languageNameFor(key),
                  icon: Icons.translate_rounded,
                  onRemove: () => _toggleLanguageFilter(key),
                ),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: _clearAllFilters,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 5,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.close,
                          size: 11,
                          color: colors.roseDanger.withAlpha(200),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          'Clear',
                          style: OutfitStyle.get(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: colors.roseDanger.withAlpha(220),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  /// Artist + language filter names for the wishlist entry. A saved miss keeps
  /// the filter it was found under, so "You Are Good" still says which artist
  /// the operator had in mind.
  String _wishlistContextLabel() {
    if (!_hasAnyFilter) return '';
    final artists = {for (final a in _getArtistDirectory()) a.matchKey: a.name};
    final languages = {
      for (final l in _getLanguageDirectory()) l.matchKey: l.name,
    };
    return [
      for (final key in _activeArtistKeys) artists[key] ?? key,
      for (final key in _activeLanguageKeys) languages[key] ?? key,
    ].join(', ');
  }

  void _openWishlist() => SongWishlistModal.show(context);

  /// Alt+W and the shortcut guide call this: save the live search exactly as
  /// typed, then clear it so the next song name starts from a blank field.
  /// Unlike the visible save action, this path always fires and never needs
  /// a result to be selected or absent.
  Future<void> saveSearchToWishlist() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      GlassSnackbar.show(
        context,
        type: SnackType.info,
        title: 'Nothing to Save',
        message: 'Type the song name you are looking for first.',
      );
      return;
    }

    final wasSaved = SongWishlistService.instance.contains(query);
    final entry = await SongWishlistService.instance.save(
      query,
      context: _wishlistContextLabel(),
    );
    if (!mounted) return;

    if (entry == null) {
      GlassSnackbar.show(
        context,
        type: SnackType.error,
        title: 'Wishlist Not Saved',
        message: 'Could not save "$query". Try again.',
      );
      return;
    }

    _searchController.clear();
    _filterSongs(followTopResult: true);
    GlassSnackbar.show(
      context,
      type: SnackType.success,
      title: wasSaved ? 'Already on the Wishlist' : 'Saved to the Wishlist',
      message: wasSaved
          ? '"$query" was already saved. Tap to open the wishlist.'
          : '"$query" saved and cleared. Tap to open the wishlist.',
      onTap: _openWishlist,
    );
  }

  /// Hands arrow-key transport to the section pane. Called after a slide is
  /// fired from the keyboard so ←/→ no longer belong to the search caret.
  void focusSlideNavigation() {
    if (mounted) _sectionsFocusNode.requestFocus();
  }

  Widget _buildSongListEmptyState(ChancelColors colors) {
    final query = _searchController.text.trim();
    final isCustomTab = _selectedFilter == 'custom';

    if (query.isNotEmpty || _hasAnyFilter) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MediaEmptyState(
              icon: Icons.search_off_rounded,
              title: isCustomTab ? 'No Custom Songs Found' : 'No Songs Found',
              subtitle: _hasAnyFilter
                  ? 'No songs match the active filters${query.isEmpty ? '' : ' for "$query"'}'
                  : 'No matches for "$query"',
            ),
            if (query.isNotEmpty) ...[
              const SizedBox(height: 14),
              SongWishlistSaveAction(
                query: query,
                contextLabel: _wishlistContextLabel(),
                onView: () => SongWishlistModal.show(context),
              ),
            ],
            if (_hasAnyFilter) ...[
              const SizedBox(height: 8),
              GlassButton(
                label: 'Clear Filters',
                icon: const Icon(Icons.filter_alt_off_outlined, size: 14),
                fontSize: 11.5,
                onPressed: _clearAllFilters,
              ),
            ],
          ],
        ),
      );
    }

    // Recent with nothing fired yet is not an empty library — say so, or the
    // shelf reads as "your songs are gone".
    if (_selectedFilter == 'recent') {
      return const MediaEmptyState(
        icon: Icons.history_rounded,
        title: 'Nothing Fired Yet',
        subtitle: 'Songs land here the moment they go live',
      );
    }

    if (isCustomTab) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MediaEmptyState(
            icon: Icons.star_border_rounded,
            title: 'No Custom Songs',
            subtitle: 'Add your own hymns, lyrics, and choruses',
          ),
          const SizedBox(height: 12),
          GlassButton(
            label: 'Add First Song',
            icon: const Icon(Icons.add, size: 14),
            fontSize: 11.5,
            onPressed: () {
              NewSongModal.show(
                context,
                onSongAdded: () {
                  widget.onSongAdded();
                  _filterSongs();
                },
              );
            },
          ),
        ],
      );
    }

    return const MediaEmptyState(
      icon: Icons.music_off_outlined,
      title: 'No Songs in Library',
      subtitle: 'The hymn database is currently empty',
    );
  }

  void _openEditSongModal(SongItem song) {
    NewSongModal.show(
      context,
      existingSong: song,
      onSongAdded: () {
        widget.onSongAdded();
        _filterSongs();
        final updated = _songEngine.getSongById(song.id);
        if (updated != null) {
          widget.onSelectSong(updated);
        }
      },
    );
  }

  void _confirmDeleteSong(SongItem song) {
    showDialog(
      context: context,
      builder: (ctx) => GlassModalShell(
        width: 420,
        maxHeight: 240,
        icon: Icon(
          Icons.delete_outline,
          color: ctx.colors.roseDanger,
          size: 20,
        ),
        title: 'Delete Custom Song',
        subtitle: 'Are you sure you want to remove "${song.title}"?',
        actions: [
          GlassButton(
            label: 'Cancel',
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          const SizedBox(width: 8),
          GlassButton(
            label: 'Delete Song',
            isPrimary: true,
            icon: const Icon(Icons.delete_forever, size: 14),
            onPressed: () {
              Navigator.of(ctx).pop();
              _songEngine.deleteCustomSong(song.id);
              final displaySync = DisplaySyncService.instance;
              if (displaySync.state.activeSongSlide?.songId == song.id) {
                displaySync.toggleLive(false);
              }
              _filterSongs();
              if (widget.selectedSong?.id == song.id) {
                if (_filteredSongs.isNotEmpty) {
                  unawaited(_selectSong(_filteredSongs.first));
                } else if (_songEngine.songs.isNotEmpty) {
                  unawaited(_selectSong(_songEngine.songs.first));
                }
              }
              GlassSnackbar.show(
                context,
                type: SnackType.info,
                title: 'Song Deleted',
                message: '"${song.title}" was removed.',
              );
            },
          ),
        ],
        body: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: Text(
            'This will permanently delete this song from your custom library. Bundled default hymns remain untouched.',
            style: OutfitStyle.get(
              fontSize: 12,
              color: ctx.colors.textSecondary,
              height: 1.4,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _selectSong(SongItem song) async {
    final resolved = await _songEngine.resolveForDisplay(song);
    if (mounted) widget.onSelectSong(resolved);
  }

  Future<void> _projectSongLive(SongItem song) async {
    _rememberCurrentSearch();
    final resolved = await _songEngine.resolveForDisplay(song);
    if (!mounted) return;
    widget.onSelectSong(resolved);
    song = resolved;
    if (song.sections.isEmpty) return;

    final searchQuery = _searchController.text.trim();
    final lyricMatch = searchQuery.isNotEmpty
        ? SongSearchRanker.findBestLyricMatch(song, searchQuery)
        : null;
    final targetIndex =
        (lyricMatch != null && lyricMatch.sectionIndex < song.sections.length)
        ? lyricMatch.sectionIndex
        : 0;

    // Project the first sub-slide of the matched section: a long section
    // paginates, so section != slide.
    final slides = SongArrangementService.instance.slides(
      song,
      maxLinesPerSlide: DisplaySyncService.instance.state.theme.slideLines,
    );
    if (slides.isEmpty) return;
    final firstInSection = slides.indexWhere(
      (s) => s.sectionIndex == targetIndex,
    );

    DisplaySyncService.instance.setLiveSongSlide(
      firstInSection == -1 ? slides.first : slides[firstInSection],
    );
    focusSlideNavigation();
  }

  /// Dismissible banner for [SongEngine.libraryNotice] (library self-heal /
  /// degraded-library states). Amber alert accent via the shared AlertItem
  /// tokens; solid-ish fill so body text stays legible over artwork.
  Widget _buildLibraryNoticeBanner(ChancelColors colors, String message) {
    final accent = AlertItem.colorForStyle('amber');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: accent.withAlpha(30),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withAlpha(110)),
      ),
      child: Row(
        children: [
          Icon(AlertItem.iconForName('info'), size: 16, color: accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12, color: colors.textPrimary),
            ),
          ),
          const SizedBox(width: 4),
          InkWell(
            onTap: () => _songEngine.libraryNotice.value = null,
            child: Icon(Icons.close, size: 16, color: colors.textSecondary),
          ),
        ],
      ),
    );
  }

  /// Offer for songs an extension supplies as lyric-only entries. Accepting
  /// adds them to the library; declining keeps this content revision quiet.
  /// The same offer also lives on the extension card in Settings, so "Not
  /// now" is never a dead end.
  Widget _buildExtensionOfferBanner(
    ChancelColors colors,
    ExtensionLibraryOffer offer,
  ) {
    final songs = offer.count == 1 ? 'a new song' : '${offer.count} new songs';
    final pronoun = offer.count == 1 ? 'it' : 'them';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.primary.withAlpha(24),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.primary.withAlpha(90)),
      ),
      child: Row(
        children: [
          Icon(Icons.playlist_add_rounded, size: 16, color: colors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${offer.extensionName} has $songs not in your library. '
              'Add $pronoun?',
              style: TextStyle(fontSize: 12, color: colors.textPrimary),
            ),
          ),
          TextButton(
            onPressed: () =>
                unawaited(_songEngine.includeExtensionOffer(offer)),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 28),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              'Add all',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: colors.primary,
              ),
            ),
          ),
          TextButton(
            onPressed: () =>
                unawaited(_songEngine.dismissExtensionOffer(offer)),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 28),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              'Not now',
              style: TextStyle(fontSize: 12, color: colors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  void _rememberCurrentSearch() {
    final query = _searchController.text.trim();
    if (query.length >= 2) RecentSongSearches.instance.remember(query);
  }

  void _runRecentSearch(String query) {
    _searchController.text = query;
    _searchController.selection = TextSelection.collapsed(offset: query.length);
    _filterSongs(followTopResult: true);
    widget.searchFocusNode?.requestFocus();
  }

  Widget _buildRecentSearchRow(ChancelColors colors) {
    final queries = RecentSongSearches.instance.queries;
    if (queries.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 32,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.history_rounded, size: 13, color: colors.textMuted),
            const SizedBox(width: 5),
            Text(
              'Recent',
              style: OutfitStyle.get(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: colors.textMuted,
              ),
            ),
            const SizedBox(width: 7),
            for (final query in queries) ...[
              GlassChip(
                label: query,
                isSelected: false,
                onTap: () => _runRecentSearch(query),
              ),
              const SizedBox(width: 6),
            ],
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _listController.dispose();
    _sectionsFocusNode.dispose();
    _songLiveSelector.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // (#80) Build the custom-song lookup once per rebuild instead of running
    // a linear scan for every visible tile.
    final customSongIds = _songEngine.customSongs.map((s) => s.id).toSet();
    // Same-title songs (for example several "Praise" entries) look alike in
    // a list; the tile bolds the artist on those rows to tell them apart.
    final sharedTitleIds = SongLibrarySorter.sharedTitleSongIds(_filteredSongs);

    return ListenableBuilder(
      listenable: Listenable.merge([
        _songLiveSelector,
        _songEngine.libraryNotice,
        _songEngine.extensionOffers,
        SongWishlistService.instance,
        RecentSongSearches.instance,
      ]),
      builder: (context, _) {
        ExtensionLibraryOffer? bannerOffer;
        for (final offer in _songEngine.extensionOffers.value) {
          if (!offer.prompted) {
            bannerOffer = offer;
            break;
          }
        }
        final wishlistQuery = _searchController.text.trim();
        final showWishlistHint =
            wishlistQuery.isNotEmpty &&
            _filteredSongs.isNotEmpty &&
            _filteredSongs.length < 4;
        return Row(
          children: [
            // Song Library
            Expanded(
              flex: 4,
              child: Column(
                children: [
                  // Library self-heal notice (SongEngine.libraryNotice).
                  // Dismissible; services set it, this screen clears it.
                  if (_songEngine.libraryNotice.value != null) ...[
                    _buildLibraryNoticeBanner(
                      colors,
                      _songEngine.libraryNotice.value!,
                    ),
                    const SizedBox(height: 8),
                  ],
                  // New songs an extension supplies as lyric-only entries.
                  // Declined revisions stay reachable from Settings instead.
                  if (bannerOffer != null) ...[
                    _buildExtensionOfferBanner(colors, bannerOffer),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: DebouncedSearchField(
                          controller: _searchController,
                          focusNode: widget.searchFocusNode,
                          hintText: 'Search songs & hymns...',
                          onDebouncedChanged: (_) =>
                              _filterSongs(followTopResult: true),
                          onSubmitted: _submitSearch,
                          debounceMs: 100,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(width: 6),
                      // Artist filter entry point. Subtle while idle; gold
                      // badge dot while any artist filter is active.
                      _ArtistFilterButton(
                        buttonKey: _filterButtonKey,
                        isActive: _activeArtistKeys.isNotEmpty,
                        onTap: () =>
                            _showFilterPopover(FilterPopoverMode.artist),
                      ),
                      const SizedBox(width: 6),
                      _WishlistHeaderButton(
                        count: SongWishlistService.instance.count,
                        onPressed: _openWishlist,
                      ),
                      const SizedBox(width: 6),
                      GlassIconButton(
                        icon: Icons.add,
                        tooltip: 'Add Custom Song',
                        size: 34,
                        iconSize: 18,
                        onPressed: () {
                          NewSongModal.show(
                            context,
                            onSongAdded: () {
                              widget.onSongAdded();
                              _filterSongs();
                            },
                          );
                        },
                      ),
                    ],
                  ),
                  if (_searchController.text.trim().isEmpty &&
                      RecentSongSearches.instance.queries.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _buildRecentSearchRow(colors),
                  ],
                  const SizedBox(height: 8),

                  // Filter Tabs (All / Custom / Most Used / Recent) and the
                  // sort control, on one line, always.
                  //
                  // Most Used and Recent are icon-only: their glyphs were
                  // already distinct and the words were the widest part of the
                  // row. The label survives as a tooltip, and so as the
                  // accessibility name.
                  //
                  // The chip row scrolls rather than wraps. A Wrap was the
                  // previous answer to "these overflow the library column": it
                  // moved the overflow stripes onto a second line, splitting
                  // the operator's shelf filters across two rows exactly when
                  // the screen was tightest. Scrolling degrades instead — at
                  // any ordinary width nothing scrolls and this is visually a
                  // plain Row; only a pathologically narrow column scrolls,
                  // and it can neither wrap nor paint stripes.
                  //
                  // The sort control is pinned to the right edge, outside the
                  // scroll view, so it stays reachable when the chips scroll.
                  // It belongs only to the full shelves: the two usage shelves
                  // own their order, and a sort chip there would either lie or
                  // be a dead control.
                  LayoutBuilder(
                    builder: (context, constraints) {
                      // Keep the current-order word only while the column can
                      // also show every shelf chip without scrolling; below
                      // that the glyph plus tooltip wins the room back for the
                      // filters.
                      final showSortLabel = constraints.maxWidth >= 380;
                      return Row(
                        children: [
                          Expanded(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  GlassChip(
                                    label:
                                        'All Songs (${_songEngine.songs.length})',
                                    isSelected: _selectedFilter == 'all',
                                    onTap: () {
                                      setState(() => _selectedFilter = 'all');
                                      _filterSongs();
                                    },
                                  ),
                                  const SizedBox(width: 6),
                                  GlassChip(
                                    label:
                                        'Custom (${_songEngine.customSongs.length})',
                                    icon: const Icon(Icons.star, size: 12),
                                    isSelected: _selectedFilter == 'custom',
                                    onTap: () {
                                      setState(
                                        () => _selectedFilter = 'custom',
                                      );
                                      _filterSongs();
                                    },
                                  ),
                                  const SizedBox(width: 6),
                                  GlassChip(
                                    label: 'Most Used',
                                    icon: const Icon(
                                      Icons.local_fire_department_rounded,
                                      size: 12,
                                    ),
                                    iconOnly: true,
                                    tooltip: 'Most Used',
                                    isSelected: _selectedFilter == 'mostUsed',
                                    onTap: () {
                                      setState(
                                        () => _selectedFilter = 'mostUsed',
                                      );
                                      _filterSongs();
                                    },
                                  ),
                                  const SizedBox(width: 6),
                                  GlassChip(
                                    label: 'Recent',
                                    icon: const Icon(
                                      Icons.history_rounded,
                                      size: 12,
                                    ),
                                    iconOnly: true,
                                    tooltip: 'Recent',
                                    isSelected: _selectedFilter == 'recent',
                                    onTap: () {
                                      setState(
                                        () => _selectedFilter = 'recent',
                                      );
                                      _filterSongs();
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (!_isUsageShelf) ...[
                            const SizedBox(width: 6),
                            KeyedSubtree(
                              key: _sortButtonKey,
                              child: GlassChip(
                                label: _sortOrder.chipLabel,
                                icon: const Icon(Icons.swap_vert_rounded),
                                iconOnly: !showSortLabel,
                                tooltip: 'Sort songs: ${_sortOrder.label}',
                                isSelected: _sortOrder != SongSortOrder.title,
                                onTap: _showSortPopover,
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 8),

                  // Active artist-filter chips + suggestion chip. The row
                  // only exists while it has content, so idle layout is
                  // unchanged.
                  if (_activeArtistKeys.isNotEmpty || _suggestedArtist != null)
                    _buildArtistChipsRow(colors),
                  if (_activeArtistKeys.isNotEmpty || _suggestedArtist != null)
                    const SizedBox(height: 6),

                  // The typo fallback only runs when nothing matched exactly;
                  // say so instead of letting a guessed row look like a
                  // literal hit.
                  if (_searchFuzzy && _filteredSongs.isNotEmpty) ...[
                    Row(
                      children: [
                        Icon(
                          Icons.spellcheck_rounded,
                          size: 12,
                          color: colors.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'No exact match. Showing close matches. '
                            '\u2191/\u2193 to pick, Enter to arm.',
                            style: OutfitStyle.get(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                  ],

                  // A short result list may still be the wrong song (a cover,
                  // a different artist, a title the library lacks). Keep the
                  // wishlist action in reach while results are visible, not
                  // only in the empty state, and sit it directly on top of
                  // the matches it might replace.
                  if (showWishlistHint) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Not the exact song?',
                            style: OutfitStyle.get(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SongWishlistSaveAction(
                          query: wishlistQuery,
                          contextLabel: _wishlistContextLabel(),
                          compact: true,
                          onView: _openWishlist,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                  ],

                  // Optimized Smooth Scrolling Song List
                  // (#80) Lookup built once per rebuild below — not per tile.
                  Expanded(
                    child: _filteredSongs.isEmpty
                        ? _buildSongListEmptyState(colors)
                        : ListView.builder(
                            itemCount: _filteredSongs.length,
                            controller: _listController,
                            physics: const BouncingScrollPhysics(),
                            itemBuilder: (ctx, idx) {
                              final song = _filteredSongs[idx];
                              final isCustom =
                                  song.id.startsWith('song-custom-') ||
                                  customSongIds.contains(song.id);
                              return SongListTile(
                                key: _tileKeys.putIfAbsent(
                                  idx,
                                  () => GlobalKey(),
                                ),
                                song: song,
                                isSelected: widget.selectedSong?.id == song.id,
                                isHighlighted:
                                    _searchFuzzy && _fuzzyHighlightIndex == idx,
                                disambiguateTitle: sharedTitleIds.contains(
                                  song.id,
                                ),
                                searchQuery: _searchController.text,
                                lyricMatch: _lyricMatches.putIfAbsent(
                                  song.id,
                                  () => SongSearchRanker.findBestLyricMatch(
                                    song,
                                    _searchController.text.trim(),
                                  ),
                                ),
                                onTap: () {
                                  _rememberCurrentSearch();
                                  if (_searchFuzzy) {
                                    setState(() => _fuzzyHighlightIndex = idx);
                                  }
                                  unawaited(_selectSong(song));
                                },
                                onDoubleTap: () => _projectSongLive(song),
                                onFilterArtist: () {
                                  for (final key
                                      in ArtistDirectory.artistMatchKeys(
                                        song.artist,
                                      )) {
                                    if (!_activeArtistKeys.contains(key)) {
                                      _toggleArtistFilter(key);
                                      return;
                                    }
                                  }
                                },
                                onEdit: isCustom
                                    ? () => _openEditSongModal(song)
                                    : null,
                                onDelete: isCustom
                                    ? () => _confirmDeleteSong(song)
                                    : null,
                                usageLabel: _usageLabelFor(song),
                                usageTooltip: _usageTooltipFor(song),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),

            // Song Sections Clicker
            Expanded(
              flex: 6,
              child: widget.selectedSong == null
                  ? const Center(
                      child: MediaEmptyState(
                        icon: Icons.library_music_outlined,
                        title: 'No Song Selected',
                        subtitle:
                            'Select a song from library to view and project slides',
                      ),
                    )
                  : SongSectionsPane(
                      song: widget.selectedSong!,
                      focusNode: _sectionsFocusNode,
                      onEditSong:
                          _songEngine.isCustomSong(widget.selectedSong!.id)
                          ? () => _openEditSongModal(widget.selectedSong!)
                          : null,
                      onDeleteSong:
                          _songEngine.isCustomSong(widget.selectedSong!.id)
                          ? () => _confirmDeleteSong(widget.selectedSong!)
                          : null,
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// Funnel icon button that opens the artist-filter popover. Visually quiet
/// while idle (40% opacity); gains a gold badge dot while any artist filter
/// is active so the open state is visible at a glance.
class _ArtistFilterButton extends StatelessWidget {
  final GlobalKey buttonKey;
  final bool isActive;
  final VoidCallback onTap;

  const _ArtistFilterButton({
    required this.buttonKey,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    return Tooltip(
      message: 'Filter by artist',
      waitDuration: const Duration(milliseconds: 400),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            key: buttonKey,
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: isActive
                  ? colors.goldPrimary.withAlpha(30)
                  : (isDark
                        ? colors.surface.withAlpha(60)
                        : Colors.white.withAlpha(160)),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isActive ? colors.goldPrimary : colors.borderSubtle,
                width: 1.0,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.filter_alt_outlined,
                  size: 16,
                  color: isActive
                      ? colors.goldPrimary
                      : colors.textSecondary.withAlpha(isDark ? 120 : 180),
                ),
                if (isActive)
                  Positioned(
                    top: 5,
                    right: 5,
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: colors.goldPrimary,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(color: colors.goldGlow, blurRadius: 4),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Dismissible chip for one active artist or language filter.
class _ArtistChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onRemove;

  const _ArtistChip({required this.label, this.icon, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onRemove,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: colors.goldPrimary.withAlpha(45),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: colors.goldPrimary, width: 1.0),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 11, color: colors.goldPrimary),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: OutfitStyle.get(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: colors.goldPrimary,
                ),
              ),
              const SizedBox(width: 5),
              Icon(Icons.close, size: 12, color: colors.goldPrimary),
            ],
          ),
        ),
      ),
    );
  }
}

/// ChangeNotifier that forwards only the DisplaySyncService notifications
/// that change what SongsView renders — the live content type, the active
/// song slide (songId / slideIndex) or the Lines Per Slide cap its tiles'
/// multi-part badges are computed from. Everything else (video progress
/// ticks, transport flags, unrelated theme payloads) is swallowed.
class _SongLiveSelector extends ChangeNotifier {
  final DisplaySyncService _sync;
  String _signature = '';

  _SongLiveSelector(this._sync) {
    _sync.addListener(_onSyncChanged);
  }

  void _onSyncChanged() {
    final state = _sync.state;
    final slide = state.activeSongSlide;
    final signature =
        '${state.contentType.name}|${state.isLive}|${slide?.songId}|${slide?.slideIndex}|${state.theme.slideLines}';
    if (signature != _signature) {
      _signature = signature;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _sync.removeListener(_onSyncChanged);
    super.dispose();
  }
}

/// Wishlist entry point beside the song search. Shows the saved-search count
/// inside the button, so the operator can see there is something waiting
/// without opening the list.
class _WishlistHeaderButton extends StatelessWidget {
  final int count;
  final VoidCallback onPressed;

  const _WishlistHeaderButton({required this.count, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return GlassIconButton(
      tooltip: count == 0
          ? 'Song Wishlist\nAlt+W saves the current search'
          : 'Song Wishlist · $count saved ${count == 1 ? 'search' : 'searches'}\nAlt+W saves the current search',
      size: 34,
      onPressed: onPressed,
      iconWidget: SizedBox(
        width: 22,
        height: 22,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Icon(
              count == 0
                  ? Icons.bookmark_border_rounded
                  : Icons.bookmark_rounded,
              size: 18,
              // Neutral glyph, gold count: a gold icon under a gold badge
              // merged into one blob at 34px.
              color: colors.textSecondary,
            ),
            if (count > 0)
              Positioned(
                right: -4,
                top: -4,
                child: Container(
                  width: count > 9 ? 16 : 14,
                  height: 14,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.goldPrimary,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    count > 9 ? '9+' : '$count',
                    textAlign: TextAlign.center,
                    style: OutfitStyle.get(
                      fontSize: 8,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF0A0A0A),
                      height: 1.0,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
