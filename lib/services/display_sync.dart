import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import 'air_history.dart';
import 'bible_engine_interlinear.dart';
import 'logger.dart';
import 'media_engine.dart';
import 'display_service.dart';
import 'settings_service.dart';
import 'song_arrangement_service.dart';
import 'song_engine.dart';
import 'splash_motion_preferences.dart';
import 'splash_templates.dart';

class DisplaySyncService extends ChangeNotifier {
  static final DisplaySyncService instance = DisplaySyncService._();

  static const String _storageKey = 'chancel_display_state';
  static const Duration _persistDelay = Duration(milliseconds: 800);
  Timer? _persistTimer;
  DisplayState _state = DisplayState();

  // ── Preview-only mode ──────────────────────────────────────────────────
  // When active, every display action writes to [_previewState] instead of
  // [_state], and nothing persists or broadcasts — the projector is untouched
  // while the operator previews slides in the Live Monitor pane.
  bool _previewMode = false;
  DisplayState _previewState = DisplayState();

  /// Monotonically increasing counter that bumps on every live-state mutation.
  /// Sub-windows compare this cheap integer instead of full JSON serialization
  /// to detect whether the state has changed since their last poll.
  int _stateGeneration = 0;
  int get stateGeneration => _stateGeneration;

  /// Live video transport position (~4 Hz from the projector). Kept OUT of
  /// [DisplayState] on purpose: routing progress ticks through a commit would
  /// copyWith + bump the generation + notifyListeners + broadcast JSON 4×/s,
  /// rebuilding the entire operator window to move a scrubber. Transport
  /// widgets listen to this notifier directly instead.
  final ValueNotifier<VideoProgress> videoProgress = ValueNotifier(
    const VideoProgress(),
  );

  bool get previewMode => _previewMode;

  // ── Air history ────────────────────────────────────────────────────────
  /// Bounded stack of what was live before the current item. It exists for
  /// the one mistake every operator makes eventually: the wrong song, verse,
  /// photo or cue reaches the screen mid-service.
  final AirHistory _airHistory = AirHistory();

  /// True while there is something to go back to, even during preview.
  bool get hasAirHistory => _airHistory.canUndo;

  /// Undo is a live-output action, so it is unavailable while rehearsing.
  bool get canUndoAir => !_previewMode && _airHistory.canUndo;

  /// Name of the item [undoAir] would restore, for tooltips and the remote.
  String get undoAirLabel => _airHistory.label;

  /// Recent live items, newest first, disabled during preview like undo.
  List<AirHistoryEntry> get recentAirEntries =>
      canUndoAir ? _airHistory.entries : const [];

  /// Records [next] as the new live item before it is committed.
  void _rememberAir(DisplayState next) {
    if (_previewMode) return;
    _airHistory.remember(_state, next);
  }

  /// Returns the previous live item, exactly as it was, without adding the
  /// current state to history (repeated undo walks further back instead of
  /// ping-ponging).
  void undoAir() => restoreAir(1);

  /// Jumps back [stepsBack] live items at once. Newer history entries are
  /// discarded with the jump, matching repeated undo.
  void restoreAir(int stepsBack) {
    if (!canUndoAir) return;
    final snapshot = _airHistory.restoreAt(stepsBack);
    if (snapshot == null) return;
    final current = _state;
    var restored = current.copyWith(
      contentType: snapshot.contentType,
      activeScripture: snapshot.activeScripture,
      activeSongSlide: snapshot.activeSongSlide,
      activeMedia: snapshot.activeMedia,
      activeCountdown: snapshot.activeCountdown,
      activePhotoPath: snapshot.activePhotoPath,
      activeVideoPath: snapshot.activeVideoPath,
      mediaFit: snapshot.mediaFit,
      imageZoom: snapshot.imageZoom,
      imageFocusX: snapshot.imageFocusX,
      imageFocusY: snapshot.imageFocusY,
      isVideoPlaying: snapshot.isVideoPlaying,
      videoPositionMs: snapshot.videoPositionMs,
      videoDurationMs: snapshot.videoDurationMs,
      showInterlinear: snapshot.showInterlinear,
      clearInterlinear: snapshot.interlinearWords == null,
      interlinearWords: snapshot.interlinearWords,
      activeStrongsId: snapshot.activeStrongsId,
      clearStrongs: snapshot.activeStrongsId.isEmpty,
      isLive: true,
      isBlack: false,
      isClear: false,
    );
    // Restore the splash branding only when the splash was what was live;
    // otherwise a later splash edit should not be rolled back by an undo of
    // an unrelated song or verse.
    if (snapshot.contentType == ContentType.splash) {
      restored = restored.copyWith(churchSplash: snapshot.churchSplash);
    }
    // A media slide owns the custom background; restore that piece of the
    // theme without reverting fonts or other theme choices made since.
    if (snapshot.theme.customBg != current.theme.customBg) {
      restored = restored.copyWith(
        theme: current.theme.copyWith(customBg: snapshot.theme.customBg),
      );
    }
    // The one-slot splash/countdown hand-backs would otherwise restore a
    // stale predecessor after the undo.
    _preSplashState = null;
    _preCountdownState = null;
    _commit(restored);
    if (snapshot.contentType == ContentType.video) {
      sendVideoCommand(snapshot.isVideoPlaying ? 'video_play' : 'video_pause');
    }
  }

