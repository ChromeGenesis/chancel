import 'dart:async';
import 'dart:convert';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import '../services/bible_engine.dart';
import '../services/deepgram_live_service.dart';
import '../services/display_sync.dart';
import '../services/song_engine.dart';
import '../services/theme_service.dart';
import '../widgets/sanctuary_background.dart';
import '../widgets/settings_modal.dart';

import 'operator/ai_speech_view.dart';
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
  double _audioLevel = 0.0;
  final List<TranscriptItem> _transcriptHistory = [];
  String _currentInterim = '';
  final List<DetectedCitation> _detectedVerses = [];
  BibleTestamentFilter _aiTestamentFilter = BibleTestamentFilter.all;
  DeepgramLiveService? _liveService;
  final ScrollController _transcriptScrollController = ScrollController();
  // Sliding window of recent transcript segments for cross-line citation detection.
  final List<String> _recentSegments = [];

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
    _transcriptScrollController.dispose();
    _keyboardFocusNode.dispose();
    super.dispose();
  }

  void _onDisplaySyncUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _apiKey = prefs.getString('rhema_deepgram_key') ?? '';
      _autoPush = prefs.getBool('rhema_auto_push') ?? false;
      _activeTranslation =
          prefs.getString('rhema_default_translation') ?? 'KJV';
    });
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
      debugPrint('Screen detection error: $e');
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
  }

  void _toggleListening() async {
    if (_isListening) {
      await _liveService?.stop();
      if (mounted) {
        setState(() {
          _isListening = false;
          _audioLevel = 0.0;
        });
      }
    } else {
      if (_apiKey.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Please add your Deepgram API Key in Settings first.',
            ),
          ),
        );
        _openSettingsDialog();
        return;
      }

      _liveService = DeepgramLiveService(
        apiKey: _apiKey,
        onTranscript: (item) {
          if (!mounted) return;
          setState(() {
            _transcriptHistory.add(item);
            if (_transcriptHistory.length > 80) _transcriptHistory.removeAt(0);
          });
          _handleSpeechTranscript(item.text);
          _scrollTranscriptToBottom();
        },
        onInterim: (interim) {
          if (!mounted) return;
          setState(() => _currentInterim = interim);
          _scrollTranscriptToBottom();
        },
        onVolume: (lvl) {
          if (mounted) setState(() => _audioLevel = lvl);
        },
        onStatus: (st) => debugPrint('Deepgram Status: $st'),
        onError: (err) {
          if (!mounted) return;
          setState(() {
            _isListening = false;
            _audioLevel = 0.0;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(err), backgroundColor: Colors.redAccent),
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
      if (mounted) setState(() => _isListening = true);
    }
  }

  void _scrollTranscriptToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_transcriptScrollController.hasClients) {
        _transcriptScrollController.animateTo(
          _transcriptScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _handleSpeechTranscript(String text) async {
    // Keep a rolling window of the last 5 transcript segments so that
    // citations split across consecutive lines (e.g. "Mark" then "3 22")
    // are still detected.
    _recentSegments.add(text);
    if (_recentSegments.length > 5) _recentSegments.removeAt(0);

    final window = List<String>.unmodifiable(_recentSegments);

    // 1. Reference-name detection (e.g. "John 3:16", "Genesis chapter 1").
    final refDetected = BibleEngine.detectBibleReferencesFromWindow(
      window,
      testament: _aiTestamentFilter,
    );

    // 2. Content detection — always searched against KJV, because quoted
    //    phrases in everyday speech ("For God so loved the world") are KJV
    //    phrasing regardless of what translation is currently displayed.
    //    The resolved reference is then fetched in _activeTranslation below.
    final contentDetected = await BibleEngine.detectBibleReferencesFromContent(
      window,
      translation: 'KJV',
      testament: _aiTestamentFilter,
    );

    // Merge, skipping anything already found by reference detection.
    final refRefs = refDetected.map((d) => d.reference).toSet();
    final allDetected = [
      ...refDetected,
      ...contentDetected.where((d) => !refRefs.contains(d.reference)),
    ];

    // Process detections in ranked order
    final newItemsToAdd = <DetectedCitation>[];

    for (final d in allDetected) {
      if (_detectedVerses.any((v) => v.reference == d.reference) ||
          newItemsToAdd.any((v) => v.reference == d.reference)) {
        continue;
      }

      final verseText = d.text.isNotEmpty
          ? d.text
          : await BibleEngine.getVerseText(
              d.reference,
              translation: _activeTranslation,
            );

      final newCitation = DetectedCitation(
        id: '${d.reference}_${DateTime.now().millisecondsSinceEpoch}',
        reference: d.reference,
        text: verseText,
        time: d.time,
        matchedText: d.matchedText,
        translation: _activeTranslation,
      );

      newItemsToAdd.add(newCitation);
    }

    if (newItemsToAdd.isNotEmpty) {
      setState(() {
        // Insert maintaining the top-ranked order at the head of the list
        _detectedVerses.insertAll(0, newItemsToAdd);
        if (_detectedVerses.length > 30) {
          _detectedVerses.removeRange(30, _detectedVerses.length);
        }
      });

      if (_autoPush) {
        // Auto-push the #1 highest-ranked detection from the batch
        final top = newItemsToAdd.first;
        final item = VerseItem(
          reference: top.reference,
          book: top.reference.split(' ').first,
          chapter: 1,
          verse: 1,
          text: top.text,
          translation: _activeTranslation,
        );
        _selectVerse(item);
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
    } catch (e) {
      debugPrint('Error launching projector window: $e');
    }
  }

  void _openSettingsDialog() {
    SettingsModal.show(
      context,
      apiKey: _apiKey,
      autoPush: _autoPush,
      defaultTranslation: _activeTranslation,
      onSave: (newKey, newAutoPush, newTranslation) async {
        setState(() {
          _apiKey = newKey;
          _autoPush = newAutoPush;
          _activeTranslation = newTranslation;
        });
        await _loadBrowseChapter();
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
      },
    );
  }

  void _copyVerseToClipboard(VerseItem verse) {
    Clipboard.setData(
      ClipboardData(
        text: '${verse.reference} (${verse.translation})\n"${verse.text}"',
      ),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Copied "${verse.reference}" to clipboard',
          style: GoogleFonts.outfit(fontSize: 12),
        ),
        duration: const Duration(seconds: 2),
        backgroundColor: const Color(0xFF0F172A),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  void _handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent) {
      // If the user is currently typing in an input/search field, let Left/Right arrows move the text cursor
      final isInputFocused = FocusManager.instance.primaryFocus?.context?.widget is EditableText;

      if (event.logicalKey == LogicalKeyboardKey.arrowRight ||
          event.logicalKey == LogicalKeyboardKey.pageDown) {
        if (!isInputFocused || event.logicalKey == LogicalKeyboardKey.pageDown) {
          _nextVerse();
        }
      } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
          event.logicalKey == LogicalKeyboardKey.pageUp) {
        if (!isInputFocused || event.logicalKey == LogicalKeyboardKey.pageUp) {
          _prevVerse();
        }
      } else if (event.logicalKey == LogicalKeyboardKey.f2) {
        _displaySync.toggleBlack();
      } else if (event.logicalKey == LogicalKeyboardKey.f3) {
        _displaySync.toggleClear();
      } else if (event.logicalKey == LogicalKeyboardKey.f4) {
        _displaySync.toggleLogo();
      } else if (event.logicalKey == LogicalKeyboardKey.f5) {
        _launchProjectorWindow();
      }
    }
  }

  Widget _buildCenterWorkspace() {
    switch (_activeTab) {
      case 'ai':
        return AiSpeechView(
          isListening: _isListening,
          autoPush: _autoPush,
          onAutoPushChanged: (v) async {
            setState(() => _autoPush = v);
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool('rhema_auto_push', v);
          },
          transcriptHistory: _transcriptHistory,
          currentInterim: _currentInterim,
          detectedVerses: _detectedVerses,
          transcriptScrollController: _transcriptScrollController,
          onSelectVerse: _selectVerse,
          onCopyVerse: _copyVerseToClipboard,
          testamentFilter: _aiTestamentFilter,
          onTestamentFilterChanged: (filter) {
            setState(() => _aiTestamentFilter = filter);
          },
        );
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
