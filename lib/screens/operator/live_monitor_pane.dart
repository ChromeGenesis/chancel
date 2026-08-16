import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/models.dart';
import '../../services/display_sync.dart';
import '../../services/display_theme_renderer.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass_widgets.dart';

class LiveMonitorPane extends StatelessWidget {
  final VoidCallback onPrevVerse;
  final VoidCallback onNextVerse;

  const LiveMonitorPane({
    super.key,
    required this.onPrevVerse,
    required this.onNextVerse,
  });

  @override
  Widget build(BuildContext context) {
    final displaySync = DisplaySyncService.instance;
    final state = displaySync.state;
    final isDark = context.isDark;

    return Container(
      width: 330,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0F172A).withAlpha(120)
            : Colors.white.withAlpha(180),
        border: Border(
          left: BorderSide(
            color: isDark
                ? Colors.white.withAlpha(20)
                : Colors.black.withAlpha(15),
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
                onTap: () => displaySync.toggleLive(),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: state.isLive && !state.isBlack && !state.isClear
                        ? const Color(0xFF10B981)
                        : (isDark
                              ? const Color(0xFF1E293B)
                              : const Color(0xFFE2E8F0)),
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
                          color:
                              state.isLive && !state.isBlack && !state.isClear
                              ? Colors.black
                              : Colors.white38,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        state.isLive && !state.isBlack && !state.isClear
                            ? 'ON AIR'
                            : 'STANDBY',
                        style: GoogleFonts.outfit(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color:
                              state.isLive && !state.isBlack && !state.isClear
                              ? Colors.black
                              : (isDark
                                    ? Colors.white60
                                    : const Color(0xFF64748B)),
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
            height: 175,
            width: double.infinity,
            decoration:
                DisplayThemeRenderer.getBackgroundDecoration(
                  state,
                  isPreview: true,
                ).copyWith(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withAlpha(35)
                        : Colors.black.withAlpha(25),
                    width: 1.0,
                  ),
                ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Center(child: _buildLiveMonitorContent(state)),
          ),
          const SizedBox(height: 8),

          // Verse Stepper Controls in Live Monitor
          if (state.contentType == ContentType.scripture &&
              state.activeScripture != null)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GlassButton(
                  icon: const Icon(Icons.arrow_back, size: 13),
                  label: 'Prev Verse',
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  fontSize: 11,
                  onPressed: onPrevVerse,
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  fontSize: 11,
                  onPressed: onNextVerse,
                ),
              ],
            ),

          const SizedBox(height: 12),
          Divider(
            color: isDark
                ? Colors.white.withAlpha(20)
                : Colors.black.withAlpha(20),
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
              _buildPresetChip(displaySync, 'vantablack', 'Vantablack'),
              _buildPresetChip(displaySync, 'midnight', 'Midnight Gold'),
              _buildPresetChip(displaySync, 'navy', 'Navy Sanctuary'),
              _buildPresetChip(displaySync, 'emerald', 'Emerald Grace'),
              _buildPresetChip(displaySync, 'crimson', 'Crimson Praise'),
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
              GlassSelectItem(
                value: 'huge',
                label: 'Huge (68px) - Recommended',
              ),
              GlassSelectItem(
                value: 'massive',
                label: 'Massive (88px) - High Contrast',
              ),
            ],
            onChanged: (val) {
              if (val != null) {
                displaySync.updateTheme(state.theme.copyWith(fontSize: val));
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
                displaySync.updateTheme(state.theme.copyWith(headerSize: val));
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
              GlassSelectItem(
                value: 'georgia',
                label: 'Classic Serif (Merriweather)',
              ),
            ],
            onChanged: (val) {
              if (val != null) {
                displaySync.updateTheme(state.theme.copyWith(fontFamily: val));
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPresetChip(
    DisplaySyncService displaySync,
    String id,
    String label,
  ) {
    final isSelected =
        displaySync.state.theme.preset == id &&
        displaySync.state.theme.customBg.isEmpty;
    return GlassChip(
      label: label,
      isSelected: isSelected,
      onTap: () => displaySync.updateTheme(
        displaySync.state.theme.copyWith(preset: id, customBg: ''),
      ),
    );
  }

  double _getScriptureScale(String text) {
    final len = text.length;
    if (len <= 100) return 1.0;
    if (len <= 180) return 0.90;
    if (len <= 280) return 0.80;
    if (len <= 400) return 0.70;
    return 0.60;
  }

  double _getSongScale(List<String> lines) {
    final count = lines.length;
    int maxLen = 0;
    for (var l in lines) {
      if (l.length > maxLen) maxLen = l.length;
    }
    if (count <= 3 && maxLen <= 40) return 1.0;
    if (count <= 5 && maxLen <= 50) return 0.88;
    if (count <= 7) return 0.76;
    return 0.65;
  }

  Widget _buildLiveMonitorContent(DisplayState state) {
    if (state.isBlack) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.videocam_off, color: Colors.redAccent, size: 28),
          const SizedBox(height: 6),
          Text(
            'BLACKOUT ACTIVE',
            style: GoogleFonts.outfit(
              color: Colors.redAccent,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          Text(
            'Press F2 to restore projection',
            style: GoogleFonts.outfit(color: Colors.white54, fontSize: 10),
          ),
        ],
      );
    }
    if (state.isClear) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.layers_clear, color: Colors.amber, size: 28),
          const SizedBox(height: 6),
          Text(
            'BACKGROUND ONLY',
            style: GoogleFonts.outfit(
              color: Colors.amber,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          Text(
            'Press F3 to restore text',
            style: GoogleFonts.outfit(color: Colors.white54, fontSize: 10),
          ),
        ],
      );
    }
    if (!state.isLive) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.auto_awesome, color: Colors.white30, size: 28),
          const SizedBox(height: 6),
          Text(
            'Standby / Off Air',
            style: GoogleFonts.outfit(
              color: Colors.white54,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          Text(
            'Click any verse or slide to broadcast',
            style: GoogleFonts.outfit(color: Colors.white30, fontSize: 10),
          ),
        ],
      );
    }

    final theme = state.theme;
    final baseFont = DisplayThemeRenderer.getBaseFontSize(
      theme.fontSize,
      isPreview: true,
    );
    final headerFont = DisplayThemeRenderer.getHeaderFontSize(
      theme.headerSize,
      baseFont,
      isPreview: true,
    );

    double multiplier = 1.0;
    if (state.contentType == ContentType.scripture &&
        state.activeScripture != null) {
      multiplier = _getScriptureScale(state.activeScripture!.text);
    } else if (state.contentType == ContentType.song &&
        state.activeSongSlide != null) {
      multiplier = _getSongScale(state.activeSongSlide!.lines);
    }

    final calculatedBodySize = (baseFont * multiplier).roundToDouble();
    final calculatedHeaderSize = (headerFont * multiplier).roundToDouble();
    final calculatedSubSize = ((headerFont * 0.75) * multiplier)
        .roundToDouble();

    if (state.contentType == ContentType.scripture &&
        state.activeScripture != null) {
      return SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    state.activeScripture!.reference,
                    style: DisplayThemeRenderer.getTextStyle(
                      fontSize: calculatedHeaderSize,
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
                        fontSize: calculatedSubSize,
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
                textAlign: TextAlign.center,
                style: DisplayThemeRenderer.getTextStyle(
                  fontSize: calculatedBodySize,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  fontFamily: theme.fontFamily,
                  lineHeight: 1.3,
                  isPreview: true,
                ),
              ),
            ],
          ),
        ),
      );
    } else if (state.contentType == ContentType.song &&
        state.activeSongSlide != null) {
      return SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                state.activeSongSlide!.sectionName.toUpperCase(),
                style: DisplayThemeRenderer.getTextStyle(
                  fontSize: calculatedHeaderSize,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFFFBBF24),
                  fontFamily: theme.fontFamily,
                  isPreview: true,
                ),
              ),
              const SizedBox(height: 4),
              ...state.activeSongSlide!.lines.map(
                (l) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 1.5),
                  child: Text(
                    l,
                    textAlign: TextAlign.center,
                    style: DisplayThemeRenderer.getTextStyle(
                      fontSize: calculatedBodySize,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      fontFamily: theme.fontFamily,
                      lineHeight: 1.25,
                      isPreview: true,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${state.activeSongSlide!.songTitle} • ${state.activeSongSlide!.songArtist}',
                style: GoogleFonts.outfit(
                  fontSize: 9,
                  letterSpacing: 1,
                  color: Colors.white38,
                ),
              ),
            ],
          ),
        ),
      );
    } else if (state.contentType == ContentType.media &&
        state.activeMedia != null) {
      return SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (state.activeMedia!.titleText != null &&
                  state.activeMedia!.titleText!.isNotEmpty)
                Text(
                  state.activeMedia!.titleText!,
                  textAlign: TextAlign.center,
                  style: DisplayThemeRenderer.getTextStyle(
                    fontSize: calculatedHeaderSize * 1.1,
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFFFBBF24),
                    fontFamily: theme.fontFamily,
                    isPreview: true,
                  ),
                ),
              if (state.activeMedia!.subtitleText != null &&
                  state.activeMedia!.subtitleText!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  state.activeMedia!.subtitleText!,
                  textAlign: TextAlign.center,
                  style: DisplayThemeRenderer.getTextStyle(
                    fontSize: calculatedBodySize,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    fontFamily: theme.fontFamily,
                    isPreview: true,
                  ),
                ),
              ],
            ],
          ),
        ),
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
}
