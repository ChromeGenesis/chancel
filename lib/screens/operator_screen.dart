import 'dart:async' show unawaited;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../services/bible_engine.dart';
import '../services/bible_engine_interlinear.dart';
import '../services/deepgram_live_service.dart';
import '../services/display_service.dart';
import '../services/display_sync.dart';
import '../services/logger.dart';
import '../services/schedule_tray_service.dart';
import '../services/settings_service.dart';
import '../services/song_engine.dart';
import '../services/speech_citation_controller.dart';
import '../services/theme_service.dart';
import '../widgets/glass_snackbar.dart';
import '../widgets/keyboard_shortcut_guide.dart';
import '../widgets/sanctuary_background.dart';
import '../widgets/settings_modal.dart';
import '../widgets/video_thumbnail_worker.dart';

import 'operator/live_monitor_pane.dart';
import 'operator/media_library_view.dart';
import 'operator/operator_header.dart';
import 'operator/operator_sidebar.dart';
import 'operator/operator_window_helper.dart';
import 'operator/order_of_service_view.dart';
import 'operator/scriptures_view.dart';
import 'operator/service_deck_view.dart';
import 'operator/songs_view.dart';

class OperatorScreen extends StatefulWidget {
  const OperatorScreen({super.key});

  @override
  State<OperatorScreen> createState() => _OperatorScreenState();
}

class _OperatorScreenState extends State<OperatorScreen> with WindowListener {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  final DisplayService _displayService = DisplayService.instance;
  final SettingsService _settings = SettingsService.instance;
  final SongEngine _songEngine = SongEngine.instance;
  final FocusNode _keyboardFocusNode = FocusNode();
  final FocusNode _scripturesSearchFocusNode = FocusNode();
  final FocusNode _songsSearchFocusNode = FocusNode();
  final FocusNode _serviceDeckSearchFocusNode = FocusNode();
  final FocusNode _mediaSearchFocusNode = FocusNode();

  OperatorWorkspace _activeTab = OperatorWorkspace.scriptures;
  String _activeTranslation = 'KJV';

  // AI Speech State
  bool _isListening = false;
  int _snackTestIndex = 0;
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
  String _browseBook = 'Genesis';
  int _browseChapter = 1;
  List<VerseItem> _browseVerses = [];
  List<VerseItem> _chapterVerses = [];

  // ── Interlinear (KJV S) ────────────────────────────────────────────
  // Populated when _activeTranslation == 'KJV S'. Maps
  // "book|chapter|verse" → interlinear word list. Capped: every visited
  // chapter used to accumulate word lists forever.
  static const int _interlinearCacheCap = 2000;
  final Map<String, List<InterlinearWord>> _interlinearCache = {};

  void _cacheInterlinear(String key, List<InterlinearWord> words) {
    // Refresh recency, then evict oldest-inserted entries over the cap.
    _interlinearCache.remove(key);
    _interlinearCache[key] = words;
    while (_interlinearCache.length > _interlinearCacheCap) {
      _interlinearCache.remove(_interlinearCache.keys.first);
    }
  }

  bool get _isStrongs => _activeTranslation.toUpperCase() == 'KJV S';

  /// Loads interlinear data for all verses in the current chapter.
  /// Loads interlinear data for all verses in the current chapter, batching
  /// ~16 queries in parallel — sequential awaits made long chapters (Psalm
  /// 119 = 176 verses) render ~16× slower than necessary.
  Future<void> _loadInterlinearForChapter(List<VerseItem> verses) async {
    const batchSize = 16;
    for (var i = 0; i < verses.length; i += batchSize) {
      final batch = verses.skip(i).take(batchSize);
      await Future.wait(
        batch.map((v) async {
          final key = '${v.book}|${v.chapter}|${v.verse}';
          final cached = _interlinearCache.remove(key);
          if (cached != null) {
            _interlinearCache[key] = cached; // refresh recency
            return;
          }
          final words = await BibleInterlinear.getVerseInterlinear(
            v.book,
            v.chapter,
            v.verse,
          );
          if (mounted) {
            _cacheInterlinear(key, words);
          }
        }),
      );
      if (!mounted) return;
    }
    if (mounted) setState(() {});
  }

