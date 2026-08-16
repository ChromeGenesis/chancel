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
import '../services/display_theme_renderer.dart';
import '../services/media_engine.dart';
import '../services/song_engine.dart';
import '../services/theme_service.dart';
import '../widgets/glass_widgets.dart';
import '../widgets/new_song_modal.dart';
import '../widgets/sanctuary_background.dart';
import '../widgets/settings_modal.dart';
import '../widgets/slide_editor_modal.dart';

class OperatorScreen extends StatefulWidget {
  const OperatorScreen({super.key});

  @override
  State<OperatorScreen> createState() => _OperatorScreenState();
}

class _OperatorScreenState extends State<OperatorScreen> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  final SongEngine _songEngine = SongEngine.instance;
  final MediaEngine _mediaEngine = MediaEngine.instance;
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
  DeepgramLiveService? _liveService;
  final ScrollController _transcriptScrollController = ScrollController();

  // Multi-Screen State
  bool _isMultiScreen = false;

  // Scripture State & Search Performance
  final TextEditingController _scriptureSearchController = TextEditingController();
  List<VerseItem> _scriptureResults = [];
  bool _isSearchingScripture = false;
  Timer? _searchDebounceTimer;
  String _browseBook = 'Genesis';
  int _browseChapter = 1;
  List<VerseItem> _browseVerses = [];
  List<VerseItem> _chapterVerses = [];
  final List<VerseItem> _recentVerses = [];

  // Song State
  SongItem? _selectedSong;
  final TextEditingController _songSearchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _initScreens();
    _loadBrowseChapter();
    _selectedSong = _songEngine.songs.isNotEmpty ? _songEngine.songs.first : null;
    _displaySync.addListener(_onDisplaySyncUpdate);
  }

  @override
  void dispose() {
    _searchDebounceTimer?.cancel();
    _displaySync.removeListener(_onDisplaySyncUpdate);
    _liveService?.stop();
    _scriptureSearchController.dispose();
    _songSearchController.dispose();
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
      _activeTranslation = prefs.getString('rhema_default_translation') ?? 'KJV';
    });
  }

  Future<void> _initScreens() async {
    try {
      final displays = await screenRetriever.getAllDisplays();
      setState(() {
        _isMultiScreen = displays.length > 1;
      });
    } catch (e) {
      debugPrint('Screen detection error: $e');
    }
  }

  Future<void> _loadBrowseChapter() async {
    final verses = await BibleEngine.getChapterVerses(_browseBook, _browseChapter, translation: _activeTranslation);
    setState(() {
      _browseVerses = verses;
      _chapterVerses = verses;
    });
  }

  Future<void> _loadChapterForVerse(String ref) async {
    final parsed = BibleEngine.parseReferenceString(ref);
    if (parsed != null) {
      final verses = await BibleEngine.getChapterVerses(parsed.book, parsed.chapter, translation: _activeTranslation);
      setState(() {
        _browseBook = parsed.book;
        _browseChapter = parsed.chapter;
        _chapterVerses = verses;
        _browseVerses = verses;
      });
    }
  }

  void _selectVerse(VerseItem verse) {
    _displaySync.setLiveVerse(verse);
    _loadChapterForVerse(verse.reference);
    setState(() {
      _recentVerses.removeWhere((v) => v.reference == verse.reference);
      _recentVerses.insert(0, verse);
      if (_recentVerses.length > 10) _recentVerses.removeLast();
    });
  }

  void _nextVerse() async {
    final active = _displaySync.state.activeScripture;
    if (active != null) {
      final next = await BibleEngine.getNextVerse(active.reference, translation: _activeTranslation);
      if (next != null) {
        _selectVerse(next);
      }
    }
  }

  void _prevVerse() async {
    final active = _displaySync.state.activeScripture;
    if (active != null) {
      final prev = await BibleEngine.getPrevVerse(active.reference, translation: _activeTranslation);
      if (prev != null) {
        _selectVerse(prev);
      }
    }
  }

  void _onSearchScriptureChanged(String query) {
    _searchDebounceTimer?.cancel();
    if (query.trim().isEmpty) {
      setState(() {
        _scriptureResults = [];
        _isSearchingScripture = false;
      });
      return;
    }

    setState(() => _isSearchingScripture = true);
    _searchDebounceTimer = Timer(const Duration(milliseconds: 150), () async {
      final results = await BibleEngine.searchBible(query.trim(), translation: _activeTranslation);
      if (mounted) {
        setState(() {
          _scriptureResults = results;
          _isSearchingScripture = false;
        });
      }
    });
  }

  void _toggleListening() async {
    if (_isListening) {
      await _liveService?.stop();
      _liveService = null;
      setState(() {
        _isListening = false;
        _audioLevel = 0.0;
      });
    } else {
      if (_apiKey.isEmpty) {
        _openSettingsDialog();
        return;
      }

      _liveService = DeepgramLiveService(
        apiKey: _apiKey,
        onTranscript: (item) {
          setState(() {
            _transcriptHistory.add(item);
            if (_transcriptHistory.length > 80) _transcriptHistory.removeAt(0);
          });
          _handleSpeechTranscript(item.text);
          _scrollTranscriptToBottom();
        },
        onInterim: (interim) {
          setState(() => _currentInterim = interim);
          if (interim.length > 15) {
            _handleSpeechTranscript(interim);
          }
          _scrollTranscriptToBottom();
        },
        onVolume: (lvl) => setState(() => _audioLevel = lvl),
        onStatus: (st) => debugPrint('Deepgram Status: $st'),
        onError: (err) => ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err), backgroundColor: Colors.redAccent),
        ),
      );

      await _liveService!.start();
      setState(() => _isListening = true);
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
    final detected = BibleEngine.detectBibleReferences(text);
    for (final d in detected) {
      final verseText = await BibleEngine.getVerseText(d.reference, translation: _activeTranslation);
      final newCitation = DetectedCitation(
        id: '${d.reference}_${DateTime.now().millisecondsSinceEpoch}',
        reference: d.reference,
        text: verseText,
        time: d.time,
        matchedText: d.matchedText,
        translation: _activeTranslation,
      );

      setState(() {
        if (!_detectedVerses.any((v) => v.reference == newCitation.reference)) {
          _detectedVerses.insert(0, newCitation);
          if (_detectedVerses.length > 30) _detectedVerses.removeLast();
        }
      });

      if (_autoPush) {
        final item = VerseItem(
          reference: newCitation.reference,
          book: d.reference.split(' ').first,
          chapter: 1,
          verse: 1,
          text: verseText,
          translation: _activeTranslation,
        );
        _selectVerse(item);
      }
    }
  }

  void _launchProjectorWindow() async {
    try {
      await _initScreens();
      final window = await WindowController.create(WindowConfiguration(
        arguments: json.encode({
          'route': '/tv',
          'isTv': true,
        }),
      ));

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
      onSave: (newKey, newAutoPush, newTranslation) {
        setState(() {
          _apiKey = newKey;
          _autoPush = newAutoPush;
          _activeTranslation = newTranslation;
        });
        _loadBrowseChapter();
      },
    );
  }

  void _copyVerseToClipboard(VerseItem verse) {
    Clipboard.setData(ClipboardData(text: '${verse.reference} (${verse.translation})\n"${verse.text}"'));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Copied "${verse.reference}" to clipboard', style: GoogleFonts.outfit(fontSize: 12)),
        duration: const Duration(seconds: 2),
        backgroundColor: const Color(0xFF0F172A),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  void _handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.arrowRight || event.logicalKey == LogicalKeyboardKey.pageDown) {
        _nextVerse();
      } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft || event.logicalKey == LogicalKeyboardKey.pageUp) {
        _prevVerse();
      } else if (event.logicalKey == LogicalKeyboardKey.f2) {
        _displaySync.toggleBlack();
      } else if (event.logicalKey == LogicalKeyboardKey.f3) {
        _displaySync.toggleClear();
      } else if (event.logicalKey == LogicalKeyboardKey.f4) {
        _displaySync.setLogo();
      } else if (event.logicalKey == LogicalKeyboardKey.f5) {
        _launchProjectorWindow();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _displaySync.state;
    final colors = context.colors;
    final isDark = context.isDark;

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
              RepaintBoundary(
                child: GlassMorphicCard(
                  borderRadius: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  style: const GlassCardStyle(
                    backgroundAlpha: 70,
                    borderAlpha: 40,
                    blurSigma: 0,
                  ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Left: Brand + AI Mic Button + Audio Waveform + Theme Switcher
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFD97706), Color(0xFFF59E0B)],
                            ),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFF59E0B).withAlpha(80),
                                blurRadius: 10,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Center(
                            child: Text(
                              'Ρ',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF0F172A),
                                fontSize: 18,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'Rhema Live',
                                  style: GoogleFonts.outfit(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF59E0B).withAlpha(35),
                                    borderRadius: BorderRadius.circular(5),
                                    border: Border.all(color: const Color(0xFFF59E0B).withAlpha(80)),
                                  ),
                                  child: Text(
                                    'STUDIO',
                                    style: GoogleFonts.outfit(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 9,
                                      color: const Color(0xFFF59E0B),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              'Confidence Broadcast Operator',
                              style: GoogleFonts.outfit(
                                fontSize: 10,
                                color: isDark ? Colors.white54 : const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 18),

                        // AI Speech Mic Button + Live Meter
                        Row(
                          children: [
                            GlassButton(
                              icon: Icon(_isListening ? Icons.radio : Icons.mic, size: 15),
                              label: _isListening ? 'AI Mic (Listening...)' : 'AI Mic',
                              isDanger: _isListening,
                              isPrimary: !_isListening,
                              onPressed: _toggleListening,
                            ),
                            if (_isListening) ...[
                              const SizedBox(width: 8),
                              Container(
                                height: 20,
                                width: 32,
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEF4444).withAlpha(30),
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(color: const Color(0xFFEF4444).withAlpha(80)),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Container(
                                      width: 3,
                                      height: (_audioLevel * 14).clamp(4.0, 16.0),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEF4444),
                                        borderRadius: BorderRadius.circular(1.5),
                                      ),
                                    ),
                                    Container(
                                      width: 3,
                                      height: (_audioLevel * 18).clamp(6.0, 16.0),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF59E0B),
                                        borderRadius: BorderRadius.circular(1.5),
                                      ),
                                    ),
                                    Container(
                                      width: 3,
                                      height: (_audioLevel * 12).clamp(3.0, 16.0),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF10B981),
                                        borderRadius: BorderRadius.circular(1.5),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(width: 12),

                        // Theme Switcher (Dark / Light / System)
                        AnimatedBuilder(
                          animation: AppThemeService.instance,
                          builder: (ctx, _) {
                            return GlassSegmentedControl<ThemeMode>(
                              selectedValue: AppThemeService.instance.themeMode,
                              children: const {
                                ThemeMode.dark: Row(
                                  children: [
                                    Icon(Icons.dark_mode, size: 13),
                                    SizedBox(width: 4),
                                    Text('Dark'),
                                  ],
                                ),
                                ThemeMode.light: Row(
                                  children: [
                                    Icon(Icons.light_mode, size: 13),
                                    SizedBox(width: 4),
                                    Text('Light'),
                                  ],
                                ),
                                ThemeMode.system: Row(
                                  children: [
                                    Icon(Icons.brightness_auto, size: 13),
                                    SizedBox(width: 4),
                                    Text('Auto'),
                                  ],
                                ),
                              },
                              onValueChanged: (mode) {
                                AppThemeService.instance.setThemeMode(mode);
                              },
                            );
                          },
                        ),
                      ],
                    ),

                    // Right: Blackout / Clear / Logo / Projector / Settings
                    Row(
                      children: [
                        // Blackout Toggle
                        GlassButton(
                          icon: const Icon(Icons.videocam_off, size: 14),
                          label: state.isBlack ? 'BLACK ON' : 'BLACK (F2)',
                          isDanger: state.isBlack,
                          color: isDark ? Colors.white.withAlpha(20) : Colors.black.withAlpha(10),
                          onPressed: () => _displaySync.toggleBlack(),
                        ),
                        const SizedBox(width: 8),

                        // Clear Text Toggle
                        GlassButton(
                          icon: const Icon(Icons.layers_clear, size: 14),
                          label: state.isClear ? 'CLEAR ON' : 'CLEAR (F3)',
                          isDanger: state.isClear,
                          color: isDark ? Colors.white.withAlpha(20) : Colors.black.withAlpha(10),
                          onPressed: () => _displaySync.toggleClear(),
                        ),
                        const SizedBox(width: 8),

                        // Church Logo Toggle
                        GlassButton(
                          icon: const Icon(Icons.church, size: 14),
                          label: 'LOGO (F4)',
                          color: isDark ? Colors.white.withAlpha(20) : Colors.black.withAlpha(10),
                          onPressed: () => _displaySync.setLogo(),
                        ),
                        const SizedBox(width: 8),

                        // Projector Window Launch
                        GlassButton(
                          icon: const Icon(Icons.connected_tv, size: 14),
                          label: 'PROJECT (F5)',
                          isSuccess: true,
                          onPressed: _launchProjectorWindow,
                        ),
                        const SizedBox(width: 8),

                        // Settings Dialog
                        GlassIconButton(
                          icon: Icons.settings,
                          tooltip: 'Sanctuary Settings & AI Config',
                          onPressed: _openSettingsDialog,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // 2. Main Studio Content Area (3-Column Layout)
            Expanded(
              child: Row(
                children: [
                  // Left Navigation Sidebar
                  RepaintBoundary(
                    child: Container(
                      width: 175,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A).withAlpha(120) : Colors.white.withAlpha(180),
                        border: Border(
                          right: BorderSide(
                            color: isDark ? Colors.white.withAlpha(20) : Colors.black.withAlpha(15),
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(left: 6, bottom: 8),
                            child: Text(
                              'WORKSPACES',
                              style: GoogleFonts.outfit(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.2,
                                color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                              ),
                            ),
                          ),
                          _buildNavButton('scriptures', 'Scriptures', Icons.menu_book),
                          const SizedBox(height: 4),
                          _buildNavButton('ai', 'AI Speech', Icons.graphic_eq),
                          const SizedBox(height: 4),
                          _buildNavButton('songs', 'Songs & Hymns', Icons.queue_music),
                          const SizedBox(height: 4),
                          _buildNavButton('media', 'Media & Slides', Icons.slideshow),
                          const Spacer(),

                          // Multi-display monitor info
                          GlassMorphicCard(
                            padding: const EdgeInsets.all(10),
                            borderRadius: 12,
                            style: GlassCardStyle.compact,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      _isMultiScreen ? Icons.desktop_windows : Icons.tv_off,
                                      size: 13,
                                      color: _isMultiScreen ? const Color(0xFF10B981) : Colors.amber,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      _isMultiScreen ? 'Extended HDMI' : 'Single Monitor',
                                      style: GoogleFonts.outfit(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: isDark ? Colors.white70 : const Color(0xFF334155),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _isMultiScreen ? 'HDMI Target Connected' : 'Press F5 for Virtual Screen',
                                  style: GoogleFonts.outfit(
                                    fontSize: 9,
                                    color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Center Primary Workspace
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      child: _buildCenterWorkspace(),
                    ),
                  ),

                  // Right Live Confidence Monitor & Styling Panel
                  RepaintBoundary(
                    child: Container(
                      width: 330,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A).withAlpha(120) : Colors.white.withAlpha(180),
                        border: Border(
                          left: BorderSide(
                            color: isDark ? Colors.white.withAlpha(20) : Colors.black.withAlpha(15),
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Live Monitor Header
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.tv, size: 16, color: Color(0xFFF59E0B)),
                                  const SizedBox(width: 6),
                                  Text(
                                    'LIVE MONITOR',
                                    style: GoogleFonts.outfit(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 1.0,
                                      color: isDark ? Colors.white70 : const Color(0xFF334155),
                                    ),
                                  ),
                                ],
                              ),
                              // ON AIR / STANDBY Pill Toggle
                              GestureDetector(
                                onTap: () => _displaySync.toggleLive(),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 160),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: state.isLive && !state.isBlack && !state.isClear
                                        ? const Color(0xFF10B981)
                                        : (isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0)),
                                    borderRadius: BorderRadius.circular(14),
                                    boxShadow: state.isLive && !state.isBlack && !state.isClear
                                        ? [
                                            BoxShadow(
                                              color: const Color(0xFF10B981).withAlpha(90),
                                              blurRadius: 10,
                                              offset: const Offset(0, 2),
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 6,
                                        height: 6,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: state.isLive && !state.isBlack && !state.isClear
                                              ? Colors.black
                                              : Colors.white38,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        state.isLive && !state.isBlack && !state.isClear ? 'ON AIR' : 'STANDBY',
                                        style: GoogleFonts.outfit(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: state.isLive && !state.isBlack && !state.isClear
                                              ? Colors.black
                                              : (isDark ? Colors.white60 : const Color(0xFF64748B)),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          // Live Confidence Box - Reflects exact Output Theme & Background
                          Container(
                            height: 160,
                            width: double.infinity,
                            decoration: DisplayThemeRenderer.getBackgroundDecoration(state, isPreview: true).copyWith(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isDark ? Colors.white.withAlpha(35) : Colors.black.withAlpha(25),
                                width: 1.0,
                              ),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            child: Center(
                              child: _buildLiveMonitorContent(state),
                            ),
                          ),
                          const SizedBox(height: 8),

                          // Verse Stepper Controls in Live Monitor
                          if (state.contentType == ContentType.scripture && state.activeScripture != null)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                GlassButton(
                                  icon: const Icon(Icons.arrow_back, size: 13),
                                  label: 'Prev Verse',
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  fontSize: 11,
                                  onPressed: _prevVerse,
                                ),
                                Text(
                                  state.activeScripture!.reference,
                                  style: GoogleFonts.outfit(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFFF59E0B),
                                  ),
                                ),
                                GlassButton(
                                  icon: const Icon(Icons.arrow_forward, size: 13),
                                  label: 'Next Verse',
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  fontSize: 11,
                                  onPressed: _nextVerse,
                                ),
                              ],
                            ),

                          const SizedBox(height: 12),
                          Divider(
                            color: isDark ? Colors.white.withAlpha(20) : Colors.black.withAlpha(20),
                          ),
                          const SizedBox(height: 6),

                          // Theme & Typography Controls
                          Text(
                            'OUTPUT STYLING & THEMES',
                            style: GoogleFonts.outfit(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.8,
                              color: isDark ? Colors.white70 : const Color(0xFF475569),
                            ),
                          ),
                          const SizedBox(height: 8),

                          // Preset Theme Color Chips
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _buildPresetChip('vantablack', 'Vantablack'),
                              _buildPresetChip('midnight', 'Midnight Gold'),
                              _buildPresetChip('navy', 'Navy Sanctuary'),
                              _buildPresetChip('emerald', 'Emerald Grace'),
                              _buildPresetChip('crimson', 'Crimson Praise'),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Font Scale Dropdown (GlassSelect)
                          GlassSelect<String>(
                            label: 'Screen Font Scale',
                            value: state.theme.fontSize,
                            items: const [
                              GlassSelectItem(value: 'large', label: 'Large (42px)'),
                              GlassSelectItem(value: 'xlarge', label: 'Very Large (54px)'),
                              GlassSelectItem(value: 'huge', label: 'Huge (68px) - Recommended'),
                              GlassSelectItem(value: 'massive', label: 'Massive (88px) - High Contrast'),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                _displaySync.updateTheme(state.theme.copyWith(fontSize: val));
                              }
                            },
                          ),
                          const SizedBox(height: 10),

                          // Header Scale Dropdown (GlassSelect)
                          GlassSelect<String>(
                            label: 'Reference Header Size',
                            value: state.theme.headerSize,
                            items: const [
                              GlassSelectItem(value: 'auto', label: 'Auto (Proportional)'),
                              GlassSelectItem(value: 'small', label: 'Small Reference'),
                              GlassSelectItem(value: 'medium', label: 'Medium Reference'),
                              GlassSelectItem(value: 'large', label: 'Large Reference'),
                              GlassSelectItem(value: 'xlarge', label: 'Extra Large Reference'),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                _displaySync.updateTheme(state.theme.copyWith(headerSize: val));
                              }
                            },
                          ),
                          const SizedBox(height: 10),

                          // Typography Font Family
                          GlassSelect<String>(
                            label: 'Typography Style',
                            value: state.theme.fontFamily,
                            items: const [
                              GlassSelectItem(value: 'segoe', label: 'Modern Sans (Outfit)'),
                              GlassSelectItem(value: 'georgia', label: 'Classic Serif (Merriweather)'),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                _displaySync.updateTheme(state.theme.copyWith(fontFamily: val));
                              }
                            },
                          ),
                        ],
                      ),
                    ),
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

  Widget _buildNavButton(String id, String label, IconData icon) {
    final isActive = _activeTab == id;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => setState(() => _activeTab = id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: isActive
                ? const Color(0xFFF59E0B)
                : (isDark ? Colors.white.withAlpha(0) : Colors.black.withAlpha(0)),
            borderRadius: BorderRadius.circular(10),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: const Color(0xFFF59E0B).withAlpha(80),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 16,
                color: isActive
                    ? const Color(0xFF0F172A)
                    : (isDark ? Colors.white70 : const Color(0xFF475569)),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  color: isActive
                      ? const Color(0xFF0F172A)
                      : (isDark ? Colors.white : const Color(0xFF0F172A)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPresetChip(String id, String label) {
    final isSelected = _displaySync.state.theme.preset == id && _displaySync.state.theme.customBg.isEmpty;
    return GlassChip(
      label: label,
      isSelected: isSelected,
      onTap: () => _displaySync.updateTheme(_displaySync.state.theme.copyWith(preset: id, customBg: '')),
    );
  }

  Widget _buildLiveMonitorContent(DisplayState state) {
    if (state.isBlack) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.videocam_off, color: Colors.redAccent, size: 28),
          const SizedBox(height: 6),
          Text('BLACKOUT ACTIVE', style: GoogleFonts.outfit(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 12)),
          Text('Press F2 to restore projection', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 10)),
        ],
      );
    }
    if (state.isClear) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.layers_clear, color: Colors.amber, size: 28),
          const SizedBox(height: 6),
          Text('BACKGROUND ONLY', style: GoogleFonts.outfit(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 12)),
          Text('Press F3 to restore text', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 10)),
        ],
      );
    }
    if (!state.isLive) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.auto_awesome, color: Colors.white30, size: 28),
          const SizedBox(height: 6),
          Text('Standby / Off Air', style: GoogleFonts.outfit(color: Colors.white54, fontWeight: FontWeight.bold, fontSize: 12)),
          Text('Click any verse or slide to broadcast', style: GoogleFonts.outfit(color: Colors.white30, fontSize: 10)),
        ],
      );
    }

    final theme = state.theme;
    final baseFont = DisplayThemeRenderer.getBaseFontSize(theme.fontSize, isPreview: true);
    final headerFont = DisplayThemeRenderer.getHeaderFontSize(theme.headerSize, baseFont, isPreview: true);

    if (state.contentType == ContentType.scripture && state.activeScripture != null) {
      return SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  state.activeScripture!.reference,
                  style: DisplayThemeRenderer.getTextStyle(
                    fontSize: headerFont,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFFFBBF24),
                    fontFamily: theme.fontFamily,
                    isPreview: true,
                  ),
                ),
                if (theme.showTranslation) ...[
                  const SizedBox(width: 6),
                  Text(
                    state.activeScripture!.translation.toUpperCase(),
                    style: DisplayThemeRenderer.getTextStyle(
                      fontSize: headerFont * 0.75,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFFFDE68A),
                      fontFamily: theme.fontFamily,
                      isPreview: true,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Text(
              state.activeScripture!.text,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: DisplayThemeRenderer.getTextStyle(
                fontSize: baseFont,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                fontFamily: theme.fontFamily,
                lineHeight: 1.3,
                isPreview: true,
              ),
            ),
          ],
        ),
      );
    } else if (state.contentType == ContentType.song && state.activeSongSlide != null) {
      return SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              state.activeSongSlide!.sectionName.toUpperCase(),
              style: DisplayThemeRenderer.getTextStyle(
                fontSize: headerFont,
                fontWeight: FontWeight.w800,
                color: const Color(0xFFFBBF24),
                fontFamily: theme.fontFamily,
                isPreview: true,
              ),
            ),
            const SizedBox(height: 4),
            ...state.activeSongSlide!.lines.take(3).map(
              (l) => Text(
                l,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DisplayThemeRenderer.getTextStyle(
                  fontSize: baseFont,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  fontFamily: theme.fontFamily,
                  isPreview: true,
                ),
              ),
            ),
          ],
        ),
      );
    } else if (state.contentType == ContentType.media && state.activeMedia != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (state.activeMedia!.titleText != null)
            Text(
              state.activeMedia!.titleText!,
              textAlign: TextAlign.center,
              style: DisplayThemeRenderer.getTextStyle(
                fontSize: headerFont * 1.1,
                fontWeight: FontWeight.w900,
                color: const Color(0xFFFBBF24),
                fontFamily: theme.fontFamily,
                isPreview: true,
              ),
            ),
          if (state.activeMedia!.subtitleText != null) ...[
            const SizedBox(height: 4),
            Text(
              state.activeMedia!.subtitleText!,
              maxLines: 2,
              textAlign: TextAlign.center,
              style: DisplayThemeRenderer.getTextStyle(
                fontSize: baseFont * 0.9,
                fontWeight: FontWeight.w600,
                color: Colors.white,
                fontFamily: theme.fontFamily,
                isPreview: true,
              ),
            ),
          ],
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.church, color: Color(0xFFF59E0B), size: 36),
        const SizedBox(height: 4),
        Text(
          state.churchLogo.name,
          style: DisplayThemeRenderer.getTextStyle(
            fontSize: headerFont,
            fontWeight: FontWeight.bold,
            color: Colors.white,
            fontFamily: theme.fontFamily,
            isPreview: true,
          ),
        ),
      ],
    );
  }

  Widget _buildCenterWorkspace() {
    switch (_activeTab) {
      case 'ai':
        return _buildAiTab();
      case 'songs':
        return _buildSongsTab();
      case 'media':
        return _buildMediaTab();
      case 'scriptures':
      default:
        return _buildScripturesTab();
    }
  }

  // SCRIPTURE TAB - Instant Search & Fast Rendering
  Widget _buildScripturesTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isSearching = _scriptureSearchController.text.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top Search Bar + Book/Chapter Selectors
        Row(
          children: [
            // Search Input with Debounce & Instant In-Memory Indexing
            Expanded(
              flex: 5,
              child: TextField(
                controller: _scriptureSearchController,
                onChanged: _onSearchScriptureChanged,
                style: GoogleFonts.outfit(
                  fontSize: 13,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
                decoration: glassInputDecoration(
                  context: context,
                  hintText: "Search scriptures ('John 3:16', 'faith and love', 'Psalm 23')...",
                  prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFFF59E0B)),
                  suffixIcon: _isSearchingScripture
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFF59E0B)),
                          ),
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(width: 10),

            // Book Selector
            SizedBox(
              width: 150,
              child: GlassSelect<String>(
                value: _browseBook,
                items: BibleEngine.books
                    .map((b) => GlassSelectItem(value: b.name, label: b.name))
                    .toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() {
                      _browseBook = val;
                      _browseChapter = 1;
                    });
                    _loadBrowseChapter();
                  }
                },
              ),
            ),
            const SizedBox(width: 8),

            // Chapter Selector
            SizedBox(
              width: 90,
              child: GlassSelect<int>(
                value: _browseChapter,
                items: List.generate(
                  BibleEngine.findBook(_browseBook)?.chapters ?? 1,
                  (idx) => GlassSelectItem(value: idx + 1, label: 'Ch ${idx + 1}'),
                ),
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _browseChapter = val);
                    _loadBrowseChapter();
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Recent Verses Chip Strip
        if (_recentVerses.isNotEmpty) ...[
          SizedBox(
            height: 28,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _recentVerses.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (ctx, idx) {
                final v = _recentVerses[idx];
                final isLive = _displaySync.state.activeScripture?.reference == v.reference;
                return GlassChip(
                  label: v.reference,
                  isSelected: isLive,
                  onTap: () => _selectVerse(v),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
        ],

        // Stepper Bar: Prev / Current / Next + Quick Verse Hop
        if (_displaySync.state.contentType == ContentType.scripture && _displaySync.state.activeScripture != null) ...[
          GlassMorphicCard(
            borderRadius: 12,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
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
                      onPressed: _prevVerse,
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withAlpha(45),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFF59E0B)),
                      ),
                      child: Text(
                        _displaySync.state.activeScripture!.reference,
                        style: GoogleFonts.outfit(
                          color: const Color(0xFFF59E0B),
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GlassIconButton(
                      icon: Icons.chevron_right,
                      size: 28,
                      iconSize: 18,
                      tooltip: 'Next Verse (Arrow Right)',
                      onPressed: _nextVerse,
                    ),
                  ],
                ),

                // Quick Verse Numbers in Chapter
                if (_chapterVerses.isNotEmpty)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 14),
                      child: SizedBox(
                        height: 28,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _chapterVerses.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 4),
                          itemBuilder: (ctx, idx) {
                            final v = _chapterVerses[idx];
                            final isLive = _displaySync.state.activeScripture?.reference == v.reference;
                            return RepaintBoundary(
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  onTap: () => _selectVerse(v),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 140),
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: isLive
                                          ? const Color(0xFFF59E0B)
                                          : (isDark ? Colors.white.withAlpha(15) : Colors.black.withAlpha(10)),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: isLive
                                            ? const Color(0xFFF59E0B)
                                            : (isDark ? Colors.white.withAlpha(20) : Colors.black.withAlpha(15)),
                                      ),
                                    ),
                                    child: Text(
                                      '${v.verse}',
                                      style: GoogleFonts.outfit(
                                        fontSize: 11,
                                        fontWeight: isLive ? FontWeight.bold : FontWeight.w500,
                                        color: isLive
                                            ? const Color(0xFF0F172A)
                                            : (isDark ? Colors.white70 : const Color(0xFF334155)),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],

        // Verse Cards List
        Expanded(
          child: isSearching
              ? (_scriptureResults.isEmpty && !_isSearchingScripture
                  ? Center(
                      child: Text(
                        'No matching verses found for "${_scriptureSearchController.text}"',
                        style: GoogleFonts.outfit(
                          color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                          fontSize: 13,
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _scriptureResults.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (ctx, idx) {
                        final item = _scriptureResults[idx];
                        final isLive = _displaySync.state.activeScripture?.reference == item.reference;
                        return RepaintBoundary(
                          child: GlassMorphicCard(
                            isSelected: isLive,
                            onTap: () => _selectVerse(item),
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF59E0B).withAlpha(40),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: const Color(0xFFF59E0B).withAlpha(90)),
                                  ),
                                  child: Text(
                                    item.reference,
                                    style: GoogleFonts.outfit(
                                      color: const Color(0xFFF59E0B),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    item.text,
                                    style: GoogleFonts.outfit(
                                      fontSize: 13,
                                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                GlassIconButton(
                                  icon: Icons.copy,
                                  size: 28,
                                  iconSize: 14,
                                  tooltip: 'Copy verse text',
                                  onPressed: () => _copyVerseToClipboard(item),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ))
              : ListView.separated(
                  itemCount: _browseVerses.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (ctx, idx) {
                    final item = _browseVerses[idx];
                    final isLive = _displaySync.state.activeScripture?.reference == item.reference;
                    return RepaintBoundary(
                      child: GlassMorphicCard(
                        isSelected: isLive,
                        onTap: () => _selectVerse(item),
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: isLive ? const Color(0xFFF59E0B) : const Color(0xFFF59E0B).withAlpha(30),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFF59E0B).withAlpha(90)),
                              ),
                              child: Center(
                                child: Text(
                                  '${item.verse}',
                                  style: GoogleFonts.outfit(
                                    color: isLive ? const Color(0xFF0F172A) : const Color(0xFFF59E0B),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                item.text,
                                style: GoogleFonts.outfit(
                                  fontSize: 13,
                                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  height: 1.35,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            GlassIconButton(
                              icon: Icons.copy,
                              size: 28,
                              iconSize: 14,
                              tooltip: 'Copy verse text',
                              onPressed: () => _copyVerseToClipboard(item),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // AI SPEECH TAB - Live speech transcript stream & auto detected citations
  Widget _buildAiTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Row(
      children: [
        // Live speech stream
        Expanded(
          flex: 6,
          child: RepaintBoundary(
            child: GlassMorphicCard(
              padding: const EdgeInsets.all(14),
              style: const GlassCardStyle(
                backgroundAlpha: 45,
                borderAlpha: 40,
                blurSigma: 12,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            _isListening ? Icons.radio : Icons.mic_none,
                            size: 16,
                            color: _isListening ? const Color(0xFFEF4444) : Colors.amber,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Live Speech Transcript',
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Text(
                            'Auto-push spoken verses',
                            style: GoogleFonts.outfit(
                              fontSize: 11,
                              color: isDark ? Colors.white60 : const Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Switch(
                            value: _autoPush,
                            activeThumbColor: const Color(0xFFF59E0B),
                            onChanged: (v) => setState(() => _autoPush = v),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: _transcriptHistory.isEmpty && _currentInterim.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.mic, size: 36, color: isDark ? Colors.white24 : Colors.black26),
                                const SizedBox(height: 8),
                                Text(
                                  'Click "AI Mic" in the header to start sermon listening',
                                  style: GoogleFonts.outfit(
                                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.builder(
                            controller: _transcriptScrollController,
                            itemCount: _transcriptHistory.length + (_currentInterim.isNotEmpty ? 1 : 0),
                            itemBuilder: (ctx, idx) {
                              if (idx == _transcriptHistory.length) {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 3.0),
                                  child: Text(
                                    '● [live] $_currentInterim',
                                    style: GoogleFonts.firaCode(
                                      color: const Color(0xFFFBBF24),
                                      fontStyle: FontStyle.italic,
                                      fontSize: 12,
                                    ),
                                  ),
                                );
                              }
                              final item = _transcriptHistory[idx];
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2.0),
                                child: RichText(
                                  text: TextSpan(
                                    children: [
                                      TextSpan(
                                        text: '[${item.time}] ',
                                        style: GoogleFonts.firaCode(
                                          color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                                          fontSize: 11,
                                        ),
                                      ),
                                      TextSpan(
                                        text: item.text,
                                        style: GoogleFonts.outfit(
                                          color: isDark ? Colors.white70 : const Color(0xFF334155),
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),

        // Auto-detected Citations
        Expanded(
          flex: 4,
          child: RepaintBoundary(
            child: GlassMorphicCard(
              padding: const EdgeInsets.all(14),
              style: const GlassCardStyle(
                backgroundAlpha: 45,
                borderAlpha: 40,
                blurSigma: 12,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.auto_awesome, size: 16, color: Color(0xFFF59E0B)),
                          const SizedBox(width: 6),
                          Text(
                            'Detected Citations (${_detectedVerses.length})',
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: _detectedVerses.isEmpty
                        ? Center(
                            child: Text(
                              'References spoken by preacher will appear here instantly',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.outfit(
                                color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                                fontSize: 11,
                              ),
                            ),
                          )
                        : ListView.separated(
                            itemCount: _detectedVerses.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 8),
                            itemBuilder: (ctx, idx) {
                              final item = _detectedVerses[idx];
                              final isLive = _displaySync.state.activeScripture?.reference == item.reference;
                              return RepaintBoundary(
                                child: GlassMorphicCard(
                                  isSelected: isLive,
                                  padding: const EdgeInsets.all(10),
                                  onTap: () {
                                    _selectVerse(VerseItem(
                                      reference: item.reference,
                                      book: item.reference.split(' ').first,
                                      chapter: 1,
                                      verse: 1,
                                      text: item.text,
                                    ));
                                  },
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            item.reference,
                                            style: GoogleFonts.outfit(
                                              color: const Color(0xFFF59E0B),
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12,
                                            ),
                                          ),
                                          Text(
                                            item.time,
                                            style: GoogleFonts.firaCode(
                                              color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                                              fontSize: 10,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        item.text,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.outfit(
                                          color: isDark ? Colors.white70 : const Color(0xFF334155),
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // SONGS TAB - Library + Lyrics sections clicker + New Song Modal
  Widget _buildSongsTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final filteredSongs = _songEngine.songs
        .where((s) =>
            s.title.toLowerCase().contains(_songSearchController.text.toLowerCase()) ||
            s.artist.toLowerCase().contains(_songSearchController.text.toLowerCase()))
        .toList();

    return Row(
      children: [
        // Song Library
        Expanded(
          flex: 4,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _songSearchController,
                      onChanged: (_) => setState(() {}),
                      style: GoogleFonts.outfit(
                        fontSize: 12,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                      decoration: glassInputDecoration(
                        context: context,
                        hintText: 'Search songs & hymns...',
                        prefixIcon: const Icon(Icons.search, size: 16, color: Color(0xFFF59E0B)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GlassIconButton(
                    icon: Icons.add,
                    tooltip: 'Add Custom Song',
                    onPressed: () {
                      NewSongModal.show(context, onSongAdded: () {
                        setState(() {
                          _selectedSong = _songEngine.songs.first;
                        });
                      });
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.separated(
                  itemCount: filteredSongs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (ctx, idx) {
                    final song = filteredSongs[idx];
                    final isSelected = _selectedSong?.id == song.id;
                    return RepaintBoundary(
                      child: GlassMorphicCard(
                        isSelected: isSelected,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        onTap: () => setState(() => _selectedSong = song),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    song.title,
                                    style: GoogleFonts.outfit(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    song.artist,
                                    style: GoogleFonts.outfit(
                                      fontSize: 10,
                                      color: isDark ? Colors.white38 : const Color(0xFF64748B),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF020617) : const Color(0xFFE2E8F0),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${song.sections.length} Slides',
                                style: GoogleFonts.outfit(
                                  color: const Color(0xFFF59E0B),
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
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
          child: _selectedSong == null
              ? Center(
                  child: Text(
                    'Select a song from library',
                    style: GoogleFonts.outfit(
                      color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                    ),
                  ),
                )
              : RepaintBoundary(
                  child: GlassMorphicCard(
                    padding: const EdgeInsets.all(14),
                    style: const GlassCardStyle(
                      backgroundAlpha: 45,
                      borderAlpha: 40,
                      blurSigma: 12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _selectedSong!.title,
                                  style: GoogleFonts.outfit(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                ),
                                Text(
                                  '${_selectedSong!.artist} • Key of ${_selectedSong!.key}',
                                  style: GoogleFonts.outfit(
                                    fontSize: 11,
                                    color: const Color(0xFFF59E0B),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              'Click any slide to project live',
                              style: GoogleFonts.outfit(
                                fontSize: 10,
                                color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Expanded(
                          child: ListView.separated(
                            itemCount: _selectedSong!.sections.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 8),
                            itemBuilder: (ctx, idx) {
                              final section = _selectedSong!.sections[idx];
                              final isLive = _displaySync.state.contentType == ContentType.song &&
                                  _displaySync.state.activeSongSlide?.songId == _selectedSong!.id &&
                                  _displaySync.state.activeSongSlide?.slideIndex == idx;

                              return RepaintBoundary(
                                child: GlassMorphicCard(
                                  isSelected: isLive,
                                  padding: const EdgeInsets.all(12),
                                  onTap: () {
                                    _displaySync.setLiveSongSlide(LiveSongSlidePayload(
                                      songId: _selectedSong!.id,
                                      songTitle: _selectedSong!.title,
                                      songArtist: _selectedSong!.artist,
                                      sectionName: section.name,
                                      lines: section.lines,
                                      slideIndex: idx,
                                      totalSlides: _selectedSong!.sections.length,
                                    ));
                                  },
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        section.name.toUpperCase(),
                                        style: GoogleFonts.outfit(
                                          color: const Color(0xFFF59E0B),
                                          fontWeight: FontWeight.w800,
                                          fontSize: 11,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      ...section.lines.map(
                                        (l) => Text(
                                          l,
                                          style: GoogleFonts.outfit(
                                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  // MEDIA TAB - Backgrounds & Announcement Slides + Slide Editor Modal
  Widget _buildMediaTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final list = _mediaEngine.mediaList;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Icon(Icons.slideshow, size: 18, color: Color(0xFFF59E0B)),
                const SizedBox(width: 8),
                Text(
                  'Sanctuary Backgrounds & Announcement Slides (${list.length})',
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
            GlassButton(
              icon: const Icon(Icons.add, size: 14),
              label: 'New Custom Slide',
              isPrimary: true,
              onPressed: () {
                SlideEditorModal.show(context, onSlideSaved: () {
                  setState(() {});
                });
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.3,
            ),
            itemCount: list.length,
            itemBuilder: (ctx, idx) {
              final media = list[idx];
              final isLive = _displaySync.state.contentType == ContentType.media &&
                  _displaySync.state.activeMedia?.id == media.id;
              final bgDec = DisplayThemeRenderer.getDecorationForMedia(media);

              return RepaintBoundary(
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => _displaySync.setLiveMedia(media),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.all(12),
                      decoration: bgDec.copyWith(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isLive
                              ? const Color(0xFFF59E0B)
                              : (isDark ? Colors.white.withAlpha(45) : Colors.black.withAlpha(25)),
                          width: isLive ? 2.0 : 1.0,
                        ),
                        boxShadow: isLive
                            ? [
                                BoxShadow(
                                  color: const Color(0xFFF59E0B).withAlpha(90),
                                  blurRadius: 16,
                                  offset: const Offset(0, 4),
                                ),
                              ]
                            : [
                                BoxShadow(
                                  color: Colors.black.withAlpha(90),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    media.title,
                                    style: GoogleFonts.outfit(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      color: Colors.white,
                                      shadows: const [
                                        Shadow(color: Colors.black87, blurRadius: 4, offset: Offset(0, 1)),
                                      ],
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (isLive)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF10B981),
                                      borderRadius: BorderRadius.circular(4),
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xFF10B981).withAlpha(120),
                                          blurRadius: 6,
                                        ),
                                      ],
                                    ),
                                    child: Text(
                                      'LIVE',
                                      style: GoogleFonts.outfit(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.black,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (media.titleText != null && media.titleText!.isNotEmpty)
                              Text(
                                media.titleText!,
                                textAlign: TextAlign.center,
                                style: GoogleFonts.outfit(
                                  color: const Color(0xFFFBBF24),
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  shadows: const [
                                    Shadow(color: Colors.black, blurRadius: 6, offset: Offset(0, 2)),
                                  ],
                                ),
                                maxLines: 2,
                              ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                GlassButton(
                                  label: 'BG Only',
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  fontSize: 10,
                                  onPressed: () => _displaySync.setBackground(media.cssBackground ?? ''),
                                ),
                                GlassIconButton(
                                  icon: Icons.edit,
                                  size: 26,
                                  iconSize: 13,
                                  tooltip: 'Edit Slide Text',
                                  onPressed: () {
                                    SlideEditorModal.show(
                                      context,
                                      existingSlide: media,
                                      onSlideSaved: () => setState(() {}),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
