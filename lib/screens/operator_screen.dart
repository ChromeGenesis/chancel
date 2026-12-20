import 'dart:async' show unawaited;
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../services/alert_scheduler_service.dart';
import '../services/bible_engine.dart';
import '../services/bible_engine_interlinear.dart';
import '../services/companion_service.dart';
import '../services/deepgram_live_service.dart';
import '../services/display_service.dart';
import '../services/display_sync.dart';
import '../services/extension_service.dart';
import '../services/idle_return_service.dart';
import '../services/logger.dart';
import '../services/schedule_tray_service.dart';
import '../services/settings_service.dart';
import '../services/sidebar_layout_service.dart';
import '../services/single_instance_guard.dart';
import '../services/song_arrangement_service.dart';
import '../services/song_engine.dart';
import '../services/speech_citation_controller.dart';
import '../services/theme_service.dart';
import '../widgets/glass/glass_select.dart';
import '../widgets/glass/glass_snackbar.dart';
import '../widgets/keyboard_shortcut_guide.dart';
import '../widgets/sanctuary_background.dart';
import '../widgets/settings/settings_modal.dart';
import '../widgets/settings/settings_search_index.dart';
import '../widgets/shared/lazy_indexed_stack.dart';
import '../widgets/video_thumbnail_worker.dart';

import 'operator/interlinear_controller.dart';
import 'operator/companion/companion_modal.dart';
import 'operator/live_monitor_pane.dart';
import 'operator/media/media_library_view.dart';
import 'operator/operator_header.dart';
import 'operator/operator_window_helper.dart';
import 'operator/order_of_service/order_of_service_view.dart';
import 'operator/scriptures/scriptures_view.dart';
import 'operator/service_deck_view.dart';
import 'operator/sidebar/operator_sidebar.dart';
import 'operator/songs/songs_view.dart';

class OperatorScreen extends StatefulWidget {
  const OperatorScreen({super.key});

  @override
  State<OperatorScreen> createState() => OperatorScreenState();
}

class OperatorScreenState extends State<OperatorScreen> with WindowListener {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  final DisplayService _displayService = DisplayService.instance;
  final SettingsService _settings = SettingsService.instance;
  final SongEngine _songEngine = SongEngine.instance;
  final FocusNode _keyboardFocusNode = FocusNode();
  final FocusNode _scripturesSearchFocusNode = FocusNode();
  final FocusNode _songsSearchFocusNode = FocusNode();
  final FocusNode _serviceDeckSearchFocusNode = FocusNode();
  FocusNode? _mediaActiveSearchFocusNode;

  OperatorWorkspace _activeTab = OperatorWorkspace.scriptures;

  /// The translation the workspace renders. ↑/↓ traversal in the translation
  /// selector moves this so the operator console (verse list + Live Monitor)
  /// updates in real time, while [_committedTranslation] — and therefore the
  /// projector — stays put until Enter commits.
  String _activeTranslation = 'KJV';

  /// The translation actually on air. Only [onSelectTranslation] (Enter or a
  /// row tap) moves this.
  String _committedTranslation = 'KJV';

  /// Non-null while an ↑/↓ traversal is in flight: the translation to restore
  /// on Ctrl+Z. Cleared on commit, so undo never crosses a commit boundary.
  String? _translationBeforeBrowse;

  // Guards against out-of-order async work during rapid arrow traversal:
  // every press kicks off a chapter query, and without a sequence check a
  // slow earlier lookup can land last and repaint the workspace with the
  // translation the operator already arrowed past.
  int _browseLoadSeq = 0;
  int _localPreviewSeq = 0;

  // AI Speech State
  bool _isListening = false;
  int _snackTestIndex = 0;
  bool _extensionUpdateNoticeShown = false;
  // Mic meter + interim transcript tick at 10–30 Hz while listening — kept in
  // ValueNotifiers so only the meter / speech-strip widgets rebuild, never the
  // whole console (root setState here would rebuild all 5 IndexedStack tabs).
  final ValueNotifier<double> _micLevel = ValueNotifier(0.0);
  final List<TranscriptItem> _transcriptHistory = [];
  final ValueNotifier<String> _currentInterim = ValueNotifier('');
  BibleTestamentFilter _aiTestamentFilter = BibleTestamentFilter.all;
  DeepgramLiveService? _liveService;
  // Owns the citation-detection pipeline (rolling window, LLM correction
  // batching, auto-push guards) — see SpeechCitationController.
  late final SpeechCitationController _speechController;

  // Scripture State
  final GlobalKey<ScripturesViewState> _scripturesViewKey =
      GlobalKey<ScripturesViewState>();
  final GlobalKey<SongsViewState> _songsViewKey = GlobalKey<SongsViewState>();
  final GlobalKey<ServiceDeckViewState> _serviceDeckViewKey =
      GlobalKey<ServiceDeckViewState>();
  String _browseBook = 'Genesis';
  int _browseChapter = 1;
  List<VerseItem> _browseVerses = [];
  List<VerseItem> _chapterVerses = [];

  /// The reference the verse pane is currently navigating to, set by
  /// [_loadChapterForVerse] — the single source of truth for "the pane has
  /// already been told about this verse", so [_syncWorkspaceToLiveVerse]
  /// can tell a genuine external change from its own echo.
  String _workspaceRef = '';

  // ── Interlinear (KJV S) ────────────────────────────────────────────
  // Populated when _activeTranslation == 'KJV S'. Maps
  // "book|chapter|verse" → interlinear word list. Capped: every visited
  // chapter used to accumulate word lists forever.
  late final InterlinearController _interlinear = InterlinearController()
    ..addListener(_onInterlinearUpdate);

  bool get _isStrongs => _isStrongsFor(_activeTranslation);

  /// Strong's test for an arbitrary translation, so async work issued for a
  /// specific translation doesn't have to consult the mutable
  /// [_activeTranslation] and can race against it.
  static bool _isStrongsFor(String translation) =>
      translation.toUpperCase() == 'KJV S';

  /// The DB code to query for scripture content — Strong's mode reads the
  /// KJV database and layers interlinear data on top.
  String get _scriptureDbCode => _isStrongs ? 'KJV' : _activeTranslation;

  /// Converts engine [InterlinearWord]s into the payload shape the display
  /// service expects ([InterlinearWordData]).
  List<InterlinearWordData> _interlinearDataOf(List<InterlinearWord> words) =>
      words.map(InterlinearWordData.from).toList();

  // Song State
  SongItem? _selectedSong;

