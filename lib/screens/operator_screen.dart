import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import '../services/bible_engine.dart';
import '../services/display_sync.dart';
import '../services/song_engine.dart';
import '../services/media_engine.dart';
import '../services/deepgram_live_service.dart';

class OperatorScreen extends StatefulWidget {
  const OperatorScreen({super.key});

  @override
  State<OperatorScreen> createState() => _OperatorScreenState();
}

class _OperatorScreenState extends State<OperatorScreen> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  final SongEngine _songEngine = SongEngine.instance;
  final MediaEngine _mediaEngine = MediaEngine.instance;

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

  // Scripture State
  final TextEditingController _scriptureSearchController = TextEditingController();
  List<VerseItem> _scriptureResults = [];
  bool _isSearchingScripture = false;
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
    _displaySync.removeListener(_onDisplaySyncUpdate);
    _liveService?.stop();
    _scriptureSearchController.dispose();
    _songSearchController.dispose();
    _transcriptScrollController.dispose();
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
    });
  }

  Future<void> _loadChapterForVerse(String ref) async {
    final parsed = BibleEngine.parseReferenceString(ref);
    if (parsed != null) {
      final verses = await BibleEngine.getChapterVerses(parsed.book, parsed.chapter, translation: _activeTranslation);
      setState(() {
        _chapterVerses = verses;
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

  void _onSearchScripture(String query) async {
    if (query.trim().length < 2) {
      setState(() => _scriptureResults = []);
      return;
    }
    setState(() => _isSearchingScripture = true);
    final results = await BibleEngine.searchBible(query.trim(), translation: _activeTranslation);
    setState(() {
      _scriptureResults = results;
      _isSearchingScripture = false;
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
    final keyController = TextEditingController(text: _apiKey);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xFF334155)),
        ),
        title: Row(
          children: [
            const Icon(Icons.settings, color: Colors.amber),
            const SizedBox(width: 10),
            Text('Settings & AI Setup', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Deepgram Live Speech API Key', style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              TextField(
                controller: keyController,
                obscureText: true,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Paste Deepgram API Key (nova-2)',
                  hintStyle: const TextStyle(color: Colors.white30),
                  filled: true,
                  fillColor: const Color(0xFF020617),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF334155))),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Auto-Push Spoken Verses to Projector', style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13)),
                  Switch(
                    value: _autoPush,
                    activeColor: Colors.amber,
                    onChanged: (val) async {
                      setState(() => _autoPush = val);
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setBool('rhema_auto_push', val);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.amber,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () async {
              final newKey = keyController.text.trim();
              setState(() => _apiKey = newKey);
              final prefs = await SharedPreferences.getInstance();
              await prefs.setString('rhema_deepgram_key', newKey);
              if (mounted) Navigator.pop(ctx);
            },
            child: const Text('Save Settings', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _displaySync.state;

    return Scaffold(
      backgroundColor: const Color(0xFF020617),
      body: Column(
        children: [
          // 1. Top Master Broadcast Bar
          Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: const BoxDecoration(
              color: Color(0xFF0F172A),
              border: Border(bottom: BorderSide(color: Color(0xFF1E293B))),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Brand + AI Mic Toggle
                Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFFD97706), Color(0xFFF59E0B)]),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Center(
                        child: Text('Ρ', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF0F172A), fontSize: 16)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text('Rhema', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white)),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.amber.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.amber.withOpacity(0.3)),
                      ),
                      child: Text('DESKTOP', style: GoogleFonts.outfit(fontWeight: FontWeight.w800, fontSize: 9, color: Colors.amber)),
                    ),
                    const SizedBox(width: 20),

                    // AI Mic Button
                    ElevatedButton.icon(
                      onPressed: _toggleListening,
                      icon: Icon(_isListening ? Icons.radio : Icons.mic, size: 16),
                      label: Text(_isListening ? 'Listening' : 'AI Mic'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _isListening ? Colors.red.withOpacity(0.2) : Colors.amber,
                        foregroundColor: _isListening ? Colors.redAccent : Colors.black,
                        side: _isListening ? const BorderSide(color: Colors.redAccent) : BorderSide.none,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                    ),

                    if (_isListening) ...[
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF020617),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF1E293B)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.volume_up, size: 14, color: _audioLevel > 5 ? const Color(0xFF10B981) : Colors.white38),
                            const SizedBox(width: 6),
                            SizedBox(
                              width: 50,
                              height: 4,
                              child: LinearProgressIndicator(
                                value: _audioLevel / 100.0,
                                backgroundColor: const Color(0xFF1E293B),
                                valueColor: const AlwaysStoppedAnimation<Color>(Colors.amber),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),

                // Master Projector Controls
                Row(
                  children: [
                    // Black Button
                    OutlinedButton.icon(
                      onPressed: () => _displaySync.toggleBlack(),
                      icon: Container(width: 8, height: 8, decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white70)),
                      label: const Text('Black (F2)'),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: state.isBlack ? Colors.red.shade700 : const Color(0xFF1E293B),
                        foregroundColor: Colors.white,
                        side: BorderSide(color: state.isBlack ? Colors.red : const Color(0xFF334155)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Clear Text Button
                    OutlinedButton.icon(
                      onPressed: () => _displaySync.toggleClear(),
                      icon: const Icon(Icons.visibility_off, size: 14),
                      label: const Text('Clear (^C)'),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: state.isClear ? Colors.amber.shade700 : const Color(0xFF1E293B),
                        foregroundColor: Colors.white,
                        side: BorderSide(color: state.isClear ? Colors.amber : const Color(0xFF334155)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Logo Screen Button
                    OutlinedButton.icon(
                      onPressed: () => _displaySync.setLogo(),
                      icon: const Icon(Icons.auto_awesome, size: 14, color: Colors.amber),
                      label: const Text('Logo (F4)'),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: state.contentType == ContentType.logo && state.isLive && !state.isBlack && !state.isClear
                            ? Colors.amber.withOpacity(0.2)
                            : const Color(0xFF1E293B),
                        foregroundColor: Colors.white,
                        side: BorderSide(color: state.contentType == ContentType.logo ? Colors.amber : const Color(0xFF334155)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(width: 14),

                    // Project on HDMI Button
                    ElevatedButton.icon(
                      onPressed: _launchProjectorWindow,
                      icon: const Icon(Icons.tv, size: 16),
                      label: const Text('Project (F5)', style: TextStyle(fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.amber,
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Settings
                    IconButton(
                      onPressed: _openSettingsDialog,
                      icon: const Icon(Icons.settings, color: Colors.white70),
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFF1E293B),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: const BorderSide(color: Color(0xFF334155)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 2. Main Three Column Workspace
          Expanded(
            child: Row(
              children: [
                // Left Navigation Sidebar
                Container(
                  width: 200,
                  decoration: const BoxDecoration(
                    color: Color(0xFF0F172A),
                    border: Border(right: BorderSide(color: Color(0xFF1E293B))),
                  ),
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        children: [
                          _buildNavButton('scriptures', 'Scriptures', Icons.menu_book),
                          const SizedBox(height: 4),
                          _buildNavButton('ai', 'Live Preach', Icons.radio),
                          const SizedBox(height: 4),
                          _buildNavButton('songs', 'Songs & Hymns', Icons.music_note),
                          const SizedBox(height: 4),
                          _buildNavButton('media', 'Media & Slides', Icons.image),
                        ],
                      ),

                      // HDMI Multi-screen Info
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF020617),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF1E293B)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.monitor, size: 14, color: Colors.amber),
                                    const SizedBox(width: 6),
                                    Text('HDMI Screen', style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white)),
                                  ],
                                ),
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: _isMultiScreen ? const Color(0xFF10B981) : Colors.amber,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _isMultiScreen ? 'HDMI TV Ready' : 'Single Display',
                              style: TextStyle(fontSize: 10, color: _isMultiScreen ? const Color(0xFF10B981) : Colors.white38),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Center Primary Workspace
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    child: _buildCenterWorkspace(),
                  ),
                ),

                // Right Live Confidence Monitor & Styling Panel
                Container(
                  width: 320,
                  decoration: const BoxDecoration(
                    color: Color(0xFF0F172A),
                    border: Border(left: BorderSide(color: Color(0xFF1E293B))),
                  ),
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Monitor Header
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.tv, size: 16, color: Colors.amber),
                              const SizedBox(width: 6),
                              Text('LIVE MONITOR', style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white70)),
                            ],
                          ),
                          GestureDetector(
                            onTap: () => _displaySync.toggleLive(),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: state.isLive && !state.isBlack && !state.isClear ? const Color(0xFF10B981) : const Color(0xFF1E293B),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: state.isLive && !state.isBlack && !state.isClear ? Colors.black : Colors.white38,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    state.isLive && !state.isBlack && !state.isClear ? 'ON AIR' : 'STANDBY',
                                    style: GoogleFonts.outfit(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: state.isLive && !state.isBlack && !state.isClear ? Colors.black : Colors.white60,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Confidence Live Preview Box
                      Container(
                        height: 150,
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF020617),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF334155)),
                        ),
                        child: Center(
                          child: _buildLiveMonitorContent(state),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Divider(color: Color(0xFF1E293B)),
                      const SizedBox(height: 10),

                      // Theme & Typography Controls
                      Text('OUTPUT STYLING', style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white70)),
                      const SizedBox(height: 10),

                      // Preset Color
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _buildPresetChip('midnight', 'Midnight'),
                          _buildPresetChip('navy', 'Navy'),
                          _buildPresetChip('emerald', 'Emerald'),
                          _buildPresetChip('crimson', 'Crimson'),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Font Size Dropdown
                      Text('Font Scale', style: GoogleFonts.outfit(fontSize: 11, color: Colors.white60)),
                      const SizedBox(height: 4),
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        value: state.theme.fontSize,
                        dropdownColor: const Color(0xFF0F172A),
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: const Color(0xFF020617),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF334155))),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'large', child: Text('Large (42px)')),
                          DropdownMenuItem(value: 'xlarge', child: Text('Very Large (54px)')),
                          DropdownMenuItem(value: 'huge', child: Text('Huge (68px) - Recommended')),
                          DropdownMenuItem(value: 'massive', child: Text('Massive (88px) - High Contrast')),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            _displaySync.updateTheme(state.theme.copyWith(fontSize: val));
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavButton(String id, String label, IconData icon) {
    final isActive = _activeTab == id;
    return SizedBox(
      width: double.infinity,
      child: TextButton.icon(
        onPressed: () => setState(() => _activeTab = id),
        icon: Icon(icon, size: 16, color: isActive ? Colors.black : Colors.white70),
        label: Align(
          alignment: Alignment.centerLeft,
          child: Text(label, style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 12, color: isActive ? Colors.black : Colors.white70)),
        ),
        style: TextButton.styleFrom(
          backgroundColor: isActive ? Colors.amber : Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
      ),
    );
  }

  Widget _buildPresetChip(String id, String label) {
    final isSelected = _displaySync.state.theme.preset == id;
    return ChoiceChip(
      label: Text(label, style: TextStyle(fontSize: 11, color: isSelected ? Colors.amber : Colors.white70)),
      selected: isSelected,
      selectedColor: Colors.amber.withOpacity(0.2),
      backgroundColor: const Color(0xFF020617),
      side: BorderSide(color: isSelected ? Colors.amber : const Color(0xFF334155)),
      onSelected: (_) => _displaySync.updateTheme(_displaySync.state.theme.copyWith(preset: id, customBg: '')),
    );
  }

  Widget _buildLiveMonitorContent(DisplayState state) {
    if (state.isBlack) {
      return const Text('● BLACKOUT', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 11));
    }
    if (state.isClear) {
      return const Text('● BACKGROUND ONLY', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 11));
    }
    if (!state.isLive) {
      return const Text('No Active Broadcast', style: TextStyle(color: Colors.white30, fontSize: 12));
    }

    if (state.contentType == ContentType.scripture && state.activeScripture != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(state.activeScripture!.reference, style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 12)),
          const SizedBox(height: 6),
          Text(state.activeScripture!.text, maxLines: 4, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 11)),
        ],
      );
    } else if (state.contentType == ContentType.song && state.activeSongSlide != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(state.activeSongSlide!.sectionName, style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 12)),
          const SizedBox(height: 6),
          ...state.activeSongSlide!.lines.take(3).map((l) => Text(l, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11))),
        ],
      );
    }
    return const Icon(Icons.auto_awesome, color: Colors.amber, size: 28);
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

  Widget _buildScripturesTab() {
    return Column(
      children: [
        // Search bar
        TextField(
          controller: _scriptureSearchController,
          onChanged: _onSearchScripture,
          style: const TextStyle(color: Colors.white, fontSize: 13),
          decoration: InputDecoration(
            hintText: "Search Bible by reference or keyword ('John 3:16', 'faith and works', 'Psalm 23')...",
            hintStyle: const TextStyle(color: Colors.white38),
            prefixIcon: const Icon(Icons.search, color: Colors.white38),
            suffixIcon: _isSearchingScripture ? const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2, color: Colors.amber)) : null,
            filled: true,
            fillColor: const Color(0xFF0F172A),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E293B))),
          ),
        ),
        const SizedBox(height: 12),

        // EasyWorship Verse Stepper
        if (_displaySync.state.contentType == ContentType.scripture && _displaySync.state.activeScripture != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.amber.withOpacity(0.4)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: _prevVerse,
                      icon: const Icon(Icons.chevron_left, color: Colors.white),
                      style: IconButton.styleFrom(backgroundColor: const Color(0xFF1E293B)),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.amber.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.amber.withOpacity(0.4)),
                      ),
                      child: Text(
                        _displaySync.state.activeScripture!.reference,
                        style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: _nextVerse,
                      icon: const Icon(Icons.chevron_right, color: Colors.white),
                      style: IconButton.styleFrom(backgroundColor: const Color(0xFF1E293B)),
                    ),
                  ],
                ),

                // Chapter Quick Verse Hop
                if (_chapterVerses.isNotEmpty)
                  SizedBox(
                    height: 32,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      shrinkWrap: true,
                      itemCount: _chapterVerses.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 4),
                      itemBuilder: (ctx, idx) {
                        final v = _chapterVerses[idx];
                        final isLive = _displaySync.state.activeScripture?.reference == v.reference;
                        return ElevatedButton(
                          onPressed: () => _selectVerse(v),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isLive ? Colors.amber : const Color(0xFF1E293B),
                            foregroundColor: isLive ? Colors.black : Colors.white70,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(28, 28),
                          ),
                          child: Text('${v.verse}'),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Results or Chapter Browser
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            padding: const EdgeInsets.all(12),
            child: _scriptureResults.isEmpty
                ? ListView.separated(
                    itemCount: _browseVerses.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (ctx, idx) {
                      final item = _browseVerses[idx];
                      final isLive = _displaySync.state.activeScripture?.reference == item.reference;
                      return ListTile(
                        onTap: () => _selectVerse(item),
                        tileColor: isLive ? Colors.amber.withOpacity(0.15) : const Color(0xFF020617),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(color: isLive ? Colors.amber : const Color(0xFF1E293B)),
                        ),
                        leading: Text('${item.verse}', style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold)),
                        title: Text(item.text, style: const TextStyle(color: Colors.white, fontSize: 13)),
                        trailing: ElevatedButton(
                          onPressed: () => _selectVerse(item),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isLive ? const Color(0xFF10B981) : Colors.amber,
                            foregroundColor: Colors.black,
                          ),
                          child: Text(isLive ? '● Live' : 'Go Live'),
                        ),
                      );
                    },
                  )
                : ListView.separated(
                    itemCount: _scriptureResults.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (ctx, idx) {
                      final item = _scriptureResults[idx];
                      return ListTile(
                        onTap: () => _selectVerse(item),
                        tileColor: const Color(0xFF020617),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: Color(0xFF1E293B))),
                        title: Text(item.reference, style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold)),
                        subtitle: Text(item.text, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        trailing: ElevatedButton(
                          onPressed: () => _selectVerse(item),
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.amber, foregroundColor: Colors.black),
                          child: const Text('Go Live'),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildAiTab() {
    return Row(
      children: [
        // Live speech transcription log
        Expanded(
          flex: 6,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Live Speech Transcription', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                    Row(
                      children: [
                        Text('Auto-Push Live', style: GoogleFonts.outfit(color: Colors.white60, fontSize: 11)),
                        Switch(
                          value: _autoPush,
                          activeColor: Colors.amber,
                          onChanged: (v) => setState(() => _autoPush = v),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: ListView.builder(
                    controller: _transcriptScrollController,
                    itemCount: _transcriptHistory.length + (_currentInterim.isNotEmpty ? 1 : 0),
                    itemBuilder: (ctx, idx) {
                      if (idx == _transcriptHistory.length) {
                        return Text('● [live] $_currentInterim', style: const TextStyle(color: Colors.amber, fontStyle: FontStyle.italic, fontSize: 12));
                      }
                      final item = _transcriptHistory[idx];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2.0),
                        child: Text('[${item.time}] ${item.text}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),

        // Auto detected citations list
        Expanded(
          flex: 4,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Detected Citations (${_detectedVerses.length})', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(height: 10),
                Expanded(
                  child: ListView.separated(
                    itemCount: _detectedVerses.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (ctx, idx) {
                      final item = _detectedVerses[idx];
                      return ListTile(
                        tileColor: const Color(0xFF020617),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: Color(0xFF1E293B))),
                        title: Text(item.reference, style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 12)),
                        subtitle: Text(item.text, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 11)),
                        trailing: ElevatedButton(
                          onPressed: () {
                            _selectVerse(VerseItem(
                              reference: item.reference,
                              book: item.reference.split(' ').first,
                              chapter: 1,
                              verse: 1,
                              text: item.text,
                            ));
                          },
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.amber, foregroundColor: Colors.black),
                          child: const Text('Project'),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSongsTab() {
    final filteredSongs = _songEngine.songs
        .where((s) => s.title.toLowerCase().contains(_songSearchController.text.toLowerCase()) || s.artist.toLowerCase().contains(_songSearchController.text.toLowerCase()))
        .toList();

    return Row(
      children: [
        // Song List
        Expanded(
          flex: 4,
          child: Column(
            children: [
              TextField(
                controller: _songSearchController,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(color: Colors.white, fontSize: 12),
                decoration: InputDecoration(
                  hintText: 'Search worship songs...',
                  hintStyle: const TextStyle(color: Colors.white30),
                  prefixIcon: const Icon(Icons.search, color: Colors.white38),
                  filled: true,
                  fillColor: const Color(0xFF0F172A),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E293B))),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.separated(
                  itemCount: filteredSongs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (ctx, idx) {
                    final song = filteredSongs[idx];
                    final isSelected = _selectedSong?.id == song.id;
                    return ListTile(
                      onTap: () => setState(() {
                        _selectedSong = song;
                      }),
                      tileColor: isSelected ? Colors.amber.withOpacity(0.2) : const Color(0xFF0F172A),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: isSelected ? Colors.amber : const Color(0xFF1E293B))),
                      title: Text(song.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                      subtitle: Text(song.artist, style: const TextStyle(color: Colors.white38, fontSize: 10)),
                      trailing: Text('${song.sections.length} Slides', style: const TextStyle(color: Colors.amber, fontSize: 10)),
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
              ? const Center(child: Text('Select a song to project', style: TextStyle(color: Colors.white38)))
              : Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF1E293B)),
                  ),
                  child: ListView.separated(
                    itemCount: _selectedSong!.sections.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (ctx, idx) {
                      final section = _selectedSong!.sections[idx];
                      final isLive = _displaySync.state.contentType == ContentType.song &&
                          _displaySync.state.activeSongSlide?.songId == _selectedSong!.id &&
                          _displaySync.state.activeSongSlide?.slideIndex == idx;

                      return ListTile(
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
                        tileColor: isLive ? Colors.amber.withOpacity(0.15) : const Color(0xFF020617),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: isLive ? Colors.amber : const Color(0xFF1E293B))),
                        title: Text(section.name.toUpperCase(), style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 11)),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: section.lines.map((l) => Text(l, style: const TextStyle(color: Colors.white, fontSize: 12))).toList(),
                        ),
                        trailing: ElevatedButton(
                          onPressed: () {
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
                          style: ElevatedButton.styleFrom(backgroundColor: isLive ? const Color(0xFF10B981) : Colors.amber, foregroundColor: Colors.black),
                          child: Text(isLive ? '● Live' : 'Live'),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildMediaTab() {
    final list = _mediaEngine.mediaList;
    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.4,
      ),
      itemCount: list.length,
      itemBuilder: (ctx, idx) {
        final media = list[idx];
        final isLive = _displaySync.state.contentType == ContentType.media && _displaySync.state.activeMedia?.id == media.id;
        return Container(
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: isLive ? Colors.amber : const Color(0xFF1E293B)),
          ),
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(media.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
              if (media.titleText != null)
                Text(media.titleText!, style: const TextStyle(color: Colors.amber, fontSize: 12, fontWeight: FontWeight.bold)),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  OutlinedButton(
                    onPressed: () => _displaySync.setBackground(media.cssBackground ?? ''),
                    child: const Text('BG Only', style: TextStyle(fontSize: 10, color: Colors.white70)),
                  ),
                  ElevatedButton(
                    onPressed: () => _displaySync.setLiveMedia(media),
                    style: ElevatedButton.styleFrom(backgroundColor: isLive ? const Color(0xFF10B981) : Colors.amber, foregroundColor: Colors.black),
                    child: Text(isLive ? '● Live' : 'Live'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