  /// ── Local scripture browse overlay ──────────────────────────────────
  /// The verse the operator is *browsing* rather than projecting — shown by
  /// the Live Monitor pane while ↑/↓ walk the translation selector.
  ///
  /// Deliberately NOT [_state]: the projector window receives broadcasts of
  /// the live state only, so traversal updates the operator console in real
  /// time and never reaches the congregation until the operator commits.
  ({VerseItem verse, List<InterlinearWordData>? words})? _localScripturePreview;

  ({VerseItem verse, List<InterlinearWordData>? words})?
  get localScripturePreview => _localScripturePreview;

  /// Shows [verse] on the operator console only. [words] carries Strong's
  /// data for the `KJV S` preview; pass null for a plain translation (which
  /// clears any interlinear the live state was holding).
  void setLocalScripturePreview(
    VerseItem verse, {
    List<InterlinearWordData>? words,
  }) {
    final next = (verse: verse, words: words);
    final cur = _localScripturePreview;
    if (cur != null &&
        cur.verse.reference == verse.reference &&
        cur.verse.translation == verse.translation &&
        cur.verse.text == verse.text) {
      return;
    }
    _localScripturePreview = next;
    notifyListeners();
  }

  /// Drops the browse overlay so the operator console falls back to whatever
  /// the projector is actually showing.
  void clearLocalScripturePreview() {
    if (_localScripturePreview == null) return;
    _localScripturePreview = null;
    notifyListeners();
  }

  /// The real, projector-facing state — unaffected by preview mode or by the
  /// browse overlay. Used by the main window's IPC state handler so neither a
  /// previewing operator nor an arrow-key browse ever leaks to the TV window.
  DisplayState get liveState => _state;

  DisplayState? _derivedState;
  Object? _derivedBase;
  Object? _derivedOverlay;

  /// The state the UI should render: the local preview when active, else the
  /// live state — with the browse overlay (if any) laid on top.
  ///
  /// Every consumer reads this several times per rebuild. While browsing a
  /// chapter it used to allocate a fresh copyWith on each read, defeating
  /// identity-keyed caches in the views.
  DisplayState get state {
    final base = _previewMode ? _previewState : _state;
    final local = _localScripturePreview;
    if (local == null) return base;
    if (identical(base, _derivedBase) && identical(local, _derivedOverlay)) {
      return _derivedState!;
    }
    final derived = base.copyWith(
      activeScripture: local.verse,
      interlinearWords: local.words,
      showInterlinear: local.words != null && local.words!.isNotEmpty,
      clearInterlinear: local.words == null,
    );
    _derivedBase = base;
    _derivedOverlay = local;
    _derivedState = derived;
    return derived;
  }

  /// The state the next mutation should write to.
  DisplayState get _target => _previewMode ? _previewState : _state;

  void _commit(DisplayState next) {
    // Any real display action supersedes the browse overlay — otherwise the
    // operator console would keep rendering a previewed verse that the
    // projector has already moved past.
    _localScripturePreview = null;
    next = _reconcileOverlay(next);
    if (_previewMode) {
      _previewState = next;
      notifyListeners();
    } else {
      _state = next;
      _stateGeneration++;
      _saveState();
    }
  }

  /// Releases item-bound overlay timers whose item has just left the air.
  ///
  /// A *persistent* overlay ([OverlayTimer.boundContentKey] empty) is left
  /// completely alone — that is the whole point of it, it rides through
  /// arbitrary scripture/song/media transitions. An item-bound one is dropped
  /// the moment [DisplayState.contentKey] stops matching, so a "3 minutes for
  /// this prayer point" timer can never keep counting over the next slide.
  DisplayState _reconcileOverlay(DisplayState next) {
    final timer = next.overlayTimer;
    if (timer == null || timer.isGlobal) return next;
    if (next.contentKey == timer.boundContentKey) return next;
    return next.copyWith(clearOverlayTimer: true);
  }

  /// Enters/exits preview mode. Entering starts from a copy of the current live
  /// state so the operator sees where the projector is before previewing.
  void setPreviewMode(bool value) {
    // Leaving rehearsal mode drops the browse overlay too — the operator is
    // back on whatever the projector is really showing. Handled BEFORE the
    // no-op guard: switching preview OFF while it was already off is exactly
    // how a stale overlay gets cleared.
    if (!value) clearLocalScripturePreview();
    if (_previewMode == value) return;
    if (value) _previewState = _state;
    _previewMode = value;
    notifyListeners();
  }

  void togglePreview() => setPreviewMode(!_previewMode);

  /// Exits preview mode and pushes the previewed state to the live display.
  void applyPreview() {
    if (!_previewMode) return;
    final previous = _state;
    final applied = _previewState;
    // Applying a rehearsal is a real content change; the operator can return
    // to what the congregation was seeing before it.
    _airHistory.remember(previous, applied);
    _previewMode = false;
    _localScripturePreview = null;
    _state = applied;
    _stateGeneration++;
    _saveState();
  }

  DisplaySyncService._() {
    _loadState();
  }

