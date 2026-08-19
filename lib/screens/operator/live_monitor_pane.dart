import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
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
                            style: GoogleFonts.outfit(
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

              // Rehearsal Mode Banner (preview only, projector untouched)
              if (displaySync.rehearsalMode) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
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
                          'REHEARSAL — preview only, projector untouched',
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

              // 2. Live Confidence Box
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
                        color: colors.border.withAlpha(
                          context.isDark ? 35 : 25,
                        ),
                        width: 1.0,
                      ),
                    ),
                padding:
                    (state.contentType == ContentType.photo ||
                        (state.contentType == ContentType.logo &&
                            (state.churchLogo.template == 'photo' ||
                                state.churchLogo.template == 'blank') &&
                            state.churchLogo.hasPhoto) ||
                        state.contentType == ContentType.video)
                    ? EdgeInsets.zero
                    : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Center(child: MonitorScreenPreview(state: state)),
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
