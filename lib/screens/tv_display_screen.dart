import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:window_manager/window_manager.dart';
import '../models/models.dart';
import '../services/display_sync.dart';

class TvDisplayScreen extends StatefulWidget {
  final int windowId;

  const TvDisplayScreen({super.key, this.windowId = 0});

  @override
  State<TvDisplayScreen> createState() => _TvDisplayScreenState();
}

class _TvDisplayScreenState extends State<TvDisplayScreen> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;
  bool _isFullscreen = false;
  bool _showControls = false;

  @override
  void initState() {
    super.initState();
    _displaySync.addListener(_onStateChange);
  }

  @override
  void dispose() {
    _displaySync.removeListener(_onStateChange);
    super.dispose();
  }

  void _onStateChange() {
    if (mounted) setState(() {});
  }

  void _toggleFullscreen() async {
    _isFullscreen = !_isFullscreen;
    await windowManager.setFullScreen(_isFullscreen);
    setState(() {});
  }

  double _getScriptureScale(String text) {
    final len = text.length;
    if (len <= 140) return 1.0;
    if (len <= 250) return 0.88;
    if (len <= 380) return 0.74;
    if (len <= 520) return 0.62;
    return 0.50;
  }

  double _getSongScale(List<String> lines) {
    final count = lines.length;
    int maxLen = 0;
    for (var l in lines) {
      if (l.length > maxLen) maxLen = l.length;
    }
    if (count <= 4 && maxLen <= 45) return 1.0;
    if (count <= 6 && maxLen <= 55) return 0.84;
    if (count <= 8) return 0.70;
    return 0.58;
  }

  double _getBaseFontSize(String sizeKey) {
    switch (sizeKey) {
      case 'large':
        return 42.0;
      case 'xlarge':
        return 54.0;
      case 'massive':
        return 88.0;
      case 'huge':
      default:
        return 68.0;
    }
  }

  double _getHeaderFontSize(String headerSizeKey, double baseSize) {
    switch (headerSizeKey) {
      case 'small':
        return 28.0;
      case 'medium':
        return 38.0;
      case 'large':
        return 52.0;
      case 'xlarge':
        return 66.0;
      case 'auto':
      default:
        return baseSize * 0.75;
    }
  }

  BoxDecoration _getBackgroundDecoration(DisplayState state) {
    if (state.isBlack) {
      return const BoxDecoration(color: Colors.black);
    }
    final theme = state.theme;

    switch (theme.preset) {
      case 'navy':
        return const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.0,
            colors: [Color(0xFF1E293B), Color(0xFF0F172A), Color(0xFF020617)],
          ),
        );
      case 'emerald':
        return const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.0,
            colors: [Color(0xFF064E3B), Color(0xFF022C22), Color(0xFF01140E)],
          ),
        );
      case 'crimson':
        return const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.0,
            colors: [Color(0xFF4C0519), Color(0xFF1F040D), Color(0xFF020617)],
          ),
        );
      case 'transparent':
        return const BoxDecoration(color: Colors.transparent);
      case 'midnight':
      default:
        return const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.0,
            colors: [Color(0xFF111827), Color(0xFF030712), Colors.black],
          ),
        );
    }
  }

  TextStyle _getTextStyle({
    required double fontSize,
    required FontWeight fontWeight,
    required Color color,
    required String fontFamily,
    double lineHeight = 1.35,
  }) {
    final shadows = [
      Shadow(
        offset: const Offset(0, 4),
        blurRadius: 16.0,
        color: Colors.black.withOpacity(0.9),
      ),
      Shadow(
        offset: const Offset(0, 2),
        blurRadius: 6.0,
        color: Colors.black.withOpacity(0.95),
      ),
    ];

    if (fontFamily == 'georgia' || fontFamily == 'serif') {
      return GoogleFonts.merriweather(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: lineHeight,
        shadows: shadows,
      );
    }

    return GoogleFonts.outfit(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: lineHeight,
      shadows: shadows,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _displaySync.state;
    final theme = state.theme;

    if (state.isBlack) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: SizedBox.expand(),
      );
    }

    final baseFont = _getBaseFontSize(theme.fontSize);
    final headerFont = _getHeaderFontSize(theme.headerSize, baseFont);

    double multiplier = 1.0;
    if (state.contentType == ContentType.scripture && state.activeScripture != null) {
      multiplier = _getScriptureScale(state.activeScripture!.text);
    } else if (state.contentType == ContentType.song && state.activeSongSlide != null) {
      multiplier = _getSongScale(state.activeSongSlide!.lines);
    }

    final calculatedBodySize = (baseFont * multiplier).roundToDouble();
    final calculatedHeaderSize = (headerFont * multiplier).roundToDouble();
    final calculatedSubSize = ((headerFont * 0.5) * multiplier).roundToDouble();

    return Scaffold(
      backgroundColor: Colors.black,
      body: MouseRegion(
        onEnter: (_) => setState(() => _showControls = true),
        onExit: (_) => setState(() => _showControls = false),
        child: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: _getBackgroundDecoration(state),
          padding: const EdgeInsets.symmetric(horizontal: 64, vertical: 48),
          child: Stack(
            children: [
              // Fullscreen Floating Control Button
              Positioned(
                top: 8,
                right: 8,
                child: AnimatedOpacity(
                  opacity: _showControls ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: IconButton(
                    onPressed: _toggleFullscreen,
                    icon: Icon(
                      _isFullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                      color: Colors.white70,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black54,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: Colors.white12),
                      ),
                    ),
                  ),
                ),
              ),

              // Standby Subtle Watermark
              if (!state.isLive || state.isClear)
                Center(
                  child: Opacity(
                    opacity: 0.12,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.auto_awesome, size: 72, color: Colors.amber),
                        const SizedBox(height: 16),
                        Text(
                          'RHEMA SANCTUARY',
                          style: GoogleFonts.outfit(
                            fontSize: 20,
                            letterSpacing: 6,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // Live Content Render
              if (state.isLive && !state.isClear)
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1400),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // 1. Scripture Render
                        if (state.contentType == ContentType.scripture &&
                            state.activeScripture != null) ...[
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                state.activeScripture!.reference,
                                textAlign: TextAlign.center,
                                style: _getTextStyle(
                                  fontSize: calculatedHeaderSize,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFFFBBF24), // Amber-400
                                  fontFamily: theme.fontFamily,
                                  lineHeight: 1.1,
                                ),
                              ),
                              if (theme.showTranslation) ...[
                                const SizedBox(width: 14),
                                Text(
                                  state.activeScripture!.translation.toUpperCase(),
                                  style: _getTextStyle(
                                    fontSize: calculatedSubSize,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFFFDE68A), // Amber-200
                                    fontFamily: theme.fontFamily,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 28),
                          Text(
                            state.activeScripture!.text,
                            textAlign: TextAlign.center,
                            style: _getTextStyle(
                              fontSize: calculatedBodySize,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              fontFamily: theme.fontFamily,
                              lineHeight: 1.38,
                            ),
                          ),
                        ],

                        // 2. Song Lyrics Render
                        if (state.contentType == ContentType.song &&
                            state.activeSongSlide != null) ...[
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.music_note, color: Color(0xFFFBBF24), size: 24),
                              const SizedBox(width: 8),
                              Text(
                                state.activeSongSlide!.sectionName.toUpperCase(),
                                style: _getTextStyle(
                                  fontSize: calculatedSubSize,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFFFBBF24),
                                  fontFamily: theme.fontFamily,
                                ),
                              ),
                              if (state.activeSongSlide!.totalSlides > 1) ...[
                                const SizedBox(width: 10),
                                Text(
                                  '${state.activeSongSlide!.slideIndex + 1}/${state.activeSongSlide!.totalSlides}',
                                  style: GoogleFonts.firaCode(
                                    fontSize: calculatedSubSize * 0.8,
                                    color: Colors.amber.withOpacity(0.6),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 24),
                          ...state.activeSongSlide!.lines.map(
                            (line) => Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4.0),
                              child: Text(
                                line,
                                textAlign: TextAlign.center,
                                style: _getTextStyle(
                                  fontSize: calculatedBodySize,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                  fontFamily: theme.fontFamily,
                                  lineHeight: 1.3,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            '${state.activeSongSlide!.songTitle} • ${state.activeSongSlide!.songArtist}',
                            style: GoogleFonts.outfit(
                              fontSize: 15,
                              letterSpacing: 2,
                              color: Colors.white38,
                            ),
                          ),
                        ],

                        // 3. Media / Announcements Render
                        if (state.contentType == ContentType.media &&
                            state.activeMedia != null) ...[
                          if (state.activeMedia!.titleText != null &&
                              state.activeMedia!.titleText!.isNotEmpty)
                            Text(
                              state.activeMedia!.titleText!,
                              textAlign: TextAlign.center,
                              style: _getTextStyle(
                                fontSize: calculatedHeaderSize * 1.1,
                                fontWeight: FontWeight.w900,
                                color: const Color(0xFFFBBF24),
                                fontFamily: theme.fontFamily,
                              ),
                            ),
                          if (state.activeMedia!.subtitleText != null &&
                              state.activeMedia!.subtitleText!.isNotEmpty) ...[
                            const SizedBox(height: 20),
                            Text(
                              state.activeMedia!.subtitleText!,
                              textAlign: TextAlign.center,
                              style: _getTextStyle(
                                fontSize: calculatedBodySize * 0.9,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                                fontFamily: theme.fontFamily,
                              ),
                            ),
                          ],
                        ],

                        // 4. Church Logo Render
                        if (state.contentType == ContentType.logo) ...[
                          Container(
                            width: 100,
                            height: 100,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFD97706), Color(0xFFF59E0B)],
                                begin: Alignment.bottomLeft,
                                end: Alignment.topRight,
                              ),
                              borderRadius: BorderRadius.circular(28),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.amber.withOpacity(0.35),
                                  blurRadius: 32,
                                  offset: const Offset(0, 12),
                                ),
                              ],
                            ),
                            child: const Center(
                              child: Text(
                                'Ρ',
                                style: TextStyle(
                                  fontSize: 54,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            state.churchLogo.name,
                            style: _getTextStyle(
                              fontSize: calculatedHeaderSize,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              fontFamily: theme.fontFamily,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            state.churchLogo.tagline.toUpperCase(),
                            style: GoogleFonts.outfit(
                              fontSize: calculatedSubSize,
                              letterSpacing: 4,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFFFBBF24),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
