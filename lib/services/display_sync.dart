import 'dart:async';
import 'dart:convert';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import 'bible_engine_interlinear.dart';
import 'logger.dart';
import 'media_engine.dart';
import 'song_engine.dart';
import 'splash_templates.dart';

class DisplaySyncService extends ChangeNotifier {
  static final DisplaySyncService instance = DisplaySyncService._();

  static const String _storageKey = 'rhema_display_state';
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

  bool get previewMode => _previewMode;
  bool get rehearsalMode => _previewMode;

  /// The real, projector-facing state — unaffected by preview mode. Used by
  /// the main window's IPC state handler so a previewing operator never leaks
  /// the preview to the TV window.
  DisplayState get liveState => _state;

  /// The state the UI should render: the local preview when active, else
  /// the live state.
  DisplayState get state => _previewMode ? _previewState : _state;

  /// The state the next mutation should write to.
  DisplayState get _target => _previewMode ? _previewState : _state;

  void _commit(DisplayState next) {
    if (_previewMode) {
      _previewState = next;
      notifyListeners();
    } else {
      _state = next;
      _stateGeneration++;
      _saveState();
    }
  }

  /// Enters/exits preview mode. Entering starts from a copy of the current live
  /// state so the operator sees where the projector is before previewing.
  void setPreviewMode(bool value) {
    if (_previewMode == value) return;
    if (value) _previewState = _state;
    _previewMode = value;
    notifyListeners();
  }

  void setRehearsalMode(bool value) => setPreviewMode(value);

  void togglePreview() => setPreviewMode(!_previewMode);
  void toggleRehearsal() => togglePreview();

  /// Exits preview mode and pushes the previewed state to the live display.
  void applyPreview() {
    if (!_previewMode) return;
    _previewMode = false;
    _state = _previewState;
    _saveState();
  }

  void applyRehearsal() => applyPreview();

  DisplaySyncService._() {
    _loadState();
  }

