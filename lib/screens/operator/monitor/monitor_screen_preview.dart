import 'dart:io';

import 'package:flutter/material.dart';
import '../../../widgets/shared/text_style_cache.dart';

import '../../../models/models.dart';
import '../../../services/display_theme_renderer.dart';
import '../../../widgets/church_splash_view.dart';
import '../../tv/tv_alert_ticker.dart';
import '../../tv/tv_countdown_render.dart';
import '../../tv/tv_scripture_render.dart';
import 'live_monitor_video_preview.dart';

class MonitorScreenPreview extends StatelessWidget {
  final DisplayState state;

  /// True when rendering inside the small live-monitor pane (scaled-down
  /// fonts, lighter shadows). False when rendering the fullscreen TV preview
  /// pop-out, which uses the exact projector font sizes.
  final bool isPreview;

  const MonitorScreenPreview({
    super.key,
    required this.state,
    this.isPreview = true,
  });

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
            style: OutfitStyle.get(
              color: Colors.redAccent,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          Text(
            'Toggle ON AIR to restore projection',
            style: OutfitStyle.get(color: Colors.white54, fontSize: 10),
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
            style: OutfitStyle.get(
              color: Colors.amber,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          Text(
            'Press F3 to restore text',
            style: OutfitStyle.get(color: Colors.white54, fontSize: 10),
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
            style: OutfitStyle.get(
              color: Colors.white54,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          Text(
            'Click any verse or slide to broadcast',
            style: OutfitStyle.get(color: Colors.white30, fontSize: 10),
          ),
        ],
      );
    }

    final theme = state.theme;

    // Preview: 0.38x fonts sized to fill the Live Monitor pane via
    // FittedBox(fit: BoxFit.contain) which scales both UP and DOWN to
    // fill the available space proportionally — no overflow, no scrolling.
    // Fullscreen: projector-scale fonts rendered on a 1920×1080 TV surface
    // so line wrapping and proportions match the physical projector exactly.
    final baseFont = DisplayThemeRenderer.getBaseFontSize(
      theme.fontSize,
      isPreview: isPreview,
    );
    final headerFont = DisplayThemeRenderer.getHeaderFontSize(
      theme.headerSize,
      baseFont,
      isPreview: isPreview,
    );

    double multiplier = 1.0;
    if (state.contentType == ContentType.scripture &&
        state.activeScripture != null) {
      multiplier = DisplayThemeRenderer.getScriptureScale(
        state.activeScripture!.text,
        isPreview: isPreview,
      );
    } else if (state.contentType == ContentType.song &&
        state.activeSongSlide != null) {
      multiplier = DisplayThemeRenderer.getSongScale(
        state.activeSongSlide!.lines,
        isPreview: isPreview,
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
            isPreview: isPreview,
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
                isPreview: isPreview,
              ),
            ),
          ),
        ],
      );
    }

    return mainPreview;
  }

  /// Preview: FittedBox(contain) scales content UP or DOWN to fill the
  /// Live Monitor pane proportionally. Fullscreen: renders onto a true
  /// 1920×1080 TV surface so layout matches the projector exactly.
  Widget _fitSurface(Widget child) {
    if (isPreview) {
      return FittedBox(
        fit: BoxFit.contain,
        alignment: Alignment.center,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 290),
          child: child,
        ),
      );
    }
    // Fullscreen TV preview pop-out: 1920×1080 surface scaled to fit.
    return FittedBox(
      fit: BoxFit.contain,
      child: SizedBox(
        width: 1920,
        height: 1080,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 96, vertical: 56),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1728),
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewContent({
    required DisplayState state,
    required DisplayThemeConfig theme,
    required double calculatedHeaderSize,
    required double calculatedSubSize,
    required double calculatedBodySize,
    required double headerFont,
  }) {
    // Scripture reuses the TV renderer so the monitor preview shows exactly
    // what the projector shows — including Strong's interlinear and the
    // lexicon spotlight.
    if (state.contentType == ContentType.scripture &&
        state.activeScripture != null) {
      final scripture = Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 16.0,
          vertical: 8.0,
        ),
        child: TvScriptureRender(
          state: state,
          calculatedHeaderSize: calculatedHeaderSize,
          calculatedSubSize: calculatedSubSize,
          calculatedBodySize: calculatedBodySize,
          isPreview: isPreview,
        ),
      );
      return Center(
        key: ValueKey(
          'prev_scripture_${state.activeScripture!.reference}_${state.activeScripture!.translation}',
        ),
        child: _fitSurface(scripture),
      );
    } else if (state.contentType == ContentType.song &&
        state.activeSongSlide != null) {
      final songContent = Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  state.activeSongSlide!.sectionName.toUpperCase(),
                  style: DisplayThemeRenderer.getTextStyle(
                    fontSize: calculatedHeaderSize,
                    fontWeight: FontWeight.w800,
                    color: DisplayThemeRenderer.getHeaderColor(state),
                    fontFamily: theme.fontFamily,
                    isPreview: isPreview,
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
                            isPreview: isPreview,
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
                              isPreview: isPreview,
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
                  style: OutfitStyle.get(
                    fontSize: 9,
                    letterSpacing: 1,
                    color: Colors.white38,
                  ),
                ),
              ],
      );
      return Center(
        key: ValueKey(
          'prev_song_${state.activeSongSlide!.songId}_${state.activeSongSlide!.slideIndex}',
        ),
        child: _fitSurface(songContent),
      );
    } else if (state.contentType == ContentType.media &&
        state.activeMedia != null) {
      final mediaContent = Column(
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
                      isPreview: isPreview,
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
                      isPreview: isPreview,
                    ),
                  ),
                ],
              ],
      );
      return Center(
        key: ValueKey('prev_media_${state.activeMedia!.id}'),
        child: _fitSurface(mediaContent),
      );
    } else if (state.contentType == ContentType.countdown &&
        state.activeCountdown != null) {
      final countdown = TvCountdownRender(
        state: state,
        calculatedHeaderSize: calculatedHeaderSize,
        calculatedBodySize: calculatedBodySize,
        isPreview: isPreview,
      );
      return KeyedSubtree(
        key: ValueKey(
          'prev_countdown_${state.activeCountdown!.id}_${state.activeCountdown!.style}',
        ),
        child: _fitSurface(countdown),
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
        'prev_splash_${state.churchSplash.id}_${state.churchSplash.template}',
      ),
      child: _fitSurface(
        ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: ChurchSplashView(
            logo: state.churchSplash,
            fontFamily: theme.fontFamily,
            nameFontSize: headerFont,
            taglineFontSize: headerFont * 0.5,
            emblemSize: 44,
            fullscreenPhoto: true,
            zoom: state.imageZoom,
          ),
        ),
      ),
    );
  }
}
