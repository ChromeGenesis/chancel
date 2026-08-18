import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../services/deepgram_live_service.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';
import 'scripture_sheets.dart';

/// Compact single-row live-speech strip shown above the verse list while the
/// AI mic is listening: Deepgram's settled final line, the live interim
/// hypothesis, correction status, and the auto-push toggle.
class LiveSpeechStrip extends StatelessWidget {
  final bool isListening;
  final String finalLine;
  final String interim;
  final List<TranscriptItem> history;
  final bool correctionBusy;
  final String? correctionText;
  final String? correctionRaw;
  final bool autoPush;
  final ValueChanged<bool> onAutoPushChanged;
  final bool correctionEnabled;
  final ValueChanged<bool> onCorrectionChanged;
  final bool correctionKeyConfigured;

  const LiveSpeechStrip({
    super.key,
    required this.isListening,
    required this.finalLine,
    required this.interim,
    required this.history,
    required this.correctionBusy,
    required this.correctionText,
    required this.correctionRaw,
    required this.autoPush,
    required this.onAutoPushChanged,
    required this.correctionEnabled,
    this.onCorrectionChanged = _noop,
    this.correctionKeyConfigured = false,
  });

  static void _noop(bool value) {}

  void _openTranscriptSheet(BuildContext context) {
    showTranscriptSheet(context, history: history, interim: interim);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return GlassMorphicCard(
      borderRadius: 12,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      style: const GlassCardStyle(
        backgroundAlpha: 40,
        borderAlpha: 45,
        blurSigma: 10,
      ),
      child: Row(
        children: [
          Icon(
            isListening ? Icons.radio : Icons.mic_none,
            size: 14,
            color: isListening ? colors.roseDanger : colors.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Deepgram's settled final line
                Text(
                  finalLine.isEmpty ? 'Listening…' : finalLine,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    color: colors.textSecondary,
                  ),
                ),
                // Live interim hypothesis (only while being recognized)
                if (interim.isNotEmpty)
                  Text(
                    '● $interim',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.firaCode(
                      fontSize: 10,
                      fontStyle: FontStyle.italic,
                      color: colors.textGold,
                    ),
                  ),
                if (correctionBusy) ...[
                  const SizedBox(height: 2),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 10,
                        height: 10,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.5,
                          color: colors.primary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'correcting…',
                        style: GoogleFonts.firaCode(
                          fontSize: 10,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ] else if (correctionText != null &&
                    correctionText != correctionRaw) ...[
                  const SizedBox(height: 2),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        size: 10,
                        color: colors.emeraldLive,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'corrected: $correctionText',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.firaCode(
                            fontSize: 10,
                            color: colors.emeraldLive,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          // Quick control cluster: Auto-push + Transcript correction toggles
          // + the full-transcript sheet.
          _StripTogglePill(
            active: autoPush,
            icon: Icons.bolt,
            label: 'AUTO-PUSH',
            tooltip: autoPush
                ? 'Auto-push ON — detected verses go to the display automatically'
                : 'Auto-push OFF — detected verses wait for manual push',
            onTap: () => onAutoPushChanged(!autoPush),
          ),
          const SizedBox(width: 6),
          _StripTogglePill(
            active: correctionEnabled,
            icon: Icons.auto_fix_high,
            label: 'CORRECT',
            tooltip: !correctionEnabled
                ? 'Transcript correction OFF — tap to enable'
                : correctionKeyConfigured
                ? 'Transcript correction ON — tap to disable'
                : 'Correction ON but no API key — add one in Settings',
            onTap: () => onCorrectionChanged(!correctionEnabled),
          ),
          const SizedBox(width: 6),
          GlassIconButton(
            icon: Icons.open_in_full,
            size: 28,
            iconSize: 14,
            tooltip: 'Full transcript',
            onPressed: () => _openTranscriptSheet(context),
          ),
        ],
      ),
    );
  }
}

/// Compact labeled toggle pill used in the live strip's control cluster
class _StripTogglePill extends StatelessWidget {
  final bool active;
  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback onTap;

  const _StripTogglePill({
    required this.active,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = colors.primary;
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: active ? accent.withAlpha(38) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: active
                  ? accent.withAlpha(200)
                  : colors.border.withAlpha(context.isDark ? 30 : 18),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 12, color: active ? accent : colors.textMuted),
              const SizedBox(width: 4),
              Text(
                label,
                style: GoogleFonts.outfit(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: active ? accent : colors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
