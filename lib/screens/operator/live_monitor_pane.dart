import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/models.dart';
import '../../services/display_sync.dart';
import '../../services/display_theme_renderer.dart';
import '../../services/theme_service.dart';
import '../../widgets/church_logo_view.dart';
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
    final colors = context.colors;

    return Container(
      width: 330,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface.withAlpha(context.isDark ? 120 : 180),
        border: Border(
          left: BorderSide(
            color: colors.border.withAlpha(context.isDark ? 20 : 15),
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
                  Icon(Icons.tv, size: 16, color: colors.primary),
                  const SizedBox(width: 6),
                  Text(
                    'LIVE MONITOR',
                    style: GoogleFonts.outfit(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.0,
                      color: colors.textSecondary,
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
                        ? colors.goldPrimary
                        : colors.surfaceVariant,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: state.isLive && !state.isBlack && !state.isClear
                        ? [
                            BoxShadow(
                              color: colors.goldPrimary.withAlpha(90),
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
                              ? colors.liveBadgeText
                              : colors.textMuted,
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
                              ? colors.liveBadgeText
                              : colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Rehearsal Mode Banner — preview only, projector untouched.
          if (displaySync.rehearsalMode) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: colors.primary.withAlpha(28),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.primary.withAlpha(90)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.preview, size: 14, color: Colors.amber),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'REHEARSAL — preview only, projector unchanged',
                      style: GoogleFonts.outfit(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: Colors.amber,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => displaySync.applyRehearsal(),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.emeraldLive,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'GO LIVE',
                        style: GoogleFonts.outfit(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: colors.liveBadgeText,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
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
                    color: colors.border.withAlpha(context.isDark ? 35 : 25),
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
                  label: 'Prev',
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
                    color: colors.primary,
                  ),
                ),
                GlassButton(
                  icon: const Icon(Icons.arrow_forward, size: 13),
                  label: 'Next',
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
          Divider(color: colors.border.withAlpha(20)),
          const SizedBox(height: 6),

          // Theme & Typography Controls
          Text(
            'OUTPUT STYLING & THEMES',
            style: GoogleFonts.outfit(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.8,
              color: colors.textSecondary,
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
            'Toggle ON AIR to restore projection',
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
      multiplier = DisplayThemeRenderer.getScriptureScale(
        state.activeScripture!.text,
        isPreview: true,
      );
    } else if (state.contentType == ContentType.song &&
        state.activeSongSlide != null) {
      multiplier = DisplayThemeRenderer.getSongScale(
        state.activeSongSlide!.lines,
        isPreview: true,
      );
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
                      color: DisplayThemeRenderer.getHeaderColor(state),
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
                        color: DisplayThemeRenderer.getHeaderColor(
                          state,
                        ).withAlpha(200),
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
                  color: DisplayThemeRenderer.getHeaderColor(state),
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
                    color: DisplayThemeRenderer.getHeaderColor(state),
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
    } else if (state.contentType == ContentType.photo &&
        state.activePhotoPath.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.file(
          File(state.activePhotoPath),
          fit: BoxFit.cover,
          errorBuilder: (_, e, s) =>
              const Icon(Icons.broken_image, color: Colors.white38),
        ),
      );
    } else if (state.contentType == ContentType.video &&
        state.activeVideoPath.isNotEmpty) {
      final fileName = state.activeVideoPath.split(Platform.pathSeparator).last;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.play_circle_filled,
            color: DisplayThemeRenderer.getHeaderColor(state),
            size: 32,
          ),
          const SizedBox(height: 6),
          Text(
            'NOW PLAYING',
            style: GoogleFonts.outfit(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: DisplayThemeRenderer.getHeaderColor(state),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            fileName,
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(fontSize: 11, color: Colors.white),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      );
    }
    // Centered (not a scroll view): the full-bleed photo stack needs bounded
    // height, and every logo layout is compact enough to fit the monitor box.
    return Center(
      child: ChurchLogoView(
        logo: state.churchLogo,
        fontFamily: theme.fontFamily,
        nameFontSize: headerFont,
        taglineFontSize: headerFont * 0.5,
        emblemSize: 44,
        // Mirror the projector: photos render full-bleed, edge to edge,
        // including the operator's Ctrl+/Ctrl− zoom.
        fullscreenPhoto: true,
        zoom: state.imageZoom,
      ),
    );
  }
}
