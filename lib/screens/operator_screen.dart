import 'dart:async' show unawaited;
import 'dart:convert';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import '../services/bible_engine.dart';
import '../services/deepgram_live_service.dart';
import '../services/display_sync.dart';
import '../services/logger.dart';
import '../services/secure_settings.dart';
import '../services/song_engine.dart';
import '../services/speech_citation_controller.dart';
import '../services/theme_service.dart';
import '../services/transcript_corrector.dart';
import '../widgets/glass_snackbar.dart';
import '../widgets/sanctuary_background.dart';
import '../widgets/settings_modal.dart';

import 'operator/live_monitor_pane.dart';
import 'operator/media_view.dart';
import 'operator/operator_header.dart';
import 'operator/operator_sidebar.dart';
import 'operator/scriptures_view.dart';
import 'operator/songs_view.dart';

class OperatorScreen extends StatefulWidget {
  const OperatorScreen({super.key});

  @override
  State<OperatorScreen> createState() => _OperatorScreenState();
}

class _OperatorScreenState extends State<OperatorScreen> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  final SongEngine _songEngine = SongEngine.instance;
  final FocusNode _keyboardFocusNode = FocusNode();

  String _activeTab = 'scriptures'; // 'scriptures', 'ai', 'songs', 'media'
  String _activeTranslation = 'KJV';
  bool _autoPush = false;
  String _apiKey = '';

  // AI Speech State
  bool _isListening = false;
  int _snackTestIndex = 0;
  double _audioLevel = 0.0;
  final List<TranscriptItem> _transcriptHistory = [];
  String _currentInterim = '';
  BibleTestamentFilter _aiTestamentFilter = BibleTestamentFilter.all;
  DeepgramLiveService? _liveService;
  // Owns the citation-detection pipeline (rolling window, LLM correction
  // batching, auto-push guards) — see SpeechCitationController.
  late final SpeechCitationController _speechController;

  // Multi-Screen State
  bool _isMultiScreen = false;
  List<Display> _availableDisplays = [];
  Display? _selectedDisplay;

  // Scripture State
  String _browseBook = 'Genesis';
  int _browseChapter = 1;
  List<VerseItem> _browseVerses = [];
  List<VerseItem> _chapterVerses = [];

  // Song State
  SongItem? _selectedSong;

  @override
  void initState() {
    super.initState();
    _initScreens();
    _selectedSong = _songEngine.songs.isNotEmpty
        ? _songEngine.songs.first
        : null;
    _displaySync.addListener(_onDisplaySyncUpdate);
    _speechController = SpeechCitationController(
      getTranslation: () => _activeTranslation,
      getTestamentFilter: () => _aiTestamentFilter,
      isAutoPushEnabled: () => _autoPush,
      onDetectedVersesChanged: () {
        if (mounted) setState(() {});
      },
      onAutoPush: _selectVerse,
    );
    // Load settings first so _activeTranslation is correct before we load
    // the browse chapter or kick off pre-warming.
    _loadSettingsThenInit();
  }

  Future<void> _loadSettingsThenInit() async {
    await _loadSettings();
    await _loadBrowseChapter();
    BibleEngine.preWarmTranslations(priority: _activeTranslation);

    // If a verse is already live from previous state, sync it with the active translation
    final live = _displaySync.state.activeScripture;
    if (live != null &&
        live.translation.toUpperCase() != _activeTranslation.toUpperCase()) {
      final updatedText = await BibleEngine.getVerseText(
        live.reference,
        translation: _activeTranslation,
      );
      _displaySync.setLiveVerse(
        VerseItem(
          reference: live.reference,
          book: live.book,
          chapter: live.chapter,
          verse: live.verse,
          text: updatedText,
          translation: _activeTranslation,
        ),
      );
    }
  }

  @override
  void dispose() {
    _displaySync.removeListener(_onDisplaySyncUpdate);
    _liveService?.stop();
    _speechController.dispose();
    _keyboardFocusNode.dispose();
    super.dispose();
  }

  void _onDisplaySyncUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final secrets = await SecureSettings.load();
    setState(() {
      _apiKey = secrets.deepgramKey;
      _autoPush = prefs.getBool('rhema_auto_push') ?? false;
      _activeTranslation =
          prefs.getString('rhema_default_translation') ?? 'KJV';
    });
    // Push the transcript-correction config into the service.
    TranscriptCorrector.apiKey = secrets.correctionKey;
    TranscriptCorrector.baseUrl =
        prefs.getString('rhema_correction_base_url') ??
        TranscriptCorrector.defaultBaseUrl;
    TranscriptCorrector.model =
        prefs.getString('rhema_correction_model') ??
        TranscriptCorrector.defaultModel;
    TranscriptCorrector.enabled =
        prefs.getBool('rhema_correction_enabled') ?? false;
  }

  Future<void> _initScreens() async {
    try {
      final displays = await screenRetriever.getAllDisplays();
      if (mounted) {
        setState(() {
          _availableDisplays = displays;
          _isMultiScreen = displays.length > 1;
          if (_selectedDisplay == null ||
              !displays.any((d) => d.id == _selectedDisplay!.id)) {
            _selectedDisplay = displays.length > 1
                ? displays[1]
                : (displays.isNotEmpty ? displays.first : null);
          }
        });
      }
    } catch (e) {
      Logger.error('Screen detection error: $e');
    }
  }

  Future<void> _loadBrowseChapter() async {
    final verses = await BibleEngine.getChapterVerses(
      _browseBook,
      _browseChapter,
      translation: _activeTranslation,
    );
    if (mounted) {
      setState(() {
        _browseVerses = verses;
        _chapterVerses = verses;
      });
    }
  }

  Future<void> _loadChapterForVerse(String ref) async {
    final parsed = BibleEngine.parseReferenceString(ref);
    if (parsed != null) {
      final verses = await BibleEngine.getChapterVerses(
        parsed.book,
        parsed.chapter,
        translation: _activeTranslation,
      );
      if (mounted) {
        setState(() {
          _browseBook = parsed.book;
          _browseChapter = parsed.chapter;
          _chapterVerses = verses;
          _browseVerses = verses;
        });
      }
    }
  }

  void _selectVerse(VerseItem verse) async {
    VerseItem verseToPush = verse;
    if (verse.translation != _activeTranslation) {
      final updatedText = await BibleEngine.getVerseText(
        verse.reference,
        translation: _activeTranslation,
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
    _displaySync.setLiveVerse(verseToPush);
    _loadChapterForVerse(verseToPush.reference);
  }

  void _nextVerse() async {
    final active = _displaySync.state.activeScripture;
    if (active != null) {
      final next = await BibleEngine.getNextVerse(
        active.reference,
        translation: _activeTranslation,
      );
      if (next != null) {
        _selectVerse(next);
      }
    }
  }

  void _prevVerse() async {
    final active = _displaySync.state.activeScripture;
    if (active != null) {
      final prev = await BibleEngine.getPrevVerse(
        active.reference,
        translation: _activeTranslation,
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
    // Fire-and-forget — no need to await prefs before loading chapter.
    SharedPreferences.getInstance().then(
      (prefs) => prefs.setString('rhema_default_translation', newTranslation),
    );
    await _loadBrowseChapter();

    // If a verse is currently live or in monitor, update it to the new translation immediately.
    final live = _displaySync.state.activeScripture;
    if (live != null) {
      final updatedText = await BibleEngine.getVerseText(
        live.reference,
        translation: newTranslation,
      );
      _displaySync.setLiveVerse(
        VerseItem(
          reference: live.reference,
          book: live.book,
          chapter: live.chapter,
          verse: live.verse,
          text: updatedText,
          translation: newTranslation,
        ),
      );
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
          _audioLevel = 0.0;
        });
      }
      await _liveService?.stop();
    } else {
      if (_apiKey.isEmpty) {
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
        apiKey: _apiKey,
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
          setState(() => _currentInterim = interim);
        },
        onVolume: (lvl) {
          if (mounted) setState(() => _audioLevel = lvl);
        },
        onStatus: (st) => Logger.info('Deepgram Status: $st'),
        onError: (err) {
          if (!mounted) return;
          setState(() {
            _isListening = false;
            _audioLevel = 0.0;
          });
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
              _audioLevel = 0.0;
            });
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

  void _launchProjectorWindow() async {
    try {
      await _initScreens();
      final targetDisplay =
          _selectedDisplay ??
          (_availableDisplays.length > 1
              ? _availableDisplays[1]
              : (_availableDisplays.isNotEmpty
                    ? _availableDisplays.first
                    : null));

      final window = await WindowController.create(
        WindowConfiguration(
          arguments: json.encode({
            'route': '/tv',
            'isTv': true,
            'targetDisplayId': targetDisplay?.id,
            'targetX': targetDisplay?.visiblePosition?.dx ?? 0.0,
            'targetY': targetDisplay?.visiblePosition?.dy ?? 0.0,
            'targetWidth': targetDisplay?.size.width ?? 1920.0,
            'targetHeight': targetDisplay?.size.height ?? 1080.0,
          }),
        ),
      );

      await window.show();
      if (mounted) {
        GlassSnackbar.show(
          context,
          type: SnackType.success,
          title: 'Projector Window Launched',
          message: 'TV display window opened on ${targetDisplay?.name ?? "external display"}.',
        );
      }
    } catch (e) {
      Logger.error('Error launching projector window: $e');
      if (mounted) {
        GlassSnackbar.show(
          context,
          type: SnackType.error,
          title: 'Projector Window Error',
          message: 'Failed to launch display window: $e',
        );
      }
    }
  }

  void _openSettingsDialog() {
    SettingsModal.show(
      context,
      apiKey: _apiKey,
      autoPush: _autoPush,
      defaultTranslation: _activeTranslation,
      correctionKey: TranscriptCorrector.apiKey,
      correctionBaseUrl: TranscriptCorrector.baseUrl,
      correctionModel: TranscriptCorrector.model,
      correctionEnabled: TranscriptCorrector.enabled,
      onSave: (result) async {
        setState(() {
          _apiKey = result.deepgramKey;
          _autoPush = result.autoPush;
          _activeTranslation = result.translation;
        });
        await _loadBrowseChapter();
        final live = _displaySync.state.activeScripture;
        if (live != null) {
          final updatedText = await BibleEngine.getVerseText(
            live.reference,
            translation: result.translation,
          );
          _displaySync.setLiveVerse(
            VerseItem(
              reference: live.reference,
              book: live.book,
              chapter: live.chapter,
              verse: live.verse,
              text: updatedText,
              translation: result.translation,
            ),
          );
        }
        if (mounted) {
          GlassSnackbar.show(
            context,
            type: SnackType.success,
            title: 'Settings Saved',
            message: 'Preferences updated (${result.translation}).',
            duration: const Duration(seconds: 2),
          );
        }
      },
    );
  }

  /// Toggles the LLM transcript-correction pass from the live strip and
  /// persists the choice so it survives restarts (same key as Settings).
  void _setCorrectionEnabled(bool enabled) {
    TranscriptCorrector.enabled = enabled;
    SharedPreferences.getInstance().then(
      (prefs) => prefs.setBool('rhema_correction_enabled', enabled),
    );
    if (mounted) {
      setState(() {});
      GlassSnackbar.show(
        context,
        type: enabled ? SnackType.info : SnackType.warning,
        title: enabled ? 'AI Correction Enabled' : 'AI Correction Disabled',
        message: enabled
            ? 'LLM will refine spoken scripture transcripts.'
            : 'Using offline dictionary correction only.',
        duration: const Duration(seconds: 2),
      );
    }
  }

  void _toggleRehearsal() {
    _displaySync.toggleRehearsal();
    final isRehearsing = _displaySync.rehearsalMode;
    if (mounted) {
      GlassSnackbar.show(
        context,
        type: isRehearsing ? SnackType.info : SnackType.success,
        title: isRehearsing ? 'Rehearsal Mode (F6)' : 'Live Mode Active',
        message: isRehearsing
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

  void _handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent) {
      // If the user is currently typing in an input/search field, let Left/Right arrows move the text cursor
      final isInputFocused =
          FocusManager.instance.primaryFocus?.context?.widget is EditableText;

      if (event.logicalKey == LogicalKeyboardKey.arrowRight ||
          event.logicalKey == LogicalKeyboardKey.pageDown) {
        if (!isInputFocused ||
            event.logicalKey == LogicalKeyboardKey.pageDown) {
          _nextVerse();
        }
      } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
          event.logicalKey == LogicalKeyboardKey.pageUp) {
        if (!isInputFocused || event.logicalKey == LogicalKeyboardKey.pageUp) {
          _prevVerse();
        }
      } else if (event.logicalKey == LogicalKeyboardKey.keyM &&
          HardwareKeyboard.instance.isControlPressed) {
        _toggleListening();
      } else if (HardwareKeyboard.instance.isControlPressed) {
        // Ctrl+/Ctrl− zoom the projected image; Ctrl+0 resets.
        final key = event.logicalKey;
        if (key == LogicalKeyboardKey.equal ||
            key == LogicalKeyboardKey.numpadAdd) {
          _displaySync.zoomImage(0.1);
        } else if (key == LogicalKeyboardKey.minus ||
            key == LogicalKeyboardKey.numpadSubtract) {
          _displaySync.zoomImage(-0.1);
        } else if (key == LogicalKeyboardKey.digit0 ||
            key == LogicalKeyboardKey.numpad0) {
          _displaySync.resetImageZoom();
        }
      } else if (event.logicalKey == LogicalKeyboardKey.f4) {
        _displaySync.toggleLogo();
      } else if (event.logicalKey == LogicalKeyboardKey.f5) {
        _launchProjectorWindow();
      } else if (event.logicalKey == LogicalKeyboardKey.f6) {
        _toggleRehearsal();
      } else if (event.logicalKey == LogicalKeyboardKey.f12) {
        // Dev trigger: cycles snackbar variants so the styling (width,
        // corners, progress-bar alignment) can be eyeballed on demand.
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
      }
    }
  }

  Widget _buildCenterWorkspace() {
    switch (_activeTab) {
      case 'songs':
        return SongsView(
          selectedSong: _selectedSong,
          onSelectSong: (song) => setState(() => _selectedSong = song),
          onSongAdded: () {
            setState(() {
              _selectedSong = _songEngine.songs.isNotEmpty
                  ? _songEngine.songs.first
                  : null;
            });
          },
        );
      case 'media':
        return MediaView(onRefresh: () => setState(() {}));
      case 'scriptures':
      default:
        return ScripturesView(
          activeTranslation: _activeTranslation,
          onSelectVerse: _selectVerse,
          onPrevVerse: _prevVerse,
          onNextVerse: _nextVerse,
          browseBook: _browseBook,
          browseChapter: _browseChapter,
          browseVerses: _browseVerses,
          chapterVerses: _chapterVerses,
          onChapterChanged: (book, chapter) {
            setState(() {
              _browseBook = book;
              _browseChapter = chapter;
            });
            _loadBrowseChapter();
          },
          onCopyVerse: _copyVerseToClipboard,
          isListening: _isListening,
          autoPush: _autoPush,
          onAutoPushChanged: (val) {
            setState(() => _autoPush = val);
            SharedPreferences.getInstance().then(
              (prefs) => prefs.setBool('rhema_auto_push', val),
            );
          },
          transcriptHistory: _transcriptHistory,
          currentInterim: _currentInterim,
          detectedVerses: _speechController.detectedVerses,
          testamentFilter: _aiTestamentFilter,
          onTestamentFilterChanged: (filter) {
            setState(() => _aiTestamentFilter = filter);
          },
          correctionEnabled: TranscriptCorrector.enabled,
          correctionBusy: _speechController.correctionBusy,
          correctionRaw: _speechController.lastCorrectedRaw,
          correctionText: _speechController.lastCorrectedText,
          onCorrectionChanged: _setCorrectionEnabled,
          correctionKeyConfigured: TranscriptCorrector.apiKey.trim().isNotEmpty,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return KeyboardListener(
      focusNode: _keyboardFocusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
        backgroundColor: colors.scaffoldBackground,
        body: SanctuaryBackground(
          child: Column(
            children: [
              // 1. Top Master Broadcast Bar (Glassmorphic Header)
              OperatorHeader(
                isListening: _isListening,
                audioLevel: _audioLevel,
                onToggleListening: _toggleListening,
                onLaunchProjector: _launchProjectorWindow,
                onOpenSettings: _openSettingsDialog,
                isRehearsing: _displaySync.rehearsalMode,
                onToggleRehearsal: _toggleRehearsal,
              ),

              // 2. Main Studio Content Area (3-Column Layout)
              Expanded(
                child: Row(
                  children: [
                    // Left Navigation Sidebar
                    OperatorSidebar(
                      activeTab: _activeTab,
                      onSelectTab: (tab) => setState(() => _activeTab = tab),
                      isMultiScreen: _isMultiScreen,
                      activeTranslation: _activeTranslation,
                      onSelectTranslation: _changeTranslation,
                      availableDisplays: _availableDisplays,
                      selectedDisplay: _selectedDisplay,
                      onSelectDisplay: (d) =>
                          setState(() => _selectedDisplay = d),
                      onRescanDisplays: _initScreens,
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
        ),
      ),
    );
  }
}