  Future<void> _loadState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_storageKey);
      if (saved != null) {
        _state = DisplayState.fromJson(json.decode(saved));
        notifyListeners();
      }
    } catch (e) {
      Logger.error('Error loading display state: $e');
    }
  }

  Future<void> _saveState() async {
    final jsonStr = json.encode(_state.toJson());
    notifyListeners();
    _broadcastToSubWindows(jsonStr);
    // Debounce the disk write: rapid mutations (slide changes, countdown
    // tweaks, alert updates) would otherwise serialize + write prefs on every
    // single commit. UI update + projector broadcast above stay immediate;
    // only persistence coalesces. Flushed on window close (flushPendingSave).
    _persistTimer?.cancel();
    _persistTimer = Timer(_persistDelay, () => _writeStateToDisk(jsonStr));
  }

  /// Writes any pending debounced save to disk immediately. Called on app
  /// exit so the last mutation inside the debounce window is not lost.
  void flushPendingSave() {
    _persistTimer?.cancel();
    _persistTimer = null;
    _writeStateToDisk(json.encode(_state.toJson()));
  }

  Future<void> _writeStateToDisk(String jsonStr) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonStr);
    } catch (e) {
      Logger.error('Error saving display state: $e');
    }
  }

  Future<void> _broadcastToSubWindows(String jsonStr) async {
    try {
      final current = await WindowController.fromCurrentEngine();
      final windows = await WindowController.getAll();
      // Fire all broadcasts concurrently — one stalled projector window must
      // not add its 1.5s timeout to every other window's delivery.
      for (final wc in windows) {
        if (wc.windowId == current.windowId) continue;
        unawaited(
          wc
              .invokeMethod('sync_display_state', jsonStr)
              .timeout(const Duration(milliseconds: 1500))
              .then(
                (_) {},
                onError: (Object e) =>
                    Logger.error('Display broadcast to ${wc.windowId} failed: $e'),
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

  Future<void> reloadFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // SharedPreferences caches values in memory per instance. A fresh read
      // from disk is required so writes made by another window (the main
      // app) are visible here — otherwise the polling fallback never sees
      // state changes.
      await prefs.reload();
      final saved = prefs.getString(_storageKey);
      if (saved != null) {
        final parsed = DisplayState.fromJson(json.decode(saved));
        if (json.encode(_state.toJson()) != saved) {
          _state = parsed;
          _stateGeneration++;
          notifyListeners();
        }
      }
    } catch (e) {
      Logger.error('Error reloading display state: $e');
    }
  }

  void setLiveVerse(VerseItem verse) {
    _commit(
      _target.copyWith(
        contentType: ContentType.scripture,
        activeScripture: verse,
        showInterlinear: false,
        clearInterlinear: true,
        clearStrongs: true,
        isLive: true,
        isBlack: false,
        isClear: false,
      ),
    );
  }

  /// Updates the cached active scripture payload without switching the live
  /// content type if another presentation (e.g. splash, song, countdown) is currently on air.
  void updateActiveScripture(VerseItem verse, {List<InterlinearWordData>? words}) {
    if (_target.contentType == ContentType.scripture) {
      if (words != null && words.isNotEmpty) {
        setLiveVerseWithInterlinear(verse, showInterlinear: true, words: words);
      } else {
        setLiveVerse(verse);
      }
    } else {
      _commit(
        _target.copyWith(
          activeScripture: verse,
          interlinearWords: words,
        ),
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
      displayWords = dbWords
          .map(
            (w) => InterlinearWordData(
              original: w.original,
              strongs: w.strongs,
              english: w.english,
              definition: w.definition,
              parsing: w.parsing,
              isHebrew: w.isHebrew,
            ),
          )
          .toList();
    }
    _commit(
      _target.copyWith(
        contentType: ContentType.scripture,
        activeScripture: verse,
        showInterlinear: showInterlinear,
        interlinearWords: displayWords,
        clearInterlinear: !showInterlinear,
        clearStrongs: true,
        isLive: true,
        isBlack: false,
        isClear: false,
      ),
    );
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
      _commit(
        _target.copyWith(
          showInterlinear: false,
          clearInterlinear: true,
        ),
      );
    }
  }

  void setLiveSongSlide(LiveSongSlidePayload songSlide) {
    _commit(
      _target.copyWith(
        contentType: ContentType.song,
        activeSongSlide: songSlide,
        isLive: true,
        isBlack: false,
        isClear: false,
      ),
    );
  }

  void nextSongSlide() {
    final current = _target.activeSongSlide;
    if (current == null) return;
    final song = SongEngine.instance.songs.firstWhere(
      (s) => s.id == current.songId,
      orElse: () => SongItem(
        id: current.songId,
        title: current.songTitle,
        artist: current.songArtist,
        key: '',
        sections: [],
      ),
    );
    if (song.sections.isEmpty) return;
    final nextIdx = (current.slideIndex + 1).clamp(0, song.sections.length - 1);
    if (nextIdx != current.slideIndex) {
      final nextSection = song.sections[nextIdx];
      setLiveSongSlide(
        LiveSongSlidePayload(
          songId: song.id,
          songTitle: song.title,
          songArtist: song.artist,
          sectionName: nextSection.name,
          lines: nextSection.lines,
          slideIndex: nextIdx,
          totalSlides: song.sections.length,
        ),
      );
    }
  }

  void prevSongSlide() {
    final current = _target.activeSongSlide;
    if (current == null) return;
    final song = SongEngine.instance.songs.firstWhere(
      (s) => s.id == current.songId,
      orElse: () => SongItem(
        id: current.songId,
        title: current.songTitle,
        artist: current.songArtist,
        key: '',
        sections: [],
      ),
    );
    if (song.sections.isEmpty) return;
    final prevIdx = (current.slideIndex - 1).clamp(0, song.sections.length - 1);
    if (prevIdx != current.slideIndex) {
      final prevSection = song.sections[prevIdx];
      setLiveSongSlide(
        LiveSongSlidePayload(
          songId: song.id,
          songTitle: song.title,
          songArtist: song.artist,
          sectionName: prevSection.name,
          lines: prevSection.lines,
          slideIndex: prevIdx,
          totalSlides: song.sections.length,
        ),
      );
    }
  }

  void setLiveMedia(MediaItem media) {
    _commit(
      _target.copyWith(
        contentType: ContentType.media,
        activeMedia: media,
        theme: _target.theme.copyWith(customBg: media.cssBackground ?? ''),
        isLive: true,
        isBlack: false,
        isClear: false,
      ),
    );
  }

  /// Displays a photo full-screen on the projector.
  void setLivePhoto(String path) {
    MediaEngine.instance.addPhoto(path);
    _commit(
      _target.copyWith(
        contentType: ContentType.photo,
        activePhotoPath: path,
        isLive: true,
        isBlack: false,
        isClear: false,
      ),
    );
  }

  /// Plays a video full-screen on the projector.
  void setLiveVideo(String path) {
    MediaEngine.instance.addVideo(path);
    _commit(
      _target.copyWith(
        contentType: ContentType.video,
        activeVideoPath: path,
        isVideoPlaying: true,
        isLive: true,
        isBlack: false,
        isClear: false,
        videoPositionMs: 0,
      ),
    );
    sendVideoCommand('video_play');
  }

  /// Displays an interactive countdown timer full-screen on the projector.
  void setLiveCountdown(CountdownItem countdown) {
    _commit(
      _target.copyWith(
        contentType: ContentType.countdown,
        activeCountdown: countdown,
        isLive: true,
        isBlack: false,
        isClear: false,
      ),
    );
  }

  void updateLiveCountdown(CountdownItem countdown) {
    _commit(_target.copyWith(activeCountdown: countdown));
  }

  void toggleCountdownPlay() {
    final current = _target.activeCountdown;
    if (current == null) return;
    if (current.isRunning) {
      final remaining = current.calculateRemainingSeconds();
      final updated = current.copyWith(
        isRunning: false,
        remainingSeconds: remaining,
        targetEpochMs: 0,
      );
      _commit(_target.copyWith(activeCountdown: updated));
    } else {
      final remaining = current.remainingSeconds;
      final targetEpoch =
          DateTime.now().millisecondsSinceEpoch + (remaining * 1000);
      final updated = current.copyWith(
        isRunning: true,
        targetEpochMs: targetEpoch,
      );
      _commit(_target.copyWith(activeCountdown: updated));
    }
  }

  void resetCountdown() {
    final current = _target.activeCountdown;
    if (current == null) return;
    final updated = current.copyWith(
      isRunning: false,
      remainingSeconds: current.totalSeconds,
      targetEpochMs: 0,
    );
    _commit(_target.copyWith(activeCountdown: updated));
  }

  void adjustCountdownSeconds(int deltaSeconds) {
    final current = _target.activeCountdown;
    if (current == null) return;
    if (current.isRunning) {
      final remaining = (current.calculateRemainingSeconds() + deltaSeconds)
          .clamp(0, 86400);
      final targetEpoch =
          DateTime.now().millisecondsSinceEpoch + (remaining * 1000);
      final updated = current.copyWith(
        remainingSeconds: remaining,
        targetEpochMs: targetEpoch,
      );
      _commit(_target.copyWith(activeCountdown: updated));
    } else {
      final remaining = (current.remainingSeconds + deltaSeconds).clamp(
        0,
        86400,
      );
      final updated = current.copyWith(remainingSeconds: remaining);
      _commit(_target.copyWith(activeCountdown: updated));
    }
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

  void toggleSplash() {
    if (_target.contentType == ContentType.splash &&
        _target.isLive &&
        !_target.isBlack &&
        !_target.isClear) {
      if (_preSplashState != null) {
        _commit(
          _preSplashState!.copyWith(isLive: true, isBlack: false, isClear: false),
        );
        if (_preSplashState!.contentType == ContentType.video) {
          sendVideoCommand('video_play');
        }
        _preSplashState = null;
      } else {
        _commit(
          _target.copyWith(contentType: ContentType.scripture, isLive: true),
        );
      }
    } else {
      showSplash();
    }
  }

  void toggleLogo() => toggleSplash();

  /// Puts the splash / branding screen on the projector regardless of the current content.
  void showSplash() {
    if (_target.contentType != ContentType.splash) {
      _preSplashState = _target;
    }
    _commit(
      _target.copyWith(
        contentType: ContentType.splash,
        isLive: true,
        isBlack: false,
        isClear: false,
      ),
    );
  }

  void showLogo() => showSplash();

  void setSplash() => toggleSplash();
  void setLogo() => toggleSplash();

  /// Replaces the church branding / splash config (name, tagline, template, photo).
  void updateChurchSplash(ChurchSplashInfo splash) {
    _commit(_target.copyWith(churchSplash: splash));
  }

  void updateChurchLogo(ChurchSplashInfo logo) => updateChurchSplash(logo);
  void updateSplash(ChurchSplashInfo splash) => updateChurchSplash(splash);

  /// Cycles to the next available splash template in SplashTemplateStore.
  void nextSplashTemplate() {
    final store = SplashTemplateStore.instance;
    final templates = store.templates;
    if (templates.isEmpty) return;
    final currentId = _target.churchSplash.id;
    int idx = templates.indexWhere((t) => t.id == currentId);
    if (idx == -1) {
      idx = templates.indexWhere((t) => t.template == _target.churchSplash.template);
    }
    final nextIdx = idx == -1 ? 0 : (idx + 1) % templates.length;
    updateChurchSplash(templates[nextIdx]);
    if (_target.contentType == ContentType.splash) {
      showSplash();
    }
  }

  void nextLogoTemplate() => nextSplashTemplate();

  /// Cycles to the previous available splash template in SplashTemplateStore.
  void prevSplashTemplate() {
    final store = SplashTemplateStore.instance;
    final templates = store.templates;
    if (templates.isEmpty) return;
    final currentId = _target.churchSplash.id;
    int idx = templates.indexWhere((t) => t.id == currentId);
    if (idx == -1) {
      idx = templates.indexWhere((t) => t.template == _target.churchSplash.template);
    }
    final prevIdx = idx <= 0 ? templates.length - 1 : idx - 1;
    updateChurchSplash(templates[prevIdx]);
    if (_target.contentType == ContentType.splash) {
      showSplash();
    }
  }

  void prevLogoTemplate() => prevSplashTemplate();

  void updateTheme(DisplayThemeConfig newTheme) {
    _commit(_target.copyWith(theme: newTheme));
  }

  /// Zooms the projected image by [delta] (Ctrl+/Ctrl− on the operator
  /// console), clamped to a sane range. Honours rehearsal mode like every
  /// other display mutation.
  void zoomImage(double delta) {
    final next = (_target.imageZoom + delta).clamp(0.5, 4.0);
    _commit(_target.copyWith(imageZoom: next));
  }

  void resetImageZoom() {
    _commit(_target.copyWith(imageZoom: 1.0));
  }

  // ── Video Playback Controls ─────────────────────────────────────────────

  /// Sends a video IPC command to all sub-windows (projectors).
  Future<void> sendVideoCommand(
    String method, [
    Map<String, dynamic>? args,
  ]) async {
    try {
      final current = await WindowController.fromCurrentEngine();
      final windows = await WindowController.getAll();
      for (final wc in windows) {
        if (wc.windowId == current.windowId) continue;
        try {
          await wc
              .invokeMethod(method, args)
              .timeout(const Duration(milliseconds: 1500));
        } catch (_) {}
      }
    } catch (_) {}
  }

  void playVideo() {
    _commit(_target.copyWith(isVideoPlaying: true));
    sendVideoCommand('video_play');
  }

  void pauseVideo() {
    _commit(_target.copyWith(isVideoPlaying: false));
    sendVideoCommand('video_pause');
  }

  void toggleVideoPlay() {
    final next = !_target.isVideoPlaying;
    _commit(_target.copyWith(isVideoPlaying: next));
    sendVideoCommand('video_toggle');
  }

  void seekVideo(Duration position) {
    _commit(_target.copyWith(videoPositionMs: position.inMilliseconds));
    sendVideoCommand('video_seek', {'positionMs': position.inMilliseconds});
  }

  void restartVideo() {
    _commit(_target.copyWith(videoPositionMs: 0, isVideoPlaying: true));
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
    _commit(
      _target.copyWith(
        isVideoPlaying: false,
        videoPositionMs: 0,
        activeVideoPath: '',
        contentType: ContentType.splash,
      ),
    );
  }

  /// Called when the projector reports playback position / duration back to
  /// the main window over IPC.
  void updateVideoProgress(int positionMs, int durationMs, {bool? isPlaying}) {
    final cur = _target;
    if (cur.contentType != ContentType.video) return;
    final updated = cur.copyWith(
      videoPositionMs: positionMs,
      videoDurationMs: durationMs,
      isVideoPlaying: isPlaying ?? cur.isVideoPlaying,
    );
    if (_previewMode) {
      _previewState = updated;
      notifyListeners();
    } else {
      _state = updated;
      _stateGeneration++; notifyListeners();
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

  /// Updates properties of the active alert.
  void updateLiveAlert(AlertItem alert) {
    _commit(_target.copyWith(activeAlert: alert));
  }
}