  /// True once the operator has picked a song by hand since the live song last
  /// changed. Gates [_syncWorkspaceToLiveSong]: prep beats automation — an
  /// operator arming the *next* song for a transition must not have the shelf
  /// yanked back every time a cue fires. Live-song changes still drive the
  /// slide transport (see [_advanceSongSlide]), so a pinned shelf costs
  /// nothing but a stale highlight.
  bool _songShelfPinned = false;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    _activeTranslation = BibleEngine.displayTranslationCode(
      _settings.defaultTranslation,
    );
    _committedTranslation = _activeTranslation;
    final activeSongId = _displaySync.state.activeSongSlide?.songId;
    final activeSong = activeSongId != null
        ? _songEngine.getSongById(activeSongId)
        : null;
    _selectedSong =
        activeSong ??
        (_songEngine.songs.isNotEmpty ? _songEngine.songs.first : null);
    _settings.addListener(_onSettingsUpdate);
    _displayService.addListener(_onDisplayServiceUpdate);
    _displaySync.addListener(_onDisplaySyncUpdate);
    ExtensionService.instance.addListener(_onExtensionUpdates);
    // Scripture next/prev needs the workspace's chapter-aware navigation;
    // songs advance through DisplaySyncService directly in the companion.
    CompanionService.instance.bindNavigation(
      onNext: _nextVerse,
      onPrev: _prevVerse,
    );
    // Screen protection: with no operator activity the projector can put the
    // splash back by itself (off unless the operator turns it on in
    // Settings → Projector & Screens).
    unawaited(IdleReturnService.instance.init());
    IdleReturnService.instance.attach();
    // Scheduled alerts must survive the Media tab never being opened this
    // session — the whole point is that nobody has to be at the console.
    unawaited(AlertSchedulerService.instance.init());
    HardwareKeyboard.instance.addHandler(_handleGlobalKeyEvent);
    _speechController = SpeechCitationController(
      getTranslation: () => _activeTranslation,
      getTestamentFilter: () => _aiTestamentFilter,
      isAutoPushEnabled: () => _settings.autoPush,
      getHypothesisThreshold: () => _settings.hypothesisThreshold,
      onDetectedVersesChanged: () {
        if (mounted) setState(() {});
      },
      onAutoPush: _selectVerse,
    );
    _loadInitialScriptures();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final isMaximized = await windowManager.isMaximized();
        if (!isMaximized) {
          await windowManager.maximize();
        }
      } catch (_) {}
    });
  }

  /// Physical display / projector state changed (rescan, target selection,
  /// projector open or closed). The console chrome reads this directly, so it
  /// needs a rebuild.
  void _onDisplayServiceUpdate() {
    if (!mounted) return;
    setState(() {});
  }

  /// Display content changed. The header, Live Monitor, sidebar tray, decks
  /// and order of service all listen to [DisplaySyncService] themselves; the
  /// only console-level state a commit moves is the live song/verse selection,
  /// and those syncs call setState only when the selection actually changes.
  /// The old unconditional setState rebuilt all five workspaces for every
  /// slide change, zoom tick and alert update.
  void _onDisplaySyncUpdate() {
    if (!mounted) return;
    _syncWorkspaceToLiveVerse();
    _syncWorkspaceToLiveSong();
  }

  /// Keeps the Song Lyrics shelf selection on the song the projector is on.
  ///
  /// Same contract as [_syncWorkspaceToLiveVerse], and the same reason: a
  /// song cue pushed from the schedule goes straight to the display service,
  /// so nothing would otherwise tell the shelf that its song changed. This is
  /// a *selection* sync, never a workspace switch — the operator is not
  /// yanked out of the Scriptures tab mid-reading — but it means the moment
  /// they do open Songs (or press →/Page Down to advance slides) the shelf
  /// already holds the song that is on air instead of whatever was last
  /// picked.
  ///
  /// It reads [DisplaySyncService.liveState], not `state`: a rehearsal
  /// preview (F6) must not move the shelf, exactly as it must not move the
  /// verse pane.
  void _syncWorkspaceToLiveSong() {
    final liveSongId = _displaySync.liveState.activeSongSlide?.songId ?? '';
    if (!shouldFollowLiveSong(
      liveSongId,
      _selectedSong?.id,
      pinnedByOperator: _songShelfPinned,
    )) {
      return;
    }
    final song = _songEngine.getSongById(liveSongId);
    if (song == null) return;
    setState(() {
      _selectedSong = song;
      _songShelfPinned = false;
    });
  }

  /// Whether a change to the live song should move the shelf selection.
  ///
  /// Follow when the projector moved to a song the shelf is not already on;
  /// never follow an empty id (a splash/verse is on air — there is no song to
  /// select, and blanking the shelf would leave the operator with nothing
  /// armed for the next song); never follow while the operator has pinned the
  /// shelf by hand, because that selection is a plan, not a stale echo.
  @visibleForTesting
  static bool shouldFollowLiveSong(
    String liveSongId,
    String? shelfSongId, {
    bool pinnedByOperator = false,
  }) => !pinnedByOperator && liveSongId.isNotEmpty && liveSongId != shelfSongId;

  /// Keeps the middle verse pane on the chapter the projector is showing.
  ///
  /// Every in-app selection path (card tap, Enter, stepper arrow, next/prev)
  /// funnels through [_selectVerse], which loads the chapter itself. Cues
  /// fired from the schedule do not: ServiceOrderService pushes straight to
  /// [DisplaySyncService], so with nothing listening here the pane kept
  /// whatever chapter it was last on — Genesis 1 on a fresh session — while
  /// the monitor and projector moved somewhere else entirely.
  ///
  /// Reads [DisplaySyncService.liveState], not `state`: the local browse
  /// overlay can hold a previewed verse, and chasing that would load chapters
  /// for wording the congregation has not been shown yet.
  ///
  /// Compare against [_workspaceRef] rather than re-deriving "is the chapter
  /// the same" — a reference can change within one chapter (the pane already
  /// shows it, so the load is a cheap early-return) and this keeps the
  /// translation-change echoes from [_selectVerse] itself from looping.
  void _syncWorkspaceToLiveVerse() {
    final ref = _displaySync.liveState.activeScripture?.reference ?? '';
    if (!shouldFollowLiveVerse(ref, _workspaceRef)) return;
    unawaited(_loadChapterForVerse(ref));
  }

  /// Whether a change to the live verse should move the verse pane.
  ///
  /// Two cases must NOT follow:
  ///  - [liveRef] is empty — the projector is showing a song/splash/blank, and
  ///    there is no chapter to navigate to. Following would blank the pane.
  ///  - [liveRef] is what the pane is already aligned with — that is our own
  ///    echo coming back through [DisplaySyncService], and following it would
  ///    issue a second, duplicate chapter load for every selection.
  @visibleForTesting
  static bool shouldFollowLiveVerse(String liveRef, String workspaceRef) =>
      liveRef.isNotEmpty && liveRef != workspaceRef;

  /// Rebuilds the workspace when the interlinear cache changes (batch loads
  /// land after the chapter render, hydrate calls come from the view).
  void _onInterlinearUpdate() {
    if (mounted) setState(() {});
  }

  /// One quiet notice per session when a background extension update starts.
  /// The settings gear also carries a dot or ring, so nothing depends on this
  /// snackbar being seen.
  void _onExtensionUpdates() {
    if (!mounted || _extensionUpdateNoticeShown) return;
    final extensions = ExtensionService.instance;
    if (!extensions.isApplyingUpdates) return;
    _extensionUpdateNoticeShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      GlassSnackbar.show(
        context,
        type: SnackType.info,
        title: 'Updating song content',
        message:
            'New extension songs download in the background. '
            'You can keep working.',
        onTap: _openSettingsDialog,
      );
    });
  }

  void _onSettingsUpdate() {
    if (!mounted) return;
    final nextTranslation = BibleEngine.displayTranslationCode(
      _settings.defaultTranslation,
    );
    if (_activeTranslation != nextTranslation) {
      // A settings-driven translation change is a commit, not a browse: it
      // must drop the traversal state so Ctrl+Z can't undo past it.
      _translationBeforeBrowse = null;
      setState(() {
        _activeTranslation = nextTranslation;
        _committedTranslation = nextTranslation;
      });
      _displaySync.clearLocalScripturePreview();
      _loadBrowseChapter();
    } else {
      setState(() {});
    }
  }

  Future<void> _loadInitialScriptures() async {
    final dbCode = _scriptureDbCode;
    // Open the chapter first. Prewarming the search index is a background
    // job; it used to hold the verse pane hostage for 1–2.5 s at launch.
    unawaited(BibleEngine.preWarmTranslations(priority: dbCode));
    await _loadBrowseChapter();
    unawaited(_songEngine.loadSongsAsync());

    // If a verse is already live from previous state, sync it with the active translation
    final live = _displaySync.state.activeScripture;
    if (live != null &&
        _displaySync.state.contentType == ContentType.scripture &&
        BibleEngine.displayTranslationCode(live.translation) !=
            _activeTranslation) {
      await _updateLiveVerseTranslation(live, _activeTranslation);
    }
  }

  @override
  void onWindowClose() async {
    _displaySync.flushPendingSave();
    ScheduleTrayService.instance.flushPendingSave();

    // Hide immediately so UI feels instantaneous to user
    try {
      await windowManager.hide();
    } catch (_) {}

    try {
      await CompanionService.instance.stop().timeout(
        const Duration(milliseconds: 400),
        onTimeout: () {},
      );
    } catch (_) {}

    try {
      if (_displayService.isProjectorActive) {
        await _displayService.closeProjector().timeout(
          const Duration(milliseconds: 300),
          onTimeout: () {},
        );
      }
    } catch (_) {}

    try {
      await _liveService?.stop().timeout(
        const Duration(milliseconds: 200),
        onTimeout: () {},
      );
    } catch (_) {}

    // Kill the search worker isolate: spawned isolates keep the Dart VM
    // (and its SQLite handles) alive after the window is destroyed, which
    // is why the process used to linger invisibly — and why the next
    // launch ended up sharing the DB file with a zombie.
    try {
      SongEngine.instance.shutdownSearchWorker();
    } catch (_) {}

    // Drop the instance lock on the clean-exit path. Without this every quit
    // strands chancel_main.lock and the next launch has to recover it by PID —
    // which is only reliable because _isPidAlive checks the image name.
    // Bounded so a stuck filesystem cannot delay the exit below.
    try {
      await SingleInstanceGuard.release().timeout(
        const Duration(milliseconds: 300),
        onTimeout: () {},
      );
    } catch (_) {}

    // Settings setters write in the background. Wait briefly for any pending
    // write (e.g. the song sort order picked just before quitting) before the
    // hard exit below cuts the platform channel off.
    try {
      await _settings.flushPendingWrites().timeout(
        const Duration(milliseconds: 800),
        onTimeout: () {},
      );
    } catch (_) {}

    await windowManager.destroy();

    // Backstop: with all windows gone nothing should keep the VM alive,
    // but media players and third-party isolates don't always agree —
    // guarantee the process (and its DB handles) actually dies here.
    exit(0);
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    HardwareKeyboard.instance.removeHandler(_handleGlobalKeyEvent);
    _settings.removeListener(_onSettingsUpdate);
    _displayService.removeListener(_onDisplayServiceUpdate);
    _displaySync.removeListener(_onDisplaySyncUpdate);
    ExtensionService.instance.removeListener(_onExtensionUpdates);
    CompanionService.instance.unbindNavigation();
    _interlinear.dispose();
    _liveService?.stop();
    _speechController.dispose();
    _keyboardFocusNode.dispose();
    _scripturesSearchFocusNode.dispose();
    _songsSearchFocusNode.dispose();
    _serviceDeckSearchFocusNode.dispose();

    _micLevel.dispose();
    _currentInterim.dispose();
    super.dispose();
  }

  Future<void> _loadBrowseChapter() async {
    await _refreshBrowseSurface(_activeTranslation);
  }

  /// Back-to-live action from the Scriptures workspace: makes sure the live
  /// verse's chapter is loaded without changing what is on air.
  void _returnToLiveScripture() {
    final live = _displaySync.liveState.activeScripture;
    if (live == null) return;
    unawaited(_loadChapterForVerse(live.reference));
  }

  Future<void> _loadChapterForVerse(String ref) async {
    final parsed = BibleEngine.parseReferenceString(ref);
    if (parsed != null) {
      // Record the intent BEFORE awaiting: the chapter query is async, and a
      // second notification for the same ref arriving while it is in flight
      // must not queue a duplicate load.
      _workspaceRef = ref;
      if (_browseBook == parsed.book && _browseChapter == parsed.chapter) {
        return; // Already viewing this chapter — skip redundant async query and list rebuild
      }
      final dbCode = _scriptureDbCode;
      final seq = ++_browseLoadSeq;
      final verses = await BibleEngine.getChapterVerses(
        parsed.book,
        parsed.chapter,
        translation: dbCode,
      );
      // Same supersession rule as _refreshBrowseSurface: a chapter jump that
      // overlaps an in-flight translation browse must not win the race and
      // repaint the workspace with verses from the wrong translation.
      if (!mounted || seq != _browseLoadSeq) return;
      setState(() {
        _browseBook = parsed.book;
        _browseChapter = parsed.chapter;
        _chapterVerses = verses;
        _browseVerses = verses;
      });
      if (_isStrongs) {
        await _interlinear.loadForVerses(verses);
      }
    }
  }

  /// Fetches [verse] text in [translation], plus Strong's words when [translation]
  /// is `KJV S`. Returns null when the translation could not be resolved (not
  /// bundled offline + no network) — callers must then leave the verse exactly
  /// as it is so the display never shows a bare reference.
  Future<({VerseItem verse, List<InterlinearWordData>? words})?>
  _resolveVerseIn(VerseItem verse, String translation) async {
    final displayTranslation = BibleEngine.displayTranslationCode(translation);
    final isStrongs = displayTranslation == 'KJV S';
    final dbCode = isStrongs ? 'KJV' : displayTranslation;
    final updatedText = await BibleEngine.getVerseText(
      verse.reference,
      translation: dbCode,
    );
    if (BibleEngine.isUnresolvedVerseText(updatedText, verse.reference)) {
      return null;
    }
    final updatedVerse = VerseItem(
      reference: verse.reference,
      book: verse.book,
      chapter: verse.chapter,
      verse: verse.verse,
      text: updatedText,
      translation: displayTranslation,
    );
    if (!isStrongs) return (verse: updatedVerse, words: null);
    final words = await BibleInterlinear.getVerseInterlinear(
      updatedVerse.book,
      updatedVerse.chapter,
      updatedVerse.verse,
    );
    return (verse: updatedVerse, words: _interlinearDataOf(words));
  }

  /// Warns that a translation could not be resolved and nothing moved. Shared
  /// by the browse and commit paths — but only the commit path calls it, since
  /// a warning per arrow press would be a stream of snackbars mid-traversal.
  void _warnTranslationUnavailable(String translation) {
    if (!mounted) return;
    final displayTranslation = BibleEngine.displayTranslationCode(translation);
    GlassSnackbar.show(
      context,
      type: SnackType.warning,
      title: '$displayTranslation unavailable offline',
      message:
          'Kept the live verse in its current translation — check the '
          'network connection or pick a bundled translation.',
    );
  }

  /// Fetches [verse] text in [translation] and updates the display state without
  /// overriding an active non-scripture presentation (e.g. Splash, Song, Video).
  ///
  /// This is the COMMIT path — it reaches the projector. For local-only
  /// previews see [_previewLiveVerseTranslation].
  ///
  /// Returns false when the translation could not be resolved; the live verse
  /// is then left untouched so the projector never shows a bare reference.
  Future<bool> _updateLiveVerseTranslation(
    VerseItem verse,
    String translation,
  ) async {
    final resolved = await _resolveVerseIn(verse, translation);
    if (resolved == null) {
      _warnTranslationUnavailable(translation);
      return false;
    }
    _displaySync.updateActiveScripture(resolved.verse, words: resolved.words);
    return true;
  }

  /// Re-renders the Live Monitor pane in [translation] WITHOUT touching the
  /// projector: [DisplaySyncService.setLocalScripturePreview] layers the verse
  /// over the state the operator console renders, and the broadcast the TV
  /// window listens to is never sent.
  ///
  /// Used by ↑/↓ traversal. Silently keeps the previous text when the
  /// translation can't be resolved — the operator is still moving through the
  /// list and will land on something bundled.
  Future<void> _previewLiveVerseTranslation(
    VerseItem verse,
    String translation,
  ) async {
    final seq = ++_localPreviewSeq;
    final resolved = await _resolveVerseIn(verse, translation);
    // A slower earlier lookup must not overwrite a newer arrow press.
    if (!mounted || seq != _localPreviewSeq) return;
    if (resolved == null) return;
    _displaySync.setLocalScripturePreview(
      resolved.verse,
      words: resolved.words,
    );
  }

  Future<void> _selectVerse(VerseItem verse) async {
    // Pushing a verse puts [_activeTranslation] — which may be a browsed but
    // uncommitted one — on the projector, so the traversal is over. Clear the
    // undo target before any await so Ctrl+Z can't revert across this.
    _translationBeforeBrowse = null;
    _committedTranslation = _activeTranslation;
    _localPreviewSeq++;
    _displaySync.clearLocalScripturePreview();

    VerseItem verseToPush = verse;
    final dbCode = _scriptureDbCode;
    if (BibleEngine.displayTranslationCode(verse.translation) !=
        _activeTranslation) {
      final updatedText = await BibleEngine.getVerseText(
        verse.reference,
        translation: dbCode,
      );
      // Only swap in the active translation when the lookup actually
      // resolved. On failure getVerseText echoes the reference back, which
      // would put "John 3:16" on the projector in place of the verse.
      if (!BibleEngine.isUnresolvedVerseText(updatedText, verse.reference)) {
        verseToPush = VerseItem(
          reference: verse.reference,
          book: verse.book,
          chapter: verse.chapter,
          verse: verse.verse,
          text: updatedText,
          translation: _activeTranslation,
        );
      }
    }
    if (_isStrongs) {
      // Tag with KJV S for display decisions.
      verseToPush = VerseItem(
        reference: verseToPush.reference,
        book: verseToPush.book,
        chapter: verseToPush.chapter,
        verse: verseToPush.verse,
        text: verseToPush.text,
        translation: 'KJV S',
      );
      final words = await BibleInterlinear.getVerseInterlinear(
        verseToPush.book,
        verseToPush.chapter,
        verseToPush.verse,
      );
      final key =
          '${verseToPush.book}|${verseToPush.chapter}|${verseToPush.verse}';
      _interlinear.cache(key, words);
      if (mounted) setState(() {});
      final data = _interlinearDataOf(words);
      await _displaySync.setLiveVerseWithInterlinear(
        verseToPush,
        showInterlinear: true,
        words: data,
      );
    } else {
      _displaySync.setLiveVerse(verseToPush);
    }
    _loadChapterForVerse(verseToPush.reference);
  }

  Future<void> _nextVerse() async {
    final active = _displaySync.state.activeScripture;
    if (active != null) {
      final dbCode = _scriptureDbCode;
      final next = await BibleEngine.getNextVerse(
        active.reference,
        translation: dbCode,
      );
      if (next != null) {
        _selectVerse(next);
      }
    }
  }

  Future<void> _prevVerse() async {
    final active = _displaySync.state.activeScripture;
    if (active != null) {
      final dbCode = _scriptureDbCode;
      final prev = await BibleEngine.getPrevVerse(
        active.reference,
        translation: dbCode,
      );
      if (prev != null) {
        _selectVerse(prev);
      }
    }
  }

  /// ↑/↓ traversal: move the workspace (and the Live Monitor pane) to
  /// [translation] in real time WITHOUT broadcasting to the projector.
  ///
  /// Remember the pre-traversal translation on the first move so Ctrl+Z has
  /// something to restore. A move back onto [_committedTranslation] cancels
  /// the traversal — there is nothing left to preview or undo.
  Future<void> _browseTranslation(String translation) async {
    translation = BibleEngine.displayTranslationCode(translation);
    if (translation == _activeTranslation) return;
    if (translation ==
        BibleEngine.displayTranslationCode(_committedTranslation)) {
      await _undoTranslationBrowse();
      return;
    }
    _translationBeforeBrowse ??= _activeTranslation;
    // The browsed translation is the source of truth for BOTH the workspace
    // and the dropdown, so the dropdown's own preview echo re-enters here.
    // Guarding on the translation itself makes the whole traversal
    // re-entrant-safe without needing the seq numbers below to guess.
    setState(() {
      _activeTranslation = translation;
    });
    await _refreshBrowseSurface(translation);

    // The Live Monitor pane previews the same verse in the browsed
    // translation so the operator can compare wordings without the
    // congregation seeing anything.
    final live = _displaySync.liveState.activeScripture;
    if (live != null) {
      await _previewLiveVerseTranslation(live, translation);
    }
  }

  /// Reloads the workspace for [translation] and ignores any result whose
  /// translation is no longer the browsed one.
  ///
  /// Holding the translation explicitly (rather than letting each load read
  /// [_activeTranslation] for itself) is what stops the snap-back: three
  /// fast presses fire three overlapping chapter queries, and without this
  /// the slowest one wins the race and repaints the workspace with a
  /// translation the operator arrowed past 2–3 clicks ago.
  Future<void> _refreshBrowseSurface(String translation) async {
    final seq = ++_browseLoadSeq;
    final dbCode = _isStrongsFor(translation) ? 'KJV' : translation;
    final verses = await BibleEngine.getChapterVerses(
      _browseBook,
      _browseChapter,
      translation: dbCode,
    );
    // Both conditions matter: the newest request must win, and the workspace
    // must still be showing the translation this load was issued for.
    if (!mounted ||
        seq != _browseLoadSeq ||
        _activeTranslation != translation) {
      return;
    }
    setState(() {
      _browseVerses = verses;
      _chapterVerses = verses;
    });
    if (_isStrongsFor(translation)) {
      await _interlinear.loadForVerses(verses);
    }
  }

  /// Ctrl+Z: abandon an in-flight ↑/↓ traversal and restore the translation
  /// in use before it. A no-op when nothing is being browsed — including
  /// after a commit, since undo must not cross that boundary.
  Future<bool> _undoTranslationBrowse() async {
    final previous = _translationBeforeBrowse;
    if (previous == null) return false;
    _translationBeforeBrowse = null;
    _localPreviewSeq++;
    setState(() {
      _activeTranslation = previous;
    });
    await _refreshBrowseSurface(previous);
    // Drop the overlay so the monitor snaps back to what the projector has
    // actually been showing all along.
    _displaySync.clearLocalScripturePreview();
    return true;
  }

  /// Enter / row tap: COMMIT [newTranslation] to the projector.
  Future<void> _changeTranslation(String newTranslation) async {
    final translation = BibleEngine.displayTranslationCode(newTranslation);
    // Committing ends the traversal — Ctrl+Z must not undo across this.
    _translationBeforeBrowse = null;
    if (BibleEngine.displayTranslationCode(_committedTranslation) ==
        translation) {
      // Already on air in this translation; just drop any browse overlay so
      // the monitor stops showing the previewed wording.
      _localPreviewSeq++;
      _displaySync.clearLocalScripturePreview();
      if (_activeTranslation != translation) {
        setState(() {
          _activeTranslation = translation;
        });
        await _loadBrowseChapter();
      }
      return;
    }
    setState(() {
      _activeTranslation = translation;
      _committedTranslation = translation;
    });
    _settings.defaultTranslation = translation;
    await _loadBrowseChapter();

    // If a verse is currently live or in monitor, update it to the new
    // translation immediately. _updateLiveVerseTranslation already warns
    // the operator when the translation cannot be resolved, so only
    // announce the change when the live verse actually moved.
    // Read from liveState, not state: `state` may still carry a browse
    // overlay, and re-translating a preview back onto itself is a no-op that
    // would silently drop the verse's real provenance.
    final live = _displaySync.liveState.activeScripture;
    var liveVerseUpdated = live == null;
    if (live != null) {
      liveVerseUpdated = await _updateLiveVerseTranslation(live, translation);
    }
    if (mounted && liveVerseUpdated) {
      GlassSnackbar.show(
        context,
        type: SnackType.info,
        title: 'Translation Changed',
        message: 'Active Bible translation set to $translation.',
        duration: const Duration(seconds: 2),
      );
    }
  }

  void _toggleListening() async {
    if (_isListening) {
      // Flip the pill OFF immediately — the recorder + websocket teardown
      // takes a moment and the button shouldn't lag behind the click.
      if (mounted) {
        setState(() {
          _isListening = false;
        });
        _micLevel.value = 0.0;
        _currentInterim.value = '';
      }
      _speechController.cancel();
      await _liveService?.stop();
    } else {
      if (_settings.deepgramApiKey.trim().isEmpty) {
        GlassSnackbar.show(
          context,
          type: SnackType.warning,
          title: 'API Key required',
          message: 'Please add your Deepgram API Key in Settings first.',
        );
        // Straight to Microphone & Speech with the caret in the key field —
        // the operator pressed a mic button, not "browse settings".
        _openSettingsDialog(initialFocus: SettingsFocusTarget.deepgramKey);
        return;
      }

      // Flip the mic pill ON immediately instead of waiting for the
      // Deepgram handshake + mic warm-up — the button should respond the
      // instant it's clicked.
      setState(() => _isListening = true);

      // Pre-warm the ONNX semantic engine in the background while the mic
      // connects, so the first spoken-utterance citation doesn't stall on
      // model load. (Typed search triggers the same load on first use.)
      unawaited(BibleEngine.ensureVectorEngineLoaded());

      _liveService = DeepgramLiveService(
        apiKey: _settings.deepgramApiKey,
        onTranscript: (item) {
          // Deepgram can flush a buffered utterance during stop(); never let
          // it create a citation after the mic pill has been turned off.
          if (!mounted || !_isListening) return;
          setState(() {
            _transcriptHistory.add(item);
            if (_transcriptHistory.length > 80) _transcriptHistory.removeAt(0);
          });
          _speechController.handleTranscript(item.text);
        },
        onInterim: (interim) {
          if (!mounted) return;
          _currentInterim.value = interim;
        },
        onVolume: (lvl) {
          if (mounted) _micLevel.value = lvl;
        },
        onStatus: (st) => Logger.info('Deepgram Status: $st'),
        onError: (err) {
          if (!mounted) return;
          setState(() {
            _isListening = false;
          });
          _micLevel.value = 0.0;
          _currentInterim.value = '';
          GlassSnackbar.show(
            context,
            type: SnackType.error,
            title: 'Speech recognition error',
            message: err,
          );
        },
        onStopped: () {
          if (mounted) {
            setState(() {
              _isListening = false;
            });
            _micLevel.value = 0.0;
            _currentInterim.value = '';
          }
        },
      );

      await _liveService!.start();
      // Roll back the optimistic flip if start() bailed (bad key, no mic
      // permission, connection failure — the error callbacks also reset).
      if (mounted && !_liveService!.isRunning) {
        setState(() => _isListening = false);
      }
    }
  }

  Future<void> _launchProjectorWindow() async {
    if (!mounted) return;
    await OperatorWindowHelper.launchProjectorWindow(context: context);
  }

  /// Opens settings, optionally jumping straight to the pane and field that the
  /// caller opened the dialog for. See [SettingsFocusTarget].
  void _openSettingsDialog({SettingsFocusTarget? initialFocus}) {
    SettingsModal.show(
      context,
      initialFocus: initialFocus,
      onLibraryChanged: _refreshSongLibrary,
      onSaved: (changes) async {
        _translationBeforeBrowse = null;
        setState(() {
          _activeTranslation = _settings.defaultTranslation;
          _committedTranslation = _settings.defaultTranslation;
        });
        _displaySync.clearLocalScripturePreview();
        await _loadBrowseChapter();
        final live = _displaySync.liveState.activeScripture;
        if (live != null) {
          await _updateLiveVerseTranslation(live, _activeTranslation);
        }
        if (mounted) {
          final message = changes.isEmpty
              ? 'All preferences and configurations are up to date.'
              : 'Updated: ${changes.join(', ')}.';

          GlassSnackbar.show(
            context,
            type: SnackType.success,
            title: 'Settings Saved',
            message: message,
            duration: const Duration(seconds: 3),
          );
        }
      },
    );
  }

  /// A duplicate merge can drop or retarget songs, so the Song Lyrics shelf
  /// behind the settings dialog has to re-read the library.
  void _refreshSongLibrary() {
    if (!mounted) return;
    final first = _songEngine.songs.isEmpty ? null : _songEngine.songs.first;
    setState(() => _selectedSong = first);
  }

  /// Toggles the LLM transcript-correction pass from the live strip.
  void _setCorrectionEnabled(bool enabled) {
    _settings.correctionEnabled = enabled;
  }

  void _togglePreview() {
    _displaySync.togglePreview();
    final isPreviewing = _displaySync.previewMode;
    if (mounted) {
      GlassSnackbar.show(
        context,
        type: isPreviewing ? SnackType.info : SnackType.success,
        title: isPreviewing ? 'Preview Mode (F6)' : 'Live Mode Active',
        message: isPreviewing
            ? 'Live monitor previews slides without broadcasting to projector.'
            : 'Display changes are now broadcasting live.',
        duration: const Duration(seconds: 2),
      );
    }
  }

  void _copyVerseToClipboard(VerseItem verse) {
    final translation = BibleEngine.displayTranslationCode(verse.translation);
    Clipboard.setData(
      ClipboardData(text: '${verse.reference} ($translation)\n"${verse.text}"'),
    );
    GlassSnackbar.show(
      context,
      type: SnackType.success,
      title: 'Copied to clipboard',
      message: 'Copied "${verse.reference}" to clipboard',
      duration: const Duration(seconds: 2),
    );
  }

  /// Advances the slide transport by one on whatever song is on air.
  ///
  /// Delegates to [DisplaySyncService.moveSongSlide], which applies the same
  /// maths to the *live* slide rather than to the shelf selection. Firing a
  /// song cue from the schedule (or any other workspace) pushes straight at the
  /// display service, so keying this off [_selectedSong] meant the arrow keys
  /// silently did nothing until the operator walked back to the Songs tab and
  /// re-picked the song. The live slide is the single source of truth for
  /// "what is being projected"; the shelf is only where the operator browses.
  ///
  /// The service writes to its own target, so rehearsal preview (F6) still
  /// scrubs the previewed slide — the browse overlay it layers on top only
  /// ever replaces the scripture, never the active song slide.
  void _advanceSongSlide({required bool forward}) =>
      _displaySync.moveSongSlide(forward ? 1 : -1);

  /// True when the primary focus sits inside a text field — clipboard keys
  /// (Ctrl+C) then belong to the field, never to global shortcuts.
  bool _isEditingText() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText ||
        ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool _handleGlobalKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return false;

    // If a modal dialog/sheet/popup is open, do not intercept keyboard events!
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      return false;
    }
    // A GlassSelect dropdown owns the arrow keys while it is open.
    if (GlassSelect.isAnyDropdownOpen) return false;

    // Esc in Songs clears the active search and returns to the shelf. It runs
    // before the input-focused bail-out so it works while typing.
    if (event.logicalKey == LogicalKeyboardKey.escape &&
        _activeTab == OperatorWorkspace.songs) {
      if (_songsViewKey.currentState?.clearSearchFromKeyboard() ?? false) {
        return true;
      }
    }

    // Alt+Z returns to whatever was live before the current item. Global so
    // it works from every workspace and even while a search field has focus.
    if (HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isControlPressed &&
        event.logicalKey == LogicalKeyboardKey.keyZ) {
      if (_displaySync.canUndoAir) {
        _displaySync.undoAir();
        return true;
      }
      return false;
    }

    // ↑/↓ drive the scripture translation list on the scriptures workspace.
    // This runs BEFORE the isInputFocused bail-out below: that tab parks
    // focus in its single-line search box, where ↑/↓ carry no caret
    // meaning, so swallowing them there made the arrows look dead until
    // the operator happened to click something else first.
    if (_activeTab == OperatorWorkspace.scriptures &&
        !HardwareKeyboard.instance.isControlPressed &&
        (event.logicalKey == LogicalKeyboardKey.arrowDown ||
            event.logicalKey == LogicalKeyboardKey.arrowUp)) {
      // Policies for who owns ↑/↓ live with the view that owns the widget —
      // see ScripturesViewState.handleTranslationArrowKey, which returns
      // false while the menu is open so the key reaches the menu's own
      // Focus node exactly once.
      return _scripturesViewKey.currentState?.handleTranslationArrowKey(
            forward: event.logicalKey == LogicalKeyboardKey.arrowDown,
          ) ??
          false;
    }

    // Check if input/editable field is currently focused across any workspace
    final primaryFocus = FocusManager.instance.primaryFocus;
    final focusContext = primaryFocus?.context;
    final focusWidget = focusContext?.widget;
    final isInputFocused =
        (focusWidget is EditableText ||
            focusWidget is TextField ||
            focusContext?.findAncestorWidgetOfExactType<EditableText>() !=
                null ||
            focusContext?.findAncestorStateOfType<EditableTextState>() !=
                null) ||
        _scripturesSearchFocusNode.hasFocus ||
        _songsSearchFocusNode.hasFocus ||
        _serviceDeckSearchFocusNode.hasFocus ||
        (_mediaActiveSearchFocusNode?.hasFocus ?? false);

    if (isInputFocused) {
      // While typing in the song search box, up/down walks the result tiles
      // (all other navigation keys still reach the text field).
      if (_activeTab == OperatorWorkspace.songs &&
          _songsSearchFocusNode.hasFocus &&
          (event.logicalKey == LogicalKeyboardKey.arrowDown ||
              event.logicalKey == LogicalKeyboardKey.arrowUp)) {
        _songsViewKey.currentState?.moveSelection(
          event.logicalKey == LogicalKeyboardKey.arrowDown ? 1 : -1,
        );
        return true;
      }
      // If typing in any input field, never intercept arrow keys, page keys, or enter
      if (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
          event.logicalKey == LogicalKeyboardKey.arrowRight ||
          event.logicalKey == LogicalKeyboardKey.arrowUp ||
          event.logicalKey == LogicalKeyboardKey.arrowDown ||
          event.logicalKey == LogicalKeyboardKey.pageUp ||
          event.logicalKey == LogicalKeyboardKey.pageDown ||
          event.logicalKey == LogicalKeyboardKey.enter ||
          event.logicalKey == LogicalKeyboardKey.numpadEnter ||
          event.logicalKey == LogicalKeyboardKey.home ||
          event.logicalKey == LogicalKeyboardKey.end) {
        return false;
      }
    }

    if (event.logicalKey == LogicalKeyboardKey.keyF &&
        HardwareKeyboard.instance.isControlPressed) {
      switch (_activeTab) {
        case OperatorWorkspace.scriptures:
          _scripturesSearchFocusNode.requestFocus();
          break;
        case OperatorWorkspace.songs:
          _songsSearchFocusNode.requestFocus();
          break;
        case OperatorWorkspace.serviceDeck:
          _serviceDeckSearchFocusNode.requestFocus();
          break;
        case OperatorWorkspace.media:
          _mediaActiveSearchFocusNode?.requestFocus();
          break;
        case OperatorWorkspace.orderOfService:
          break;
      }
      return true;
    }

    if (event.logicalKey == LogicalKeyboardKey.keyZ &&
        HardwareKeyboard.instance.isControlPressed) {
      // Undo the last thing that moved the operator somewhere they did not
      // choose. The translation traversal is checked first because it is
      // always the more recent action when both are pending — undoing a
      // search from underneath a half-finished ↑/↓ preview would strand it.
      //
      // Both only consume the key when there is genuinely something to undo;
      // otherwise this falls through so the focused text field keeps its own
      // native undo. That is the common case here, since this workspace parks
      // focus in the search box.
      if (_activeTab == OperatorWorkspace.scriptures) {
        if (_translationBeforeBrowse != null) {
          unawaited(_undoTranslationBrowse());
          return true;
        }
        // Back to the results the operator was reading when they confirmed
        // the result that resolved this chapter.
        if (_scripturesViewKey.currentState?.undoSearchResolution() ?? false) {
          return true;
        }
      }
    }

    if (event.logicalKey == LogicalKeyboardKey.keyS &&
        HardwareKeyboard.instance.isControlPressed) {
      _openSettingsDialog();
      return true;
    }

    // Ctrl+B folds the workspace sidebar down to the icon rail — the toggle
    // for operators on a single small desk screen who need the run sheet
    // wide. The drag handle on the sidebar's edge is the pointer route to
    // the same state.
    if (event.logicalKey == LogicalKeyboardKey.keyB &&
        HardwareKeyboard.instance.isControlPressed) {
      SidebarLayoutService.instance.toggleCollapsed();
      return true;
    }

    // Song-library filter shortcuts (only meaningful on the Songs tab):
    // Ctrl+Y artist filter popover, Ctrl+G language filter popover,
    // Ctrl+L clear all filters, Ctrl+D duplicate review. Grouped with Ctrl+F
    // as one-letter mnemonics so the operator never touches the mouse
    // mid-service.
    //
    // Alt+W sits apart because it must work while results are visible: a
    // near miss is still a wishlist entry, and the shortcut clears the query
    // so the next song name starts blank.
    if (HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isControlPressed &&
        _activeTab == OperatorWorkspace.songs &&
        event.logicalKey == LogicalKeyboardKey.keyW) {
      _songsViewKey.currentState?.saveSearchToWishlist();
      return true;
    }

    if (HardwareKeyboard.instance.isControlPressed &&
        _activeTab == OperatorWorkspace.songs) {
      final songsView = _songsViewKey.currentState;
      if (event.logicalKey == LogicalKeyboardKey.keyY) {
        songsView?.openArtistFilter();
        return true;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyG) {
        songsView?.openLanguageFilter();
        return true;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyL) {
        songsView?.clearAllFilters();
        return true;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyD) {
        // Duplicate review moved out of the browse toolbar into Settings ›
        // Songs & Lyrics; this keeps it one keystroke away while working in
        // the library, and only this view can refresh the shelf after a merge.
        songsView?.openDuplicateReview();
        return true;
      }
    }

    if (event.logicalKey == LogicalKeyboardKey.keyM &&
        HardwareKeyboard.instance.isControlPressed) {
      _toggleListening();
      return true;
    }

    if ((event.logicalKey == LogicalKeyboardKey.slash ||
            // Shift turns "/" into "?" on most layouts, and Flutter reports
            // that as `question`; without this the advertised Ctrl+Shift+/
            // binding silently never fires.
            event.logicalKey == LogicalKeyboardKey.question) &&
        HardwareKeyboard.instance.isControlPressed &&
        HardwareKeyboard.instance.isShiftPressed) {
      KeyboardShortcutGuide.show(context);
      return true;
    }

    if (HardwareKeyboard.instance.isControlPressed) {
      final key = event.logicalKey;
      if (key == LogicalKeyboardKey.equal ||
          key == LogicalKeyboardKey.numpadAdd) {
        _displaySync.zoomImage(0.1);
        return true;
      } else if (key == LogicalKeyboardKey.minus ||
          key == LogicalKeyboardKey.numpadSubtract) {
        _displaySync.zoomImage(-0.1);
        return true;
      } else if (key == LogicalKeyboardKey.digit0 ||
          key == LogicalKeyboardKey.numpad0) {
        _displaySync.resetImageZoom();
        return true;
      } else if (_activeTab == OperatorWorkspace.scriptures &&
          key == LogicalKeyboardKey.arrowRight) {
        // Ctrl+→ cycles the scripture toolbar: Strong's → testament (All →
        // OT → NT) → translation dropdown. Opens above the plain-arrow
        // verse navigation so the modifier distinguishes them.
        _scripturesViewKey.currentState?.cycleToolbar(forward: true);
        return true;
      } else if (_activeTab == OperatorWorkspace.scriptures &&
          key == LogicalKeyboardKey.arrowLeft) {
        _scripturesViewKey.currentState?.cycleToolbar(forward: false);
        return true;
      }
    }

    if (event.logicalKey == LogicalKeyboardKey.f4) {
      // SSOT for the splash screen: F4 is the one and only splash key.
      _displaySync.toggleSplash();
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.keyC &&
        HardwareKeyboard.instance.isControlPressed) {
      // SSOT for standby: Ctrl+C works on EVERY workspace — standby, press
      // again for On Air (toggleLive flips isLive and clears black/clear).
      // The single exception is a focused text field, where Ctrl+C belongs
      // to copy/cut (verse copy itself is tap-based, so nothing else
      // competes for this key).
      if (_isEditingText()) return false;
      _displaySync.toggleLive();
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.f5) {
      _launchProjectorWindow();
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.f6) {
      _togglePreview();
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.f7) {
      // F7 = "take me to what's on air": the deliberate counterpart to never
      // switching workspaces implicitly when a cue fires.
      _revealLiveItemInWorkspace();
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.f12) {
      const types = [
        SnackType.info,
        SnackType.success,
        SnackType.warning,
        SnackType.error,
      ];
      final type = types[_snackTestIndex % types.length];
      _snackTestIndex++;
      GlassSnackbar.show(
        context,
        type: type,
        title: 'Test snackbar (F12)',
        message:
            '$type variant — check width, corners and progress bar alignment.',
      );
      return true;
    }

    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      // Close-match results highlight a row without arming it. Enter arms
      // that highlight first (or fires it on the next press) even when focus
      // is outside the search field.
      if (_activeTab == OperatorWorkspace.songs &&
          (_songsViewKey.currentState?.handleFuzzyEnter() ?? false)) {
        return true;
      }
      if (_activeTab == OperatorWorkspace.songs && _selectedSong != null) {
        final song = _selectedSong!;
        if (song.sections.isNotEmpty) {
          final activeSlide = _displaySync.state.activeSongSlide;
          final isCurrentSongLive =
              _displaySync.state.contentType == ContentType.song &&
              activeSlide?.songId == song.id;
          // Flat paginated slides: Enter re-fires the live slide, or the
          // song's first slide when another song is live.
          final slides = SongArrangementService.instance.slides(
            song,
            maxLinesPerSlide: _displaySync.state.theme.slideLines,
          );
          if (slides.isEmpty) return true;
          final slideIndex = isCurrentSongLive
              ? (activeSlide?.slideIndex ?? 0).clamp(0, slides.length - 1)
              : 0;
          _displaySync.setLiveSongSlide(slides[slideIndex]);
          _songsViewKey.currentState?.focusSlideNavigation();
          return true;
        }
      } else if (_activeTab == OperatorWorkspace.scriptures &&
          _chapterVerses.isNotEmpty) {
        final live = _displaySync.state.activeScripture;
        if (live == null) {
          _selectVerse(_chapterVerses.first);
          return true;
        }
      }
      return false;
    } else if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      // Scripture ↑/↓ already returned above (they own the translation list).
      if (_activeTab == OperatorWorkspace.songs) {
        _songsViewKey.currentState?.moveSelection(1);
        return true;
      }
    } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      if (_activeTab == OperatorWorkspace.songs) {
        _songsViewKey.currentState?.moveSelection(-1);
        return true;
      }
    } else if (event.logicalKey == LogicalKeyboardKey.arrowRight ||
        event.logicalKey == LogicalKeyboardKey.pageDown) {
      if (_activeTab == OperatorWorkspace.songs) {
        _advanceSongSlide(forward: true);
        return true;
      } else if (_activeTab == OperatorWorkspace.scriptures) {
        _nextVerse();
        return true;
      }
    } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
        event.logicalKey == LogicalKeyboardKey.pageUp) {
      if (_activeTab == OperatorWorkspace.songs) {
        _advanceSongSlide(forward: false);
        return true;
      } else if (_activeTab == OperatorWorkspace.scriptures) {
        _prevVerse();
        return true;
      }
    }

    return false;
  }

  /// Brings the item that is on air into its own workspace (F7, or the hover
  /// action on a live schedule cue).
  ///
  /// This is the explicit half of the navigation policy: firing a cue never
  /// switches workspaces, so the operator keeps their context, and *this* is
  /// how they opt into the item's own tooling — advance its slides, edit it,
  /// or drop a bound overlay on it. One deliberate key instead of an implicit
  /// jump they cannot predict.
  void _revealLiveItemInWorkspace() {
    final state = _displaySync.liveState;
    final target = revealTargetFor(state.contentType);

    // A song has to be resolved to a library entry before the shelf can hold
    // it; every other workspace is a pure destination.
    if (state.contentType == ContentType.song) {
      final songId = state.activeSongSlide?.songId ?? '';
      final song = songId.isEmpty ? null : _songEngine.getSongById(songId);
      if (song == null) return;
      setState(() {
        _selectedSong = song;
        // Revealing the live song is an explicit request for it, so it clears
        // any hand-picked selection.
        _songShelfPinned = false;
      });
    }

    _selectWorkspaceTab(target.workspace);
    final subTab = target.serviceDeckTab;
    if (subTab != null) {
      // The deck keeps its own sub-tab state, so revealing the workspace alone
      // would drop the operator on whichever tab they last used — the splash
      // tab, for a live countdown. The workspace may be building for the
      // first time (lazy tabs), so wait one frame before talking to it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _serviceDeckViewKey.currentState?.selectTab(subTab);
      });
    }
  }

  /// Where the live content's own tooling lives: the workspace to open, plus
  /// the Service Deck sub-tab when the deck hosts it. Pure, so the reveal
  /// policy can be pinned without pumping the whole console.
  ///
  /// Countdowns and branding both live in the Service Deck (its countdowns and
  /// splash tabs); announcements and full-bleed photos/videos share the Media
  /// workspace.
  @visibleForTesting
  static ({OperatorWorkspace workspace, ServiceDeckTab? serviceDeckTab})
  revealTargetFor(ContentType type) => switch (type) {
    ContentType.scripture => (
      workspace: OperatorWorkspace.scriptures,
      serviceDeckTab: null,
    ),
    ContentType.song => (
      workspace: OperatorWorkspace.songs,
      serviceDeckTab: null,
    ),
    ContentType.countdown => (
      workspace: OperatorWorkspace.serviceDeck,
      serviceDeckTab: ServiceDeckTab.countdowns,
    ),
    ContentType.splash => (
      workspace: OperatorWorkspace.serviceDeck,
      serviceDeckTab: ServiceDeckTab.templates,
    ),
    ContentType.media || ContentType.photo || ContentType.video => (
      workspace: OperatorWorkspace.media,
      serviceDeckTab: null,
    ),
  };

  void _selectWorkspaceTab(OperatorWorkspace tab) {
    if (_activeTab != tab) {
      setState(() => _activeTab = tab);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      switch (tab) {
        case OperatorWorkspace.scriptures:
          _scripturesSearchFocusNode.requestFocus();
          break;
        case OperatorWorkspace.songs:
          _songsSearchFocusNode.requestFocus();
          break;
        case OperatorWorkspace.serviceDeck:
          _serviceDeckSearchFocusNode.requestFocus();
          break;
        case OperatorWorkspace.media:
          _mediaActiveSearchFocusNode?.requestFocus();
          break;
        case OperatorWorkspace.orderOfService:
          break;
      }
    });
  }

  Widget _buildCenterWorkspace() {
    return LazyIndexedStack(
      index: _activeTab.index,
      children: [
        ScripturesView(
          key: _scripturesViewKey,
          activeTranslation: _activeTranslation,
          onSelectTranslation: _changeTranslation,
          onBrowseTranslation: _browseTranslation,
          searchFocusNode: _scripturesSearchFocusNode,
          onSelectVerse: _selectVerse,
          onPrevVerse: _prevVerse,
          onNextVerse: _nextVerse,
          onReturnToLiveVerse: _returnToLiveScripture,
          browseVerses: _browseVerses,
          chapterVerses: _chapterVerses,
          onCopyVerse: _copyVerseToClipboard,
          isListening: _isListening,
          autoPush: _settings.autoPush,
          onAutoPushChanged: (val) => _settings.autoPush = val,
          transcriptHistory: _transcriptHistory,
          currentInterim: _currentInterim,
          detectedVerses: _speechController.detectedVerses,
          testamentFilter: _aiTestamentFilter,
          onTestamentFilterChanged: (filter) {
            setState(() => _aiTestamentFilter = filter);
          },
          correctionEnabled: _settings.correctionEnabled,
          correctionBusy: _speechController.correctionBusy,
          correctionRaw: _speechController.lastCorrectedRaw,
          correctionText: _speechController.lastCorrectedText,
          onCorrectionChanged: _setCorrectionEnabled,
          correctionKeyConfigured: _settings.correctionApiKey.trim().isNotEmpty,
          interlinearCache: _isStrongs ? _interlinear.asMap : null,
          onResultsHydrate: _interlinear.hydrateResults,
        ),
        SongsView(
          key: _songsViewKey,
          selectedSong: _selectedSong,
          searchFocusNode: _songsSearchFocusNode,
          onSelectSong: (song) {
            // Same id is not a no-op: extension rows resolve their lyrics
            // after selection, and dropping that copy leaves the pane blank
            // until the operator switches songs and comes back.
            if (!SongEngine.shouldAdoptSelection(_selectedSong, song)) return;
            setState(() {
              _selectedSong = song;
              // A hand-picked song is a decision; the live-follow rule must
              // not overrule it on the next cue.
              _songShelfPinned = true;
            });
          },
          onSongAdded: () {
            setState(() {
              _selectedSong = _songEngine.songs.isNotEmpty
                  ? _songEngine.songs.first
                  : null;
            });
          },
        ),
        ServiceDeckView(
          key: _serviceDeckViewKey,
          onRefresh: () => setState(() {}),
          searchFocusNode: _serviceDeckSearchFocusNode,
        ),
        MediaLibraryView(
          onRefresh: () => setState(() {}),
          onActiveSearchFocusChanged: (node) =>
              _mediaActiveSearchFocusNode = node,
        ),
        OrderOfServiceView(
          onRefresh: () => setState(() {}),
          // Only the active tab may bind Enter/Space/PageUp/PageDown — an
          // always-focused run-sheet fired schedule cues from other tabs.
          isActive: _activeTab == OperatorWorkspace.orderOfService,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: SanctuaryBackground(
        child: Stack(
          children: [
            Column(
              children: [
                // 1. Top Master Broadcast Bar (Glassmorphic Header)
                OperatorHeader(
                  isListening: _isListening,
                  audioLevel: _micLevel,
                  onToggleListening: _toggleListening,
                  onLaunchProjector: _launchProjectorWindow,
                  isProjectorActive: _displayService.isProjectorActive,
                  onOpenCompanion: () => CompanionModal.show(context),
                  onOpenSettings: _openSettingsDialog,
                  onShowShortcuts: () => KeyboardShortcutGuide.show(context),
                ),

                // 2. Main Studio Content Area (3-Column Layout)
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Left Navigation Sidebar
                      OperatorSidebar(
                        activeTab: _activeTab,
                        onSelectTab: _selectWorkspaceTab,
                        onRevealLiveItem: _revealLiveItemInWorkspace,
                        isMultiScreen: _displayService.isMultiScreen,
                        availableDisplays: _displayService.displays,
                        selectedDisplay: _displayService.selectedDisplay,
                        onSelectDisplay: (d) =>
                            _displayService.selectDisplay(d),
                        onRescanDisplays: () =>
                            _displayService.refreshDisplays(),
                      ),

                      // Center Active Workspace Tab
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(14.0),
                          child: _buildCenterWorkspace(),
                        ),
                      ),

                      // Right Live Confidence Monitor & Styling Panel
                      LiveMonitorPane(
                        onPrevVerse: _prevVerse,
                        onNextVerse: _nextVerse,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Positioned(
              bottom: 0,
              right: 0,
              child: VideoThumbnailWorker(),
            ),
          ],
        ),
      ),
    );
  }
}
