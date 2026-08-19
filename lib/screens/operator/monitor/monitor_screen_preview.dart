import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../services/display_theme_renderer.dart';
import '../../../widgets/church_logo_view.dart';
import '../../tv/tv_alert_ticker.dart';
import '../../tv/tv_countdown_render.dart';
import 'live_monitor_video_preview.dart';

class MonitorScreenPreview extends StatelessWidget {
  final DisplayState state;

  const MonitorScreenPreview({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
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
        showTranslation: theme.showTranslation,
      );
    }

    final calculatedBodySize = (baseFont * multiplier).roundToDouble();
    final calculatedHeaderSize = (headerFont * multiplier).roundToDouble();
    final calculatedSubSize = ((headerFont * 0.75) * multiplier)
        .roundToDouble();

    final mainPreview = AnimatedSwitcher(
      duration: DisplayThemeRenderer.getTransitionDuration(theme),
      transitionBuilder: (child, animation) =>
          DisplayThemeRenderer.buildTransition(
            child: child,
            animation: animation,
            transitionType: theme.transitionType,
            isPreview: true,
          ),
      child: _buildPreviewContent(
        state: state,
        theme: theme,
        calculatedHeaderSize: calculatedHeaderSize,
        calculatedSubSize: calculatedSubSize,
        calculatedBodySize: calculatedBodySize,
        headerFont: headerFont,
      ),
    );

    if (state.activeAlert != null &&
        (state.isLive || state.activeAlert!.isLive)) {
      return Stack(
        children: [
          Positioned.fill(child: mainPreview),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(13),
              ),
              child: TvAlertTicker(
                key: ValueKey(
                  'prev_alert_${state.activeAlert!.id}_${state.activeAlert!.createdAtEpochMs}',
                ),
                alert: state.activeAlert!,
                isPreview: true,
              ),
            ),
          ),
        ],
      );
    }

    return mainPreview;
  }

  Widget _buildPreviewContent({
    required DisplayState state,
    required DisplayThemeConfig theme,
    required double calculatedHeaderSize,
    required double calculatedSubSize,
    required double calculatedBodySize,
    required double headerFont,
  }) {
    if (state.contentType == ContentType.scripture &&
        state.activeScripture != null) {
      return Center(
        key: ValueKey(
          'prev_scripture_${state.activeScripture!.reference}_${state.activeScripture!.translation}',
        ),
        child: SizedBox.expand(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.center,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16.0,
                  vertical: 8.0,
                ),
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
                    const SizedBox(height: 8),
                    Container(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: Text(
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
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    } else if (state.contentType == ContentType.song &&
        state.activeSongSlide != null) {
      return Center(
        key: ValueKey(
          'prev_song_${state.activeSongSlide!.songId}_${state.activeSongSlide!.slideIndex}',
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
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
                ...state.activeSongSlide!.lines.map((l) {
                  final parsed = ParsedLyricLine.parse(l);
                  final showSub = theme.showTranslation && parsed.hasTranslation;
                  final primaryText = theme.showTranslation
                      ? (parsed.hasTranslation ? parsed.primary : l)
                      : parsed.primary;

                  return Padding(
                    padding: EdgeInsets.symmetric(vertical: showSub ? 1.0 : 1.5),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          primaryText,
                          textAlign: TextAlign.center,
                          style: DisplayThemeRenderer.getTextStyle(
                            fontSize: calculatedBodySize,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            fontFamily: theme.fontFamily,
                            lineHeight: 1.2,
                            isPreview: true,
                          ),
                        ),
                        if (showSub) ...[
                          const SizedBox(height: 1),
                          Text(
                            parsed.translation!,
                            textAlign: TextAlign.center,
                            style: DisplayThemeRenderer.getTextStyle(
                              fontSize: (calculatedBodySize * 0.58).clamp(6.0, 20.0),
                              fontWeight: FontWeight.w500,
                              color: DisplayThemeRenderer.getHeaderColor(state).withAlpha(220),
                              fontFamily: theme.fontFamily,
                              lineHeight: 1.15,
                              isPreview: true,
                            ).copyWith(fontStyle: FontStyle.italic),
                          ),
                        ],
                      ],
                    ),
                  );
                }),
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
        ),
      );
    } else if (state.contentType == ContentType.media &&
        state.activeMedia != null) {
      return Center(
        key: ValueKey('prev_media_${state.activeMedia!.id}'),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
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
        ),
      );
    } else if (state.contentType == ContentType.countdown &&
        state.activeCountdown != null) {
      return KeyedSubtree(
        key: ValueKey(
          'prev_countdown_${state.activeCountdown!.id}_${state.activeCountdown!.style}',
        ),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: TvCountdownRender(
              state: state,
              calculatedHeaderSize: calculatedHeaderSize,
              calculatedBodySize: calculatedBodySize,
              isPreview: true,
            ),
          ),
        ),
      );
    } else if (state.contentType == ContentType.photo &&
        state.activePhotoPath.isNotEmpty) {
      return SizedBox.expand(
        key: ValueKey('prev_photo_${state.activePhotoPath}'),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: Container(
            color: Colors.black,
            child: Transform.scale(
              scale: state.imageZoom,
              child: Image.file(
                File(state.activePhotoPath),
                fit: BoxFit.contain,
                errorBuilder: (_, e, s) => const Center(
                  child: Icon(Icons.broken_image, color: Colors.white38),
                ),
              ),
            ),
          ),
        ),
      );
    } else if (state.contentType == ContentType.video &&
        state.activeVideoPath.isNotEmpty) {
      return LiveMonitorVideoPreview(
        key: ValueKey('prev_video_${state.activeVideoPath}'),
        state: state,
      );
    }

    return Center(
      key: ValueKey(
        'prev_logo_${state.churchLogo.id}_${state.churchLogo.template}',
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: ChurchLogoView(
          logo: state.churchLogo,
          fontFamily: theme.fontFamily,
          nameFontSize: headerFont,
          taglineFontSize: headerFont * 0.5,
          emblemSize: 44,
          fullscreenPhoto: true,
          zoom: state.imageZoom,
        ),
      ),
    );
  }
}
