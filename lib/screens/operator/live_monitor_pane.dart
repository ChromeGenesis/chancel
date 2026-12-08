import 'package:flutter/material.dart';
import '../../models/models.dart';
import '../../services/display_sync.dart';
import '../../services/display_theme_renderer.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass_widgets.dart';
import 'monitor/monitor_active_deck.dart';
import 'monitor/monitor_screen_preview.dart';
import 'monitor/monitor_theme_controls.dart';

class LiveMonitorPane extends StatefulWidget {
  final VoidCallback onPrevVerse;
  final VoidCallback onNextVerse;

  const LiveMonitorPane({
    super.key,
    required this.onPrevVerse,
    required this.onNextVerse,
  });

  @override
  State<LiveMonitorPane> createState() => _LiveMonitorPaneState();
}

class _LiveMonitorPaneState extends State<LiveMonitorPane> {
  final DisplaySyncService _displaySync = DisplaySyncService.instance;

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

  /// Opens a fullscreen pop-out that renders the exact TV/projector output at
  /// true projector font scale — so the operator can verify Strong's
  /// interlinear, spotlights and theme styling without opening the projector
  /// window. Live-updates with the display state; Esc or the close button
  /// dismisses it.
  void _openFullscreenPreview() {
    final displaySync = DisplaySyncService.instance;
    showDialog(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black,
      builder: (_) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: ListenableBuilder(
          listenable: displaySync,
          builder: (context, _) {
            final liveState = displaySync.state;
            return Stack(
              children: [
                Positioned.fill(
                  child: Container(
                    decoration: DisplayThemeRenderer.getBackgroundDecoration(
                      liveState,
                      isPreview: false,
                    ),
                    child: Center(
                      child: MonitorScreenPreview(
                        state: liveState,
                        isPreview: false,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 14,
                  right: 14,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withAlpha(150),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Text(
                          'TV PREVIEW · EXACT PROJECTOR OUTPUT',
                          style: OutfitStyle.get(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                            color: Colors.white60,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: 'Close (Esc)',
                        child: GestureDetector(
                          onTap: () => Navigator.of(context).pop(),
                          child: Container(
                            padding: const EdgeInsets.all(7),
                            decoration: const BoxDecoration(
                              color: Colors.black54,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final displaySync = DisplaySyncService.instance;
    final state = displaySync.state;
    final colors = context.colors;
    final isBroadcasting = state.isLive && !state.isBlack && !state.isClear;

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
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              // 1. Live Monitor Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.tv, size: 16, color: colors.primary),
                      const SizedBox(width: 6),
                      const SectionLabel(
                        'LIVE MONITOR',
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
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
                        color: isBroadcasting
                            ? colors.goldPrimary
                            : colors.surfaceVariant,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: isBroadcasting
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
                              color: isBroadcasting
                                  ? colors.liveBadgeText
                                  : colors.textMuted,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            isBroadcasting ? 'ON AIR' : 'STANDBY',
                            style: OutfitStyle.get(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: isBroadcasting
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

              const SizedBox(height: 10),

              // 2. Live Confidence Box / TV Monitor Preview
              // Height runs slightly taller than 16:9 (exact 16:9 of the
              // 302px content width would be 170px) so the centered 16:9
              // preview stage gets vertical breathing room — the theme
              // background fills the extra space, no letterboxing. The
              // stage stays width-bound, so line wrapping still mirrors
              // the projector exactly.
              Container(
                height: 200,
                width: double.infinity,
                clipBehavior: Clip.antiAlias,
                decoration:
                    DisplayThemeRenderer.getBackgroundDecoration(
                      state,
                      isPreview: true,
                    ).copyWith(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: displaySync.previewMode
                            ? colors.roseDanger.withAlpha(
                                context.isDark ? 160 : 190,
                              )
                            : colors.border.withAlpha(context.isDark ? 35 : 25),
                        width: displaySync.previewMode ? 1.5 : 1.0,
                      ),
                    ),
                child: Stack(
                  children: [
                    // Tap anywhere on the preview to open the fullscreen TV preview.
                    Positioned.fill(
                      child: GestureDetector(
                        onTap: _openFullscreenPreview,
                        child: Padding(
                          padding:
                              (state.contentType == ContentType.photo ||
                                  (state.contentType == ContentType.splash &&
                                      (state.churchSplash.template == 'photo' ||
                                          state.churchSplash.template ==
                                              'blank') &&
                                      state.churchSplash.hasPhoto) ||
                                  state.contentType == ContentType.video)
                              ? EdgeInsets.zero
                              : const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                          child: Center(
                            child: MonitorScreenPreview(state: state),
                          ),
                        ),
                      ),
                    ),
                    // Continuation-slide transport, right on the preview: a
                    // section that paginated ("BRIDGE 1/2") lists its sub-slides
                    // here, so part 2 is one click away from the picture the
                    // operator is watching instead of only via the deck's Next
                    // Slide button. Sits above the tap-to-fullscreen layer and
                    // swallows its own taps.
                    if (state.contentType == ContentType.song &&
                        state.activeSongSlide != null &&
                        state.activeSongSlide!.partCount > 1)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 6,
                        child: Center(
                          child: SongSlidePartNav(
                            partCount: state.activeSongSlide!.partCount,
                            activePartIndex: state.activeSongSlide!.partIndex,
                            sectionLabel: state.activeSongSlide!.sectionName,
                            onSelectPart: displaySync.goToSongPart,
                            onPrevious: displaySync.prevSongSlide,
                            onNext: displaySync.nextSongSlide,
                          ),
                        ),
                      ),
                    // Top-right controls: Preview Active indicator (tap to exit
                    // preview / go live) + Fullscreen TV Preview toggle.
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (displaySync.previewMode)
                            Tooltip(
                              message:
                                  'Preview Mode Active (Projector untouched)\nClick to exit preview',
                              child: GestureDetector(
                                onTap: () => displaySync.setPreviewMode(false),
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: colors.roseDanger.withAlpha(210),
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: colors.roseDanger.withAlpha(120),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: const Icon(
                                    Icons.visibility_off_rounded,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          const SizedBox(width: 6),
                          Tooltip(
                            message:
                                'Fullscreen TV Preview\nShows exactly what the projector/TV displays',
                            child: Semantics(
                              button: true,
                              label: 'Expand fullscreen preview',
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  onTap: _openFullscreenPreview,
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      // A white chip over the dark preview: the
                                      // old slate-on-slate disc read as disabled
                                      // in light mode even though the whole
                                      // preview is a tap target.
                                      color: Colors.white.withAlpha(
                                        context.isDark ? 228 : 246,
                                      ),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.black.withAlpha(
                                          context.isDark ? 40 : 30,
                                        ),
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withAlpha(45),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: const Icon(
                                      Icons.open_in_full_rounded,
                                      size: 14,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // 3. Fixed-Height Active Cue & Transport Deck (Zero Layout Shifts)
              // Any overlay floating over the output (a corner countdown) adds
              // its controls at the top of THIS card rather than in a deck of
              // its own — see MonitorActiveDeck.
              MonitorActiveDeck(
                displaySync: displaySync,
                state: state,
                onPrevVerse: widget.onPrevVerse,
                onNextVerse: widget.onNextVerse,
              ),

              // 4. Output Styling & Theme Selectors (100% Static Position)
              MonitorThemeControls(displaySync: displaySync, state: state),
            ],
          ),
        ),
      ),
    );
  }
}
