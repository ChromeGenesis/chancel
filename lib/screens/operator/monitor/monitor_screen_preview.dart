import 'dart:io';

import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/display_theme_renderer.dart';
import '../../../widgets/glass_widgets.dart';
import '../../../widgets/splash/church_splash_view.dart';
import '../../tv/tv_alert_ticker.dart';
import '../../tv/tv_countdown_render.dart';
import '../../tv/tv_overlay_timer.dart';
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
      return _overlayStatusPane(
        Column(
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
        ),
      );
    }
    if (!state.isLive) {
      return _overlayStatusPane(
        Column(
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
        ),
      );
    }

    final theme = state.theme;

    // Preview: 0.38x fonts rendered on a 720×405 stage (0.375× the
    // projector surface) via FittedBox(fit: BoxFit.contain) — the stage
    // fills the Live Monitor pane and wrapping/proportions mirror the
    // projector exactly.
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

    // Projector-scale metrics for sparse content rendered in fill mode
    // (splash, countdown, media): those renderers size themselves from the
    // fonts they're handed, so full-size metrics on the 0.375× stage make
    // them proportionally identical to the projector output instead of
    // preview-small glyphs floating in an oversized block.
    final tvBaseFont = DisplayThemeRenderer.getBaseFontSize(theme.fontSize);
    final tvHeaderFont = DisplayThemeRenderer.getHeaderFontSize(
      theme.headerSize,
      tvBaseFont,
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
        SongSection.collapseRuns(
          state.activeSongSlide!.lines,
        ).map((r) => r.line).toList(),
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
        tvBaseFont: tvBaseFont,
        tvHeaderFont: tvHeaderFont,
      ),
    );

    final hasAlert = state.isAlertOnAir;
    final overlay = state.overlayTimer;

    if (!hasAlert && overlay == null) return mainPreview;

    // Same layer order as the projector: content, then the corner countdown,
    // then the alert lower-third on top of both. The confidence monitor is
    // only useful if it shows the overlay too — otherwise the operator finds
    // out the timer is missing from the projection by looking at the wall.
    return Stack(
      children: [
        Positioned.fill(child: mainPreview),
        if (overlay != null)
          Positioned.fill(
            child: TvOverlayTimer(
              key: ValueKey('prev_overlay_${overlay.id}_${overlay.corner.id}'),
              timer: overlay,
              isPreview: isPreview,
              bottomInset: TvOverlayTimer.bottomInsetFor(
                timer: overlay,
                alertOnAir: hasAlert,
                isPreview: isPreview,
              ),
            ),
          ),
        if (hasAlert)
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

  /// Layers the corner countdown over a status pane (standby / background
  /// only). The projector keeps a persistent timer visible through those
  /// frames, so the monitor must not silently drop it. Blackout is excluded
  /// on purpose: that switch kills the whole output, overlay included.
  Widget _overlayStatusPane(Widget pane) {
    final overlay = state.overlayTimer;
    if (overlay == null) return pane;
    return Stack(
      children: [
        Positioned.fill(child: pane),
        Positioned.fill(
          child: TvOverlayTimer(
            key: ValueKey('prev_overlay_${overlay.id}_${overlay.corner.id}'),
            timer: overlay,
            isPreview: isPreview,
          ),
        ),
      ],
    );
  }

  /// Both surfaces render on a 16:9 stage so layout matches the projector:
  /// fullscreen uses the true 1920×1080 TV surface; the live-monitor pane
  /// uses a 720×405 stage (exactly 0.375× — matching the 0.38 preview font
  /// scale). Content lays out at its natural size inside the stage, then
  /// the inner FittedBox applies a content-aware fit:
  ///  - dense content (scripture, song lyrics): BoxFit.scaleDown — wraps at
  ///    the content width and only ever shrinks to fit, never grows.
  ///  - sparse content (splash, countdown, media title cards) with
  ///    [fill]: BoxFit.contain — scales UP to fill the stage the same way
  ///    the projector's Screen Fill does, and still shrinks if oversized.
  /// Either way content can never overflow or clip.
  Widget _fitSurface(Widget child, {bool fill = false}) {
    return FittedBox(
      fit: BoxFit.contain,
      alignment: Alignment.center,
      child: SizedBox(
        width: isPreview ? 720 : 1920,
        height: isPreview ? 405 : 1080,
        child: Center(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isPreview ? 16 : 96,
              vertical: isPreview ? 10 : 56,
            ),
            child: FittedBox(
              fit: fill ? BoxFit.contain : BoxFit.scaleDown,
              alignment: Alignment.center,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: isPreview ? 672 : 1728),
                child: child,
              ),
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
    required double tvBaseFont,
    required double tvHeaderFont,
  }) {
    // Scripture reuses the TV renderer so the monitor preview shows exactly
    // what the projector shows — including Strong's interlinear and the
    // lexicon spotlight.
    if (state.contentType == ContentType.scripture &&
        state.activeScripture != null) {
      final scripture = Padding(
        padding: isPreview
            ? const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0)
            : const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
        child: TvScriptureRender(
          state: state,
          calculatedHeaderSize: calculatedHeaderSize,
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
              fontSize: DisplayThemeRenderer.getSlideLabelSize(
                calculatedHeaderSize,
                isPreview: isPreview,
              ),
              fontWeight: FontWeight.w800,
              color: DisplayThemeRenderer.getHeaderColor(state),
              fontFamily: theme.fontFamily,
              isPreview: isPreview,
            ),
          ),
          const SizedBox(height: 4),
          ...DisplayThemeRenderer.collapseAndParseLyrics(
            state.activeSongSlide!.lines,
          ).map((run) {
            final parsed = run.parsed;
            final showSub = theme.showTranslation && parsed.hasTranslation;
            final primaryText = theme.showTranslation
                ? (parsed.hasTranslation ? parsed.primary : run.line)
                : parsed.primary;

            return Padding(
              padding: EdgeInsets.symmetric(vertical: showSub ? 1.0 : 1.5),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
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
                      ),
                      if (run.count > 1) ...[
                        // Must follow isPreview — hardcoding true gave the
                        // fullscreen preview the 28 px preview ceiling while
                        // the projector-scale lyric beside it ran ~100 px.
                        SizedBox(
                          width:
                              DisplayThemeRenderer.getRepeatBadgeSize(
                                calculatedBodySize,
                                isPreview: isPreview,
                              ) *
                              0.5,
                        ),
                        Text(
                          '×${run.count}',
                          style: DisplayThemeRenderer.getTextStyle(
                            fontSize:
                                DisplayThemeRenderer.getRepeatBadgeSize(
                                  calculatedBodySize,
                                  isPreview: isPreview,
                                ),
                            fontWeight: FontWeight.w900,
                            color: DisplayThemeRenderer.getHeaderColor(state),
                            fontFamily: theme.fontFamily,
                            isPreview: isPreview,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (showSub) ...[
                    const SizedBox(height: 1),
                    Text(
                      parsed.translation!,
                      textAlign: TextAlign.center,
                      style: DisplayThemeRenderer.getTextStyle(
                        fontSize:
                            DisplayThemeRenderer.getLyricTranslationSize(
                              calculatedBodySize,
                              isPreview: isPreview,
                            ),
                        fontWeight: FontWeight.w600,
                        color: DisplayThemeRenderer.getHeaderColor(
                          state,
                        ).withAlpha(235),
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
              fontSize: DisplayThemeRenderer.getSongFooterSize(
                calculatedBodySize,
                isPreview: isPreview,
              ),
              letterSpacing: 1,
              color: Colors.white70,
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
                fontSize: tvHeaderFont * 1.1,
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
                fontSize: tvBaseFont,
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
        child: _fitSurface(mediaContent, fill: true),
      );
    } else if (state.contentType == ContentType.countdown &&
        state.activeCountdown != null) {
      // Projector sizing (isPreview: false unlocks the real digit/ring
      // constants); the stage's fill fit scales it to output proportions.
      final countdown = TvCountdownRender(
        state: state,
        calculatedHeaderSize: tvHeaderFont,
        calculatedBodySize: tvBaseFont,
        isPreview: false,
      );
      return KeyedSubtree(
        key: ValueKey(
          'prev_countdown_${state.activeCountdown!.id}_${state.activeCountdown!.style}',
        ),
        child: _fitSurface(countdown, fill: true),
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
                // Confidence-monitor pane renders ~700 px wide — never decode
                // the full camera original for it.
                cacheWidth: 700,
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
            nameFontSize: tvHeaderFont,
            taglineFontSize: tvHeaderFont * 0.5,
            emblemSize: 44,
            fullscreenPhoto: true,
            zoom: state.imageZoom,
            animate: true,
          ),
        ),
        fill: true,
      ),
    );
  }
}