  Future<void> _loadState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_storageKey);
      if (saved != null) {
        _state = DisplayState.fromJson(json.decode(saved));
        // Settings owns the giving link. Stamp it onto the restored state so
        // a projector opened after startup gets the current value even when
        // the persisted display payload predates it.
        if (SettingsService.instance.isLoaded) {
          _state = _state.copyWith(giving: SettingsService.instance.giving);
        }
        // A projector opened after startup must see the restored state; without
        // bumping the generation its first poll can cache 0 and early-return
        // forever.
        _stateGeneration++;
        notifyListeners();
      }
    } catch (e) {
      Logger.error('Error loading display state: $e');
    }
  }

  /// The IPC envelope is encoded once per state generation and reused by the
  /// broadcast AND the main window's `get_display_state` poll. Before this,
  /// a tap serialized the full state (including interlinear words) up to three
  /// times on the operator's UI isolate.
  String? _stateEnvelope;
  String? _cachedStateJson;
  int _envelopeGeneration = -1;

  String get stateEnvelope {
    if (_stateEnvelope != null && _envelopeGeneration == _stateGeneration) {
      return _stateEnvelope!;
    }
    return _cacheEnvelope(_state);
  }

  /// One `toJson()` per generation feeds both the IPC envelope and the
  /// debounced SharedPreferences write. The persisted string is cached here
  /// so `flushPendingSave()` never rebuilds the state on app close.
  String _cacheEnvelope(DisplayState state) {
    final stateJson = state.toJson();
    _cachedStateJson = json.encode(stateJson);
    // Compose the envelope around the already-encoded state instead of
    // re-encoding the same map (with its interlinear word lists) a second
    // time just to wrap it in one key.
    _stateEnvelope =
        '{"state":$_cachedStateJson,"generation":$_stateGeneration}';
    _envelopeGeneration = _stateGeneration;
    return _stateEnvelope!;
  }

  void _saveState() {
    // Build the state map ONCE per commit. The old path called toJson() twice
    // (disk payload + broadcast envelope), serializing the full interlinear
    // word list twice inside the tap's frame before the projector even heard
    // about the slide change.
    final envelope = _cacheEnvelope(_state);
    final persistedJson = _cachedStateJson!;
    // Start the projector IPC before rebuilding the (much larger) operator
    // window. The old order made the TV wait for every listener's setState.
    _broadcastCoalesced(envelope);
    notifyListeners();
    // Debounce the disk write: rapid mutations (slide changes, countdown
    // tweaks, alert updates) would otherwise serialize + write prefs on every
    // single commit. UI update + projector broadcast above stay immediate;
    // only persistence coalesces. Flushed on window close (flushPendingSave).
    _persistTimer?.cancel();
    _persistTimer = Timer(
      _persistDelay,
      () => _writeStateToDisk(persistedJson),
    );
  }

  /// Writes any pending debounced save to disk immediately. Called on app
  /// exit so the last mutation inside the debounce window is not lost.
  void flushPendingSave() {
    _persistTimer?.cancel();
    _persistTimer = null;
    _writeStateToDisk(_cachedStateJson ?? json.encode(_state.toJson()));
  }

  Future<void> _writeStateToDisk(String jsonStr) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonStr);
    } catch (e) {
      Logger.error('Error saving display state: $e');
    }
  }

  Timer? _broadcastWindow;
  String? _pendingBroadcast;

  /// Sends the first commit immediately, then at most one per ~frame.
  ///
  /// Image-focus dragging commits per pointer move (120+ Hz on some mice),
  /// and each commit used to cross IPC with a 10–30 KB envelope. The projector
  /// only needs the latest state.
  void _broadcastCoalesced(String envelope) {
    if (_broadcastWindow == null) {
      _broadcastToSubWindows(envelope);
      _broadcastWindow = Timer(const Duration(milliseconds: 16), () {
        _broadcastWindow = null;
        final pending = _pendingBroadcast;
        _pendingBroadcast = null;
        if (pending != null) _broadcastCoalesced(pending);
      });
    } else {
      _pendingBroadcast = envelope;
    }
  }

  Future<void> _broadcastToSubWindows(String envelope) async {
    try {
      // Fire all broadcasts concurrently — one stalled projector window must
      // not add its 1.5s timeout to every other window's delivery.
      for (final wc in await otherWindows()) {
        unawaited(
          wc
              .invokeMethod('sync_display_state', envelope)
              .timeout(const Duration(milliseconds: 1500))
              .then(
                (_) {},
                onError: (Object e) => Logger.error(
                  'Display broadcast to ${wc.windowId} failed: $e',
                ),
              ),
        );
      }
    } catch (e) {
      // Ignored if single window or IPC is not available
      Logger.warning('Display state broadcast skipped: $e');
    }
  }

  void updateFromBroadcast(DisplayState newState) {
    _state = newState;
    _stateGeneration++;
    notifyListeners();
  }

  void setLiveVerse(VerseItem verse) {
    final next = _target.copyWith(
      contentType: ContentType.scripture,
      activeScripture: verse,
      showInterlinear: false,
      clearInterlinear: true,
      clearStrongs: true,
      isLive: true,
      isBlack: false,
      isClear: false,
    );
    _rememberAir(next);
    _commit(next);
  }

  /// Updates the cached active scripture payload without switching the live
  /// content type if another presentation (e.g. splash, song, countdown) is currently on air.
  void updateActiveScripture(
    VerseItem verse, {
    List<InterlinearWordData>? words,
  }) {
    if (_target.contentType == ContentType.scripture) {
      if (words != null && words.isNotEmpty) {
        setLiveVerseWithInterlinear(verse, showInterlinear: true, words: words);
      } else {
        setLiveVerse(verse);
      }
    } else {
      _commit(
        _target.copyWith(activeScripture: verse, interlinearWords: words),
      );
    }
  }

  /// Pushes a scripture verse live with optional interlinear data.
  /// When [showInterlinear] is true, the interlinear words are attached
  /// to the display state so the TV projector can render them inline.
  ///
  /// If [words] is provided directly (pre-loaded by the caller), it is
  /// used as-is. Otherwise, the interlinear data is fetched from the
  /// Strong's database.
  Future<void> setLiveVerseWithInterlinear(
    VerseItem verse, {
    required bool showInterlinear,
    List<InterlinearWordData>? words,
  }) async {
    List<InterlinearWordData>? displayWords = words;
    if (showInterlinear && displayWords == null) {
      final dbWords = await BibleInterlinear.getVerseInterlinear(
        verse.book,
        verse.chapter,
        verse.verse,
      );
      displayWords = dbWords.map(InterlinearWordData.from).toList();
    }
    final next = _target.copyWith(
      contentType: ContentType.scripture,
      activeScripture: verse,
      showInterlinear: showInterlinear,
      interlinearWords: displayWords,
      clearInterlinear: !showInterlinear,
      clearStrongs: true,
      isLive: true,
      isBlack: false,
      isClear: false,
    );
    _rememberAir(next);
    _commit(next);
  }

  /// Selects (or deselects) the Strong's number the congregation should see
  /// spotlighted on the projector. Tapping the same number again clears it.
  void toggleActiveStrongs(String strongsId) {
    if (_target.activeStrongsId.toUpperCase() == strongsId.toUpperCase()) {
      _commit(_target.copyWith(clearStrongs: true));
    } else {
      _commit(_target.copyWith(activeStrongsId: strongsId));
    }
  }

  /// Hides the Strong's lexicon spotlight on the projector.
  void clearActiveStrongs() {
    if (_target.activeStrongsId.isNotEmpty) {
      _commit(_target.copyWith(clearStrongs: true));
    }
  }

  /// Toggles interlinear display on/off for the current live verse.
  Future<void> toggleInterlinear() async {
    final next = !_target.showInterlinear;
    final verse = _target.activeScripture;
    if (verse != null && next) {
      // Turning ON — load interlinear data
      await setLiveVerseWithInterlinear(verse, showInterlinear: true);
    } else {
      // Turning OFF — clear interlinear data
      _commit(_target.copyWith(showInterlinear: false, clearInterlinear: true));
    }
  }

  void setLiveSongSlide(LiveSongSlidePayload songSlide) {
    _applySongSlide(songSlide, remember: true);
  }

  /// [remember] is false for Previous/Next stepping: moving through a song's
  /// own slides is navigation, not a new item, so it must not fill the undo
  /// history. A direct jump (section tile, remote jump, part chip) records.
  void _applySongSlide(
    LiveSongSlidePayload songSlide, {
    required bool remember,
  }) {
    // Count congregation usage once per song session, not per slide: only
    // when a different song transitions onto the live output.
    if (_target.activeSongSlide?.songId != songSlide.songId) {
      SongEngine.instance.recordSongUsage(songSlide.songId);
    }
    final next = _target.copyWith(
      contentType: ContentType.song,
      activeSongSlide: songSlide,
      isLive: true,
      isBlack: false,
      isClear: false,
    );
    if (remember) _rememberAir(next);
    _commit(next);
  }

  /// Moves to the adjacent song slide ([delta] = +1 next, -1 previous).
  /// Slides are the flat paginated list from
  /// [LiveSongSlidePayload.slidesForSong]: long sections occupy several
  /// consecutive slides, so advancing walks sub-slides before the next
  /// section. The current position is re-resolved by (section, part) so
  /// a mid-song "Lines Per Slide" change cannot strand the pager.
  void moveSongSlide(int delta) {
    final current = _target.activeSongSlide;
    if (current == null) return;
    // O(1) map lookup — getSongById hits the in-memory cache; the old
    // firstWhere over the whole library ran a linear scan per arrow-key
    // advance (and built a throwaway synthetic SongItem on miss).
    final song = SongEngine.instance.getSongById(current.songId);
    if (song == null || song.sections.isEmpty) return;
    final slides = SongArrangementService.instance.slides(
      song,
      maxLinesPerSlide: _target.theme.slideLines,
    );
    if (slides.isEmpty) return;
    var pos = slides.indexWhere(
      (s) =>
          s.sectionIndex == current.sectionIndex &&
          s.partIndex == current.partIndex,
    );
    if (pos == -1) pos = current.slideIndex.clamp(0, slides.length - 1);
    final nextIdx = (pos + delta).clamp(0, slides.length - 1);
    if (nextIdx == pos) return;
    _applySongSlide(slides[nextIdx], remember: false);
  }

  void nextSongSlide() => moveSongSlide(1);

  void prevSongSlide() => moveSongSlide(-1);

  /// Jumps straight to sub-slide [partIndex] (0-based) of the section that is
  /// on air — the preview's inline chips ("BRIDGE 1/2" → 2). Resolved through
  /// [LiveSongSlidePayload.slidesForSong] exactly like [moveSongSlide], so the
  /// (section, part) pair stays the single identity and a mid-song "Lines Per
  /// Slide" change cannot point the jump at a stale index. No-op when the
  /// sub-slide does not exist or is already live.
  void goToSongPart(int partIndex) {
    final current = _target.activeSongSlide;
    if (current == null) return;
    if (partIndex < 0 || partIndex >= current.partCount) return;
    if (partIndex == current.partIndex) return;
    final song = SongEngine.instance.getSongById(current.songId);
    if (song == null) return;
    final slides = SongArrangementService.instance.slides(
      song,
      maxLinesPerSlide: _target.theme.slideLines,
    );
    for (final slide in slides) {
      if (slide.sectionIndex == current.sectionIndex &&
          slide.partIndex == partIndex) {
        setLiveSongSlide(slide);
        return;
      }
    }
  }

  void setLiveMedia(MediaItem media) {
    final next = _target.copyWith(
      contentType: ContentType.media,
      activeMedia: media,
      theme: _target.theme.copyWith(customBg: media.cssBackground ?? ''),
      isLive: true,
      isBlack: false,
      isClear: false,
    );
    _rememberAir(next);
    _commit(next);
  }

  /// Displays a photo full-screen on the projector.
  void setLivePhoto(String path) {
    MediaEngine.instance.addPhoto(path);
    final changed = _target.activePhotoPath != path;
    final next = _target.copyWith(
      contentType: ContentType.photo,
      activePhotoPath: path,
      mediaFit: MediaEngine.instance.displayFitFor(path),
      // A new frame starts from a neutral, uncropped position; the operator
      // can scale or reframe it once it is on screen.
      imageZoom: changed ? 1.0 : null,
      imageFocusX: changed ? 0.0 : null,
      imageFocusY: changed ? 0.0 : null,
      isLive: true,
      isBlack: false,
      isClear: false,
    );
    _rememberAir(next);
    _commit(next);
  }

  /// Plays a video full-screen on the projector.
  void setLiveVideo(String path) {
    MediaEngine.instance.addVideo(path);
    videoProgress.value = const VideoProgress(isPlaying: true);
    final changed = _target.activeVideoPath != path;
    final next = _target.copyWith(
      contentType: ContentType.video,
      activeVideoPath: path,
      mediaFit: MediaEngine.instance.displayFitFor(path),
      imageZoom: changed ? 1.0 : null,
      imageFocusX: changed ? 0.0 : null,
      imageFocusY: changed ? 0.0 : null,
      isVideoPlaying: true,
      isLive: true,
      isBlack: false,
      isClear: false,
      videoPositionMs: 0,
    );
    _rememberAir(next);
    _commit(next);
    sendVideoCommand('video_play');
  }

  /// Displays an interactive countdown timer full-screen on the projector.
  void setLiveCountdown(CountdownItem countdown) {
    // Remember what the countdown displaces so [demoteCountdownToOverlay] can
    // hand the congregation back the verse/song the timer interrupted. Same
    // one-slot restore contract as the F4 splash toggle.
    if (_target.contentType != ContentType.countdown) {
      _preCountdownState = _target;
    }
    final next = _target.copyWith(
      contentType: ContentType.countdown,
      activeCountdown: countdown,
      isLive: true,
      isBlack: false,
      isClear: false,
    );
    _rememberAir(next);
    _commit(next);
  }

  // ── Overlay timer ────────────────────────────────────────────────────────
  // A countdown that runs *alongside* the live content instead of replacing
  // it. Two scopes, one path: [OverlayTimer.boundContentKey] empty =
  // persistent across every transition; set = released as soon as the item it
  // was bound to leaves the air (see [_reconcileOverlay]).

  /// Replaces (or retargets) the corner overlay timer.
  void setOverlayTimer(OverlayTimer timer) {
    _commit(_target.copyWith(overlayTimer: timer));
  }

  /// Starts a corner overlay from a full-screen [CountdownItem] preset.
  ///
  /// [bindToCurrentItem] captures whatever is on air *right now* as the
  /// timer's scope — the "count this scripture / this slide" mode.
  ///
  /// [autoStart] arms the clock from `totalSeconds` now. Pass false when
  /// [item] is already armed (a re-fired cue, whose preserved deadline must
  /// not restart) or is deliberately paused; the item's own transport state is
  /// then kept as-is. Corner and style default to the last overlay's, so
  /// re-docking does not silently re-place a timer the operator positioned.
  void startOverlayTimer(
    CountdownItem item, {
    bool bindToCurrentItem = false,
    OverlayCorner? corner,
    OverlayTimerStyle? style,
    bool autoStart = true,
  }) {
    final current = _target.overlayTimer;
    var timer = OverlayTimer.from(item).copyWith(
      corner: corner ?? current?.corner ?? OverlayCorner.topRight,
      style: style ?? current?.style ?? OverlayTimerStyle.scrim,
      boundContentKey: bindToCurrentItem ? _target.contentKey : '',
    );
    if (autoStart) timer = timer.startNow();
    setOverlayTimer(timer);
  }

  /// Stops and removes the overlay. Never touches the content underneath.
  void clearOverlayTimer() {
    if (_target.overlayTimer == null) return;
    _commit(_target.copyWith(clearOverlayTimer: true));
  }

  void toggleOverlayTimerPlay() {
    final current = _target.overlayTimer;
    if (current == null) return;
    final t = toggledCountdownTransport(
      isRunning: current.isRunning,
      remainingSeconds: current.remainingSeconds,
      targetEpochMs: current.targetEpochMs,
    );
    _commit(
      _target.copyWith(
        overlayTimer: current.copyWith(
          isRunning: t.isRunning,
          remainingSeconds: t.remainingSeconds,
          targetEpochMs: t.targetEpochMs,
        ),
      ),
    );
  }

  /// Rewinds the overlay to its full length and holds it there, paused.
  ///
  /// The corner clock's counterpart to [resetCountdown]: an operator who
  /// nudged the timer down to zero (or let it run past the end) gets the whole
  /// duration back without re-docking the preset from the media workspace.
  void resetOverlayTimer() {
    final current = _target.overlayTimer;
    if (current == null) return;
    final reset = resetCountdownTransport(totalSeconds: current.totalSeconds);
    _commit(
      _target.copyWith(
        overlayTimer: current.copyWith(
          isRunning: reset.isRunning,
          remainingSeconds: reset.remainingSeconds,
          targetEpochMs: reset.targetEpochMs,
        ),
      ),
    );
  }

  void adjustOverlayTimerSeconds(int deltaSeconds) {
    final current = _target.overlayTimer;
    if (current == null) return;
    final t = nudgedCountdownTransport(
      isRunning: current.isRunning,
      remainingSeconds: current.remainingSeconds,
      targetEpochMs: current.targetEpochMs,
      deltaSeconds: deltaSeconds,
    );
    _commit(
      _target.copyWith(
        overlayTimer: current.copyWith(
          remainingSeconds: t.remainingSeconds,
          targetEpochMs: t.targetEpochMs,
        ),
      ),
    );
  }

  /// Cycles the overlay between the four screen corners.
  void cycleOverlayTimerCorner() {
    final current = _target.overlayTimer;
    if (current == null) return;
    _commit(
      _target.copyWith(
        overlayTimer: current.copyWith(corner: current.corner.next),
      ),
    );
  }

  /// Rebinds the live overlay timer to the item on air now (or back to
  /// persistent mode when [toCurrentItem] is false).
  void bindOverlayTimer({required bool toCurrentItem}) {
    final current = _target.overlayTimer;
    if (current == null) return;
    _commit(
      _target.copyWith(
        overlayTimer: current.copyWith(
          boundContentKey: toCurrentItem ? _target.contentKey : '',
        ),
      ),
    );
  }

  /// Moves the live full-screen countdown into the corner overlay and hands
  /// the projector back the content it displaced.
  ///
  /// This is the "run the clock without losing the slide" action: the timer
  /// the congregation can already see keeps ticking in the corner while the
  /// verse/song returns to the main screen area. Its transport state is carried
  /// over verbatim — a *paused* countdown arrives as a paused overlay holding
  /// the same remainder, because docking is a change of place, not of state.
  void demoteCountdownToOverlay({
    OverlayCorner? corner,
    bool bindToCurrentItem = false,
  }) {
    final cd = _target.activeCountdown;
    if (cd == null) return;
    final displaced =
        _preCountdownState ?? _target.copyWith(contentType: ContentType.splash);
    _preCountdownState = null;
    final current = _target.overlayTimer;
    _restoreDisplaced(
      displaced,
      overlay: OverlayTimer.from(cd).copyWith(
        corner: corner ?? current?.corner ?? OverlayCorner.topRight,
        style: current?.style ?? OverlayTimerStyle.scrim,
        boundContentKey: bindToCurrentItem ? displaced.contentKey : '',
      ),
    );
  }

  DisplayState? _preCountdownState;

  void toggleCountdownPlay() {
    final current = _target.activeCountdown;
    if (current == null) return;
    final t = toggledCountdownTransport(
      isRunning: current.isRunning,
      remainingSeconds: current.remainingSeconds,
      targetEpochMs: current.targetEpochMs,
    );
    _commit(
      _target.copyWith(
        activeCountdown: current.copyWith(
          isRunning: t.isRunning,
          remainingSeconds: t.remainingSeconds,
          targetEpochMs: t.targetEpochMs,
        ),
      ),
    );
  }

  void resetCountdown() {
    final current = _target.activeCountdown;
    if (current == null) return;
    final reset = resetCountdownTransport(totalSeconds: current.totalSeconds);
    _commit(
      _target.copyWith(
        activeCountdown: current.copyWith(
          isRunning: reset.isRunning,
          remainingSeconds: reset.remainingSeconds,
          targetEpochMs: reset.targetEpochMs,
        ),
      ),
    );
  }

  void adjustCountdownSeconds(int deltaSeconds) {
    final current = _target.activeCountdown;
    if (current == null) return;
    final t = nudgedCountdownTransport(
      isRunning: current.isRunning,
      remainingSeconds: current.remainingSeconds,
      targetEpochMs: current.targetEpochMs,
      deltaSeconds: deltaSeconds,
    );
    _commit(
      _target.copyWith(
        activeCountdown: current.copyWith(
          remainingSeconds: t.remainingSeconds,
          targetEpochMs: t.targetEpochMs,
        ),
      ),
    );
  }

  void setBackground(String bg) {
    _commit(_target.copyWith(theme: _target.theme.copyWith(customBg: bg)));
  }

  void toggleLive([bool? live]) {
    _commit(
      _target.copyWith(
        isLive: live ?? !_target.isLive,
        isBlack: false,
        isClear: false,
      ),
    );
  }

  DisplayState? _preSplashState;

  void toggleClear() {
    _commit(_target.copyWith(isClear: !_target.isClear, isBlack: false));
  }

  void toggleBlack() {
    _commit(_target.copyWith(isBlack: !_target.isBlack, isClear: false));
  }

  /// Hands the projector back the content a full-frame takeover displaced
  /// (the F4 splash toggle and the full-screen countdown both keep one slot),
  /// and restarts a video it was holding.
  ///
  /// [overlay] installs an overlay timer as part of the hand-back; otherwise
  /// the overlay that is live *now* is authoritative — null included, so a
  /// timer the operator stopped while the takeover was on screen stays
  /// stopped instead of being resurrected from the snapshot. The overlay is
  /// orthogonal to the content slot, so a clock docked during the takeover
  /// must survive the hand-back; only [_reconcileOverlay] may drop it, and
  /// only because the item it was bound to is gone.
  void _restoreDisplaced(DisplayState displaced, {OverlayTimer? overlay}) {
    final live = overlay ?? _target.overlayTimer;
    _commit(
      displaced.copyWith(
        // `copyWith` reads a null as "leave as-is", and the displaced snapshot
        // can still carry the timer it was holding, so an explicit clear is
        // needed whenever nothing is live.
        overlayTimer: live,
        clearOverlayTimer: live == null,
        isLive: true,
        isBlack: false,
        isClear: false,
      ),
    );
    if (displaced.contentType == ContentType.video) {
      sendVideoCommand('video_play');
    }
  }

  void toggleSplash() {
    if (_target.contentType == ContentType.splash &&
        _target.isLive &&
        !_target.isBlack &&
        !_target.isClear) {
      if (_preSplashState != null) {
        final displaced = _preSplashState!;
        _preSplashState = null;
        _restoreDisplaced(displaced);
      } else {
        _commit(
          _target.copyWith(contentType: ContentType.scripture, isLive: true),
        );
      }
    } else {
      showSplash();
    }
  }

  /// Puts the splash / branding screen on the projector regardless of the current content.
  void showSplash() {
    if (_target.contentType != ContentType.splash) {
      _preSplashState = _target;
    }
    final next = _target.copyWith(
      contentType: ContentType.splash,
      isLive: true,
      isBlack: false,
      isClear: false,
    );
    _rememberAir(next);
    _commit(next);
  }

  void showLogo() => showSplash();

  /// Replaces the church branding / splash config (name, tagline, template, photo).
  ///
  /// Every splash change in the app funnels through here — the monitor deck's
  /// dropdowns and chevrons, the media deck, the header editor, cue activation,
  /// and [nextSplashTemplate] / [prevSplashTemplate]. Stamping the operator's
  /// global motion preference on at this single choke point is what makes the
  /// animation style and amount carry over across presets and splash cues
  /// instead of reverting to whatever each preset row was saved with.
  void updateChurchSplash(ChurchSplashInfo splash) {
    _commit(
      _target.copyWith(
        churchSplash: SplashMotionPreferences.instance.apply(splash),
      ),
    );
  }

  /// Cycles to the next available splash template in SplashTemplateStore.
  void _stepSplashTemplate(int delta) {
    final templates = SplashTemplateStore.instance.templates;
    if (templates.isEmpty) return;
    final currentId = _target.churchSplash.id;
    var idx = templates.indexWhere((t) => t.id == currentId);
    if (idx == -1) {
      idx = templates.indexWhere(
        (t) => t.template == _target.churchSplash.template,
      );
    }
    final stepIdx = idx == -1
        ? (delta > 0 ? 0 : templates.length - 1)
        : (idx + delta) % templates.length;
    updateChurchSplash(templates[stepIdx]);
    if (_target.contentType == ContentType.splash) {
      showSplash();
    }
  }

  void nextSplashTemplate() => _stepSplashTemplate(1);

  /// Cycles to the previous available splash template in SplashTemplateStore.
  void prevSplashTemplate() => _stepSplashTemplate(-1);

  void updateTheme(DisplayThemeConfig newTheme) {
    _commit(_target.copyWith(theme: newTheme));
  }

  /// Pushes changed giving details to the projector immediately; the giving
  /// splash reads them from the display state, not from its own prefs.
  void setGiving(GivingDetails giving) {
    if (_target.giving == giving) return;
    _commit(_target.copyWith(giving: giving));
  }

  /// Zooms the projected image by [delta] (Ctrl+/Ctrl− on the operator
  /// console), clamped to a sane range. Honours rehearsal mode like every
  /// other display mutation.
  void zoomImage(double delta) {
    final next = (_target.imageZoom + delta).clamp(0.5, 4.0);
    _commit(_target.copyWith(imageZoom: next));
  }

  void resetImageZoom() {
    _commit(
      _target.copyWith(imageZoom: 1.0, imageFocusX: 0.0, imageFocusY: 0.0),
    );
  }

  /// Changes how the active photo or video fills the stage and remembers the
  /// choice on the file, so a portrait poster can stay on Smart while a
  /// widescreen video stays on Fill.
  void setMediaFit(MediaFitMode fit) {
    final path = _target.contentType == ContentType.video
        ? _target.activeVideoPath
        : _target.activePhotoPath;
    if (path.isNotEmpty) MediaEngine.instance.setDisplayFit(path, fit);
    _commit(
      _target.copyWith(
        mediaFit: fit,
        imageZoom: 1.0,
        imageFocusX: 0.0,
        imageFocusY: 0.0,
      ),
    );
  }

  /// Nudges the crop focus by a fraction of the stage. Values are normalized
  /// (-1..1) so the operator can drag the confidence monitor and every output
  /// window lands on the same framing.
  void nudgeMediaFocus(double dx, double dy) {
    _commit(
      _target.copyWith(
        imageFocusX: (_target.imageFocusX + dx).clamp(-1.0, 1.0),
        imageFocusY: (_target.imageFocusY + dy).clamp(-1.0, 1.0),
      ),
    );
  }

  // ── Video Playback Controls ─────────────────────────────────────────────

  /// Sends a video IPC command to all sub-windows (projectors).
  ///
  /// (#98) Sent concurrently (like [_broadcastToSubWindows]) — one stalled
  /// projector window must not add its 1.5s timeout to every other window.
  Future<void> sendVideoCommand(
    String method, [
    Map<String, dynamic>? args,
  ]) async {
    try {
      await Future.wait(
        (await otherWindows()).map(
          (wc) => wc
              .invokeMethod(method, args)
              .timeout(const Duration(milliseconds: 1500))
              .then(
                (_) {},
                onError: (Object e) =>
                    Logger.error('Video command to ${wc.windowId} failed: $e'),
              ),
        ),
      );
    } catch (e) {
      Logger.warning('Video command "$method" broadcast failed: $e');
    }
  }

  void playVideo() {
    _commit(_target.copyWith(isVideoPlaying: true));
    _syncProgressNotifier(isPlaying: true);
    sendVideoCommand('video_play');
  }

  void pauseVideo() {
    _commit(_target.copyWith(isVideoPlaying: false));
    _syncProgressNotifier(isPlaying: false);
    sendVideoCommand('video_pause');
  }

  void toggleVideoPlay() {
    final next = !_target.isVideoPlaying;
    _commit(_target.copyWith(isVideoPlaying: next));
    _syncProgressNotifier(isPlaying: next);
    sendVideoCommand('video_toggle');
  }

  void seekVideo(Duration position) {
    _commit(_target.copyWith(videoPositionMs: position.inMilliseconds));
    _syncProgressNotifier(positionMs: position.inMilliseconds);
    sendVideoCommand('video_seek', {'positionMs': position.inMilliseconds});
  }

  void restartVideo() {
    _commit(_target.copyWith(videoPositionMs: 0, isVideoPlaying: true));
    _syncProgressNotifier(positionMs: 0, isPlaying: true);
    sendVideoCommand('video_restart');
  }

  void toggleVideoLoop() {
    final next = !_target.isVideoLooping;
    _commit(_target.copyWith(isVideoLooping: next));
    sendVideoCommand('video_loop', {'loop': next});
  }

  void setVideoVolume(double volume) {
    final clamped = volume.clamp(0.0, 100.0);
    _commit(_target.copyWith(videoVolume: clamped, isVideoMuted: false));
    sendVideoCommand('video_volume', {'volume': clamped});
  }

  void toggleVideoMute() {
    final next = !_target.isVideoMuted;
    _commit(_target.copyWith(isVideoMuted: next));
    sendVideoCommand('video_mute', {'muted': next});
  }

  void stopVideo() {
    sendVideoCommand('video_stop');
    _syncProgressNotifier(positionMs: 0, isPlaying: false);
    _commit(
      _target.copyWith(
        isVideoPlaying: false,
        videoPositionMs: 0,
        activeVideoPath: '',
        contentType: ContentType.splash,
      ),
    );
  }

  /// Patches the [videoProgress] notifier after a transport command so the
  /// UI reflects the command immediately instead of waiting for the
  /// projector's next 4 Hz report.
  void _syncProgressNotifier({int? positionMs, bool? isPlaying}) {
    final prev = videoProgress.value;
    videoProgress.value = VideoProgress(
      positionMs: positionMs ?? prev.positionMs,
      durationMs: prev.durationMs,
      isPlaying: isPlaying ?? prev.isPlaying,
    );
  }

  /// Called when the projector reports playback position / duration back to
  /// the main window over IPC (or the in-monitor preview player reports).
  /// Updates only the [videoProgress] notifier — a play/pause flip is the one
  /// piece that is real state, so it still commits (rare).
  void updateVideoProgress(int positionMs, int durationMs, {bool? isPlaying}) {
    if (_target.contentType != ContentType.video) return;
    videoProgress.value = VideoProgress(
      positionMs: positionMs,
      durationMs: durationMs,
      isPlaying: isPlaying ?? videoProgress.value.isPlaying,
    );
    final playing = isPlaying;
    if (playing != null && playing != _target.isVideoPlaying) {
      _commit(_target.copyWith(isVideoPlaying: playing));
    }
  }

  // ── Alert Ticker Controls ───────────────────────────────────────────────

  /// Pushes an alert live to the screen ticker (rehearsal-aware).
  void setLiveAlert(AlertItem alert) {
    _commit(_target.copyWith(activeAlert: alert));
  }

  /// Dismisses and removes the current active live alert ticker.
  void dismissAlert() {
    if (_target.activeAlert != null) {
      _commit(_target.copyWith(clearAlert: true));
    }
  }
}
