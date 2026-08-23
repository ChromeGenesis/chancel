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
              Container(
                height: 189,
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
                            ? colors.roseDanger.withAlpha(context.isDark ? 160 : 190)
                            : colors.border.withAlpha(
                                context.isDark ? 35 : 25,
                              ),
                        width: displaySync.previewMode ? 1.5 : 1.0,
                      ),
                    ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Padding(
                        padding:
                            (state.contentType == ContentType.photo ||
                                (state.contentType == ContentType.splash &&
                                    (state.churchSplash.template == 'photo' ||
                                        state.churchSplash.template == 'blank') &&
                                    state.churchSplash.hasPhoto) ||
                                state.contentType == ContentType.video)
                            ? EdgeInsets.zero
                            : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Center(child: MonitorScreenPreview(state: state)),
                      ),
                    ),
                    // Top-right Preview Active Indicator (tap to exit preview / go live)
                    if (displaySync.previewMode)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Tooltip(
                          message: 'Preview Mode Active (Projector untouched)\nClick to exit preview',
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
                      ),
                  ],
                ),
              ),

              // 3. Fixed-Height Active Cue & Transport Deck (Zero Layout Shifts)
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
