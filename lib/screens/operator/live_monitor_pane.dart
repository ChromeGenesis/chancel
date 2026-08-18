import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/models.dart';
import '../../services/display_sync.dart';
import '../../services/display_theme_renderer.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass_widgets.dart';
import 'monitor/monitor_screen_preview.dart';
import 'monitor/monitor_theme_controls.dart';
import 'monitor/monitor_video_deck.dart';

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
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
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
                        boxShadow:
                            state.isLive && !state.isBlack && !state.isClear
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
                child: Center(child: MonitorScreenPreview(state: state)),
              ),
              const SizedBox(height: 8),

              // Verse Stepper Controls in Live Monitor
              if (state.contentType == ContentType.scripture &&
                  state.activeScripture != null) ...[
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
                const SizedBox(height: 6),
              ],

              // Video Playback Controls in Live Monitor
              if (state.contentType == ContentType.video &&
                  state.activeVideoPath.isNotEmpty)
                MonitorVideoDeck(displaySync: displaySync, state: state),

              // Output Styling & Theme Selectors
              MonitorThemeControls(displaySync: displaySync, state: state),
            ],
          ),
        ),
      ),
    );
  }
}