  /// Hydrates interlinear data for search results (KJV S mode only) so the
  /// result tiles render Strong's numbers immediately — previously only the
  /// tapped verse got fetched, leaving every other result plain until tapped.
  Future<void> _hydrateInterlinearForResults(List<VerseItem> verses) async {
    if (!_isStrongs || verses.isEmpty) return;
    final missing = verses
        .where(
          (v) => !_interlinearCache.containsKey(
            '${v.book}|${v.chapter}|${v.verse}',
          ),
        )
        .toList();
    if (missing.isEmpty) return;
    await _loadInterlinearForChapter(missing);
  }

  // Song State
  SongItem? _selectedSong;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    _activeTranslation = _settings.defaultTranslation;
    final activeSongId = _displaySync.state.activeSongSlide?.songId;
    final activeSong = activeSongId != null
        ? _songEngine.getSongById(activeSongId)
        : null;
    _selectedSong =
        activeSong ??
        (_songEngine.songs.isNotEmpty ? _songEngine.songs.first : null);
    _settings.addListener(_onSettingsUpdate);
    _displayService.addListener(_onDisplayUpdate);
    _displaySync.addListener(_onDisplayUpdate);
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

  void _onDisplayUpdate() {
    if (mounted) setState(() {});
  }

  void _onSettingsUpdate() {
    if (!mounted) return;
    if (_activeTranslation != _settings.defaultTranslation) {
      setState(() => _activeTranslation = _settings.defaultTranslation);
      _loadBrowseChapter();
    } else {
      setState(() {});
    }
  }

