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
import '../services/transcript_corrector.dart';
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
  double _audioLevel = 0.0;
  final List<TranscriptItem> _transcriptHistory = [];
  String _currentInterim = '';
  final List<DetectedCitation> _detectedVerses = [];
  BibleTestamentFilter _aiTestamentFilter = BibleTestamentFilter.all;
  DeepgramLiveService? _liveService;
  // Rolling window of recent transcript segments. Used ONLY for structural
  // reference detection (book/number splits across lines) and as raw input to
  // content detection, which internally extracts the current utterance unit
  // so older, self-contained lines never pollute the search.
  final List<String> _recentSegments = [];
  // Parallel bookkeeping so async LLM corrections can be mapped back onto
  // the rolling window by sequence id, then re-detected without duplicates.
  final List<int> _segmentSeqs = [];
  final List<String> _correctedSegments = [];
  int _nextSegmentSeq = 0;
  // Lines queued for the async correction batch (raw + their sequence ids).
  final List<String> _pendingCorrection = [];
  final List<int> _pendingCorrectionSeqs = [];
  Timer? _correctionFlushTimer;
  static const int _correctionBatchSize = 6;

  // Auto-push anti-flip guards: the last reference we pushed and when, so
  // residual audio / echoed speech / the async correction re-pass can't
  // replace a correct live verse with a worse detection within the cooldown.
  DateTime? _lastAutoPushTime;
  String? _lastAutoPushReference;
  static const Duration _autoPushCooldown = Duration(seconds: 6);

  // Correction visibility: whether a batch is in flight and the most recent
  // raw→corrected result, surfaced in the live strip so the operator can see
  // the LLM pass is working (and what it changed).
  bool _correctionBusy = false;
  String? _lastCorrectedRaw;
  String? _lastCorrectedText;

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
    _correctionFlushTimer?.cancel();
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
    // Push the transcript-correction config into the service.
    TranscriptCorrector.apiKey =
        prefs.getString('rhema_correction_key') ?? '';
    TranscriptCorrector.baseUrl = prefs.getString('rhema_correction_base_url') ??
        TranscriptCorrector.defaultBaseUrl;
    TranscriptCorrector.model = prefs.getString('rhema_correction_model') ??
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
        },
        onInterim: (interim) {
          if (!mounted) return;
          setState(() => _currentInterim = interim);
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

  void _handleSpeechTranscript(String text) async {
    // Keep a rolling window of the last 5 transcript segments so that
    // citations split across consecutive lines (e.g. "Mark" then "3 22")
    // are still detected. Reference detection below only looks at the last
    // 3 lines; content detection pulls in at most the immediately preceding
    // fragment, never the whole window.
    _recentSegments.add(text);
    _correctedSegments.add(text);
    _segmentSeqs.add(_nextSegmentSeq++);
    if (_recentSegments.length > 5) {
      _recentSegments.removeAt(0);
      _correctedSegments.removeAt(0);
      _segmentSeqs.removeAt(0);
    }

    // Detect immediately on the raw window (as today), then queue the line
    // for async correction which re-detects on the corrected text.
    await _detectCitations(List<String>.unmodifiable(_recentSegments));
    _queueCorrection(text);
  }

  /// Runs reference + content detection over [window] (raw or corrected) and
  /// merges the results into [_detectedVerses], deduped by reference.
  Future<void> _detectCitations(List<String> window) async {
    // 1. Reference-name detection (e.g. "John 3:16", "Genesis chapter 1").
    //    Structural refs legitimately split across lines ("Mark" / "3 22"),
    //    so we allow a tight window of the last 3 lines — old talk stays out.
    //    Misrecognition corrections fix misheard book names ("have a cook"
    //    → "habakkuk") without touching the verbatim transcript shown.
    final correctedWindow =
        window.map(BibleSpeechParser.correctMisrecognitions).toList();
    final refDetected = BibleEngine.detectBibleReferencesFromWindow(
      correctedWindow.length > 3
          ? correctedWindow.sublist(correctedWindow.length - 3)
          : correctedWindow,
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
        // Auto-push the #1 highest-ranked detection from the batch, but never
        // flip an already-pushed verse to a different reference within the
        // cooldown window — residue/echo and the async correction re-pass
        // can't replace a correct citation with noise.
        final top = newItemsToAdd.first;
        if (_shouldAutoPush(top)) {
          _lastAutoPushTime = DateTime.now();
          _lastAutoPushReference = top.reference;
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
  }

  /// Whether [top] may be auto-pushed to the display right now.
  ///
  /// Guards: (a) never re-push the verse already on screen; (b) never replace
  /// the live verse with a *different* reference within [_autoPushCooldown]
  /// of the last auto-push. A genuinely new quote after the cooldown still
  /// pushes normally.
  bool _shouldAutoPush(DetectedCitation top) {
    if (top.reference == _displaySync.state.activeScripture?.reference) {
      return false;
    }
    final now = DateTime.now();
    final last = _lastAutoPushTime;
    if (last != null &&
        now.difference(last) < _autoPushCooldown &&
        top.reference != _lastAutoPushReference) {
      return false;
    }
    return true;
  }

  /// Queues a raw line for the async LLM correction pass. Lines are batched
  /// (up to [_correctionBatchSize]) or flushed after a short idle so each LLM
  /// call has enough lines to correct while staying responsive.
  void _queueCorrection(String text) {
    if (!TranscriptCorrector.enabled) return;
    _pendingCorrection.add(text);
    _pendingCorrectionSeqs.add(_nextSegmentSeq - 1);
    _correctionFlushTimer?.cancel();
    if (_pendingCorrection.length >= _correctionBatchSize) {
      _flushCorrection();
    } else {
      _correctionFlushTimer = Timer(
        const Duration(milliseconds: 2500),
        _flushCorrection,
      );
    }
  }

  /// Sends the pending batch to [TranscriptCorrector], maps the corrected
  /// lines back onto the rolling window by sequence id, then re-runs citation
  /// detection on the corrected text. Dedupe in [_detectedVerses] keeps
  /// citations from appearing twice.
  Future<void> _flushCorrection() async {
    _correctionFlushTimer?.cancel();
    if (_pendingCorrection.isEmpty) return;
    final rawLines = List<String>.from(_pendingCorrection);
    final seqs = List<int>.from(_pendingCorrectionSeqs);
    _pendingCorrection.clear();
    _pendingCorrectionSeqs.clear();

    if (mounted) setState(() => _correctionBusy = true);
    final corrected = await TranscriptCorrector.correctLines(rawLines);
    if (!mounted) return;

    setState(() {
      _correctionBusy = false;
      if (corrected.length == rawLines.length && corrected.isNotEmpty) {
        _lastCorrectedRaw = rawLines.last;
        _lastCorrectedText = corrected.last;
        for (int i = 0; i < corrected.length; i++) {
          final idx = _segmentSeqs.indexOf(seqs[i]);
          if (idx != -1) _correctedSegments[idx] = corrected[i];
        }
      }
    });
    await _detectCitations(List<String>.unmodifiable(_correctedSegments));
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
      } else if (event.logicalKey == LogicalKeyboardKey.keyM &&
          HardwareKeyboard.instance.isControlPressed) {
        _toggleListening();
      } else if (event.logicalKey == LogicalKeyboardKey.f2) {
        _displaySync.toggleBlack();
      } else if (event.logicalKey == LogicalKeyboardKey.f4) {
        _displaySync.toggleLogo();
      } else if (event.logicalKey == LogicalKeyboardKey.f5) {
        _launchProjectorWindow();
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
          onAutoPushChanged: (v) async {
            setState(() => _autoPush = v);
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool('rhema_auto_push', v);
          },
          transcriptHistory: _transcriptHistory,
          currentInterim: _currentInterim,
          detectedVerses: _detectedVerses,
          testamentFilter: _aiTestamentFilter,
          onTestamentFilterChanged: (filter) {
            setState(() => _aiTestamentFilter = filter);
          },
          correctionEnabled: TranscriptCorrector.enabled,
          correctionBusy: _correctionBusy,
          correctionRaw: _lastCorrectedRaw,
          correctionText: _lastCorrectedText,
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