  Future<void> _loadInitialScriptures() async {
    final dbCode = _isStrongs ? 'KJV' : _activeTranslation;
    await BibleEngine.preWarmTranslations(priority: dbCode);
    await _loadBrowseChapter();
    unawaited(_songEngine.loadSongsAsync());

    // If a verse is already live from previous state, sync it with the active translation
    final live = _displaySync.state.activeScripture;
    if (live != null &&
        _displaySync.state.contentType == ContentType.scripture &&
        live.translation.toUpperCase() != _activeTranslation.toUpperCase()) {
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

    await windowManager.destroy();
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    HardwareKeyboard.instance.removeHandler(_handleGlobalKeyEvent);
    _settings.removeListener(_onSettingsUpdate);
    _displayService.removeListener(_onDisplayUpdate);
    _displaySync.removeListener(_onDisplayUpdate);
    _liveService?.stop();
    _speechController.dispose();
    _keyboardFocusNode.dispose();
    _scripturesSearchFocusNode.dispose();
    _songsSearchFocusNode.dispose();
    _serviceDeckSearchFocusNode.dispose();
    _mediaSearchFocusNode.dispose();
    _micLevel.dispose();
    _currentInterim.dispose();
    super.dispose();
  }

  Future<void> _loadBrowseChapter() async {
    final dbCode = _isStrongs ? 'KJV' : _activeTranslation;
    final verses = await BibleEngine.getChapterVerses(
      _browseBook,
      _browseChapter,
      translation: dbCode,
    );
    if (mounted) {
      setState(() {
        _browseVerses = verses;
        _chapterVerses = verses;
      });
      if (_isStrongs) {
        await _loadInterlinearForChapter(verses);
      }
    }
  }

  Future<void> _loadChapterForVerse(String ref) async {
    final parsed = BibleEngine.parseReferenceString(ref);
    if (parsed != null) {
      if (_browseBook == parsed.book && _browseChapter == parsed.chapter) {
        return; // Already viewing this chapter — skip redundant async query and list rebuild
      }
      final dbCode = _isStrongs ? 'KJV' : _activeTranslation;
      final verses = await BibleEngine.getChapterVerses(
        parsed.book,
        parsed.chapter,
        translation: dbCode,
      );
      if (mounted) {
        setState(() {
          _browseBook = parsed.book;
          _browseChapter = parsed.chapter;
          _chapterVerses = verses;
          _browseVerses = verses;
        });
        if (_isStrongs) {
          await _loadInterlinearForChapter(verses);
        }
      }
    }
  }

  /// Fetches [verse] text in [translation] and updates the display state without
  /// overriding an active non-scripture presentation (e.g. Splash, Song, Video).
  Future<void> _updateLiveVerseTranslation(
    VerseItem verse,
    String translation,
  ) async {
    final isStrongs = translation.toUpperCase() == 'KJV S';
    final dbCode = isStrongs ? 'KJV' : translation;
    final updatedText = await BibleEngine.getVerseText(
      verse.reference,
      translation: dbCode,
    );
    final updatedVerse = VerseItem(
      reference: verse.reference,
      book: verse.book,
      chapter: verse.chapter,
      verse: verse.verse,
      text: updatedText,
      translation: translation,
    );
    if (isStrongs) {
      final words = await BibleInterlinear.getVerseInterlinear(
        updatedVerse.book,
        updatedVerse.chapter,
        updatedVerse.verse,
      );
      final data = words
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
      _displaySync.updateActiveScripture(updatedVerse, words: data);
    } else {
      _displaySync.updateActiveScripture(updatedVerse);
    }
  }

  Future<void> _selectVerse(VerseItem verse) async {
    VerseItem verseToPush = verse;
    final dbCode = _isStrongs ? 'KJV' : _activeTranslation;
    if (verse.translation.toUpperCase() != _activeTranslation.toUpperCase()) {
      final updatedText = await BibleEngine.getVerseText(
        verse.reference,
        translation: dbCode,
      );
      verseToPush = VerseItem(
        reference: verse.reference,
        book: verse.book,
        chapter: verse.chapter,
        verse: verse.verse,
        text: updatedText,
        translation: _activeTranslation,
      );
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
      _cacheInterlinear(key, words);
      if (mounted) setState(() {});
      final data = words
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
      final dbCode = _isStrongs ? 'KJV' : _activeTranslation;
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
      final dbCode = _isStrongs ? 'KJV' : _activeTranslation;
      final prev = await BibleEngine.getPrevVerse(
        active.reference,
        translation: dbCode,
      );
      if (prev != null) {
        _selectVerse(prev);
      }
    }
  }

  Future<void> _changeTranslation(String newTranslation) async {
    if (_activeTranslation == newTranslation) return;
    setState(() {
      _activeTranslation = newTranslation;
    });
    _settings.defaultTranslation = newTranslation;
    await _loadBrowseChapter();

    // If a verse is currently live or in monitor, update it to the new translation immediately.
    final live = _displaySync.state.activeScripture;
    if (live != null) {
      await _updateLiveVerseTranslation(live, newTranslation);
    }
    if (mounted) {
      GlassSnackbar.show(
        context,
        type: SnackType.info,
        title: 'Translation Changed',
        message: 'Active Bible translation set to $newTranslation.',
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
      await _liveService?.stop();
    } else {
      if (_settings.deepgramApiKey.isEmpty) {
        GlassSnackbar.show(
          context,
          type: SnackType.warning,
          title: 'API Key required',
          message: 'Please add your Deepgram API Key in Settings first.',
        );
        _openSettingsDialog();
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
          if (!mounted) return;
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

  void _openSettingsDialog() {
    SettingsModal.show(
      context,
      onSaved: (changes) async {
        _activeTranslation = _settings.defaultTranslation;
        await _loadBrowseChapter();
        final live = _displaySync.state.activeScripture;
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
    Clipboard.setData(
      ClipboardData(
        text: '${verse.reference} (${verse.translation})\n"${verse.text}"',
      ),
    );
    GlassSnackbar.show(
      context,
      type: SnackType.success,
      title: 'Copied to clipboard',
      message: 'Copied "${verse.reference}" to clipboard',
      duration: const Duration(seconds: 2),
    );
  }

  void _advanceSongSlide({required bool forward}) {
    final song = _selectedSong;
    if (song == null || song.sections.isEmpty) return;
    final activeSlide = _displaySync.state.activeSongSlide;
    final isCurrentSongLive =
        _displaySync.state.contentType == ContentType.song &&
        activeSlide?.songId == song.id;

    if (!isCurrentSongLive) {
      return;
    }

    final currentIndex = activeSlide?.slideIndex ?? 0;
    final targetIndex = forward
        ? (currentIndex + 1).clamp(0, song.sections.length - 1)
        : (currentIndex - 1).clamp(0, song.sections.length - 1);

    if (targetIndex != currentIndex) {
      final section = song.sections[targetIndex];
      _displaySync.setLiveSongSlide(
        LiveSongSlidePayload(
          songId: song.id,
          songTitle: song.title,
          songArtist: song.artist,
          sectionName: section.name,
          lines: section.lines,
          slideIndex: targetIndex,
          totalSlides: song.sections.length,
        ),
      );
    }
  }

  bool _handleGlobalKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return false;

    // If a modal dialog/sheet/popup is open, do not intercept keyboard events!
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      return false;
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
        _mediaSearchFocusNode.hasFocus;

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
          _mediaSearchFocusNode.requestFocus();
          break;
        case OperatorWorkspace.orderOfService:
          break;
      }
      return true;
    }

    if (event.logicalKey == LogicalKeyboardKey.keyS &&
        HardwareKeyboard.instance.isControlPressed) {
      _openSettingsDialog();
      return true;
    }

    if (event.logicalKey == LogicalKeyboardKey.keyM &&
        HardwareKeyboard.instance.isControlPressed) {
      _toggleListening();
      return true;
    }

    if (event.logicalKey == LogicalKeyboardKey.slash &&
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
      }
    }

    if (event.logicalKey == LogicalKeyboardKey.f4) {
      _displaySync.toggleSplash();
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.f5) {
      _launchProjectorWindow();
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.f6) {
      _togglePreview();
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
      if (_activeTab == OperatorWorkspace.songs && _selectedSong != null) {
        final song = _selectedSong!;
        if (song.sections.isNotEmpty) {
          final activeSlide = _displaySync.state.activeSongSlide;
          final isCurrentSongLive =
              _displaySync.state.contentType == ContentType.song &&
              activeSlide?.songId == song.id;
          final slideIndex = isCurrentSongLive
              ? (activeSlide?.slideIndex ?? 0)
              : 0;
          final section =
              song.sections[slideIndex < song.sections.length ? slideIndex : 0];
          _displaySync.setLiveSongSlide(
            LiveSongSlidePayload(
              songId: song.id,
              songTitle: song.title,
              songArtist: song.artist,
              sectionName: section.name,
              lines: section.lines,
              slideIndex: slideIndex,
              totalSlides: song.sections.length,
            ),
          );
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
      if (_activeTab == OperatorWorkspace.scriptures) {
        final dropdownOpen =
            _scripturesViewKey.currentState?.isTranslationDropdownOpen ?? false;
        if (!dropdownOpen) {
          _scripturesViewKey.currentState?.openTranslationDropdown(
            selectNext: true,
          );
        }
        return true;
      } else if (_activeTab == OperatorWorkspace.songs) {
        _songsViewKey.currentState?.moveSelection(1);
        return true;
      }
    } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      if (_activeTab == OperatorWorkspace.scriptures) {
        final dropdownOpen =
            _scripturesViewKey.currentState?.isTranslationDropdownOpen ?? false;
        if (!dropdownOpen) {
          _scripturesViewKey.currentState?.openTranslationDropdown(
            selectPrev: true,
          );
        }
        return true;
      } else if (_activeTab == OperatorWorkspace.songs) {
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
          _mediaSearchFocusNode.requestFocus();
          break;
        case OperatorWorkspace.orderOfService:
          break;
      }
    });
  }

  Widget _buildCenterWorkspace() {
    return IndexedStack(
      index: _activeTab.index,
      children: [
        ScripturesView(
          key: _scripturesViewKey,
          activeTranslation: _activeTranslation,
          onSelectTranslation: _changeTranslation,
          searchFocusNode: _scripturesSearchFocusNode,
          onSelectVerse: _selectVerse,
          onPrevVerse: _prevVerse,
          onNextVerse: _nextVerse,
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
          interlinearCache: _isStrongs ? _interlinearCache : null,
          onResultsHydrate: _hydrateInterlinearForResults,
        ),
        SongsView(
          key: _songsViewKey,
          selectedSong: _selectedSong,
          searchFocusNode: _songsSearchFocusNode,
          onSelectSong: (song) {
            if (_selectedSong?.id != song.id) {
              setState(() => _selectedSong = song);
            }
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
          onRefresh: () => setState(() {}),
          searchFocusNode: _serviceDeckSearchFocusNode,
        ),
        MediaLibraryView(
          onRefresh: () => setState(() {}),
          searchFocusNode: _mediaSearchFocusNode,
        ),
        OrderOfServiceView(onRefresh: () => setState(() {})),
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
                  onOpenSettings: _openSettingsDialog,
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
