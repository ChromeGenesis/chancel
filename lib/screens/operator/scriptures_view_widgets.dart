import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/models.dart';
import '../../services/deepgram_live_service.dart';
import '../../services/display_sync.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass_widgets.dart';

/// Leading style for [VerseCard]: the full reference pill (search results)
/// or a compact verse-number tile (chapter browsing, where the book/chapter
/// is already on screen).
enum VerseCardLeading { reference, number }

/// Card for a single verse in the scriptures workspace. Search results and
/// chapter browsing share this render path so the two lists can't drift.
class VerseCard extends StatelessWidget {
  final VerseItem verse;
  final bool isLive;
  final VoidCallback onTap;
  final VoidCallback onCopy;
  final VerseCardLeading leading;

  const VerseCard({
    super.key,
    required this.verse,
    required this.isLive,
    required this.onTap,
    required this.onCopy,
    this.leading = VerseCardLeading.reference,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return GlassMorphicCard(
      isSelected: isLive,
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Tooltip(
            message: 'Copy verse',
            child: GestureDetector(
              onTap: onCopy,
              child: leading == VerseCardLeading.reference
                  ? Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primary.withAlpha(40),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: colors.primary.withAlpha(90)),
                      ),
                      child: Text(
                        verse.reference,
                        style: GoogleFonts.outfit(
                          color: colors.primary,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    )
                  : Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: isLive
                            ? colors.primary
                            : colors.primary.withAlpha(30),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: colors.primary.withAlpha(90)),
                      ),
                      child: Center(
                        child: Text(
                          '${verse.verse}',
                          style: GoogleFonts.outfit(
                            color: isLive
                                ? colors.scaffoldBackground
                                : colors.primary,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              verse.text,
              style: GoogleFonts.outfit(
                fontSize: 13,
                color: colors.foreground,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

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
/// (auto-push / transcript correction). Active state is tinted amber with a
/// border; inactive is muted.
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

/// Compact single-row chip strip of detected spoken references. The full
/// verse text is one hover away (tooltip) and the full list lives in a
/// bottom sheet — so spoken refs stay visible without stealing vertical
/// space from the chapter content.
class SpokenReferencesStrip extends StatelessWidget {
  final List<DetectedCitation> verses;
  final ValueChanged<VerseItem> onSelectVerse;

  const SpokenReferencesStrip({
    super.key,
    required this.verses,
    required this.onSelectVerse,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (verses.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.auto_awesome, size: 14, color: colors.primary),
            const SizedBox(width: 6),
            Text(
              'Spoken (${verses.length})',
              style: GoogleFonts.outfit(
                fontWeight: FontWeight.bold,
                fontSize: 11,
                color: colors.foreground,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SizedBox(
                height: 32,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: verses.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (ctx, idx) {
                    final item = verses[idx];
                    final isLive =
                        DisplaySyncService
                            .instance
                            .state
                            .activeScripture
                            ?.reference ==
                        item.reference;
                    return Tooltip(
                      message: '${item.reference}\n"${item.text}"',
                      waitDuration: const Duration(milliseconds: 500),
                      child: GestureDetector(
                        onTap: () => onSelectVerse(
                          VerseItem(
                            reference: item.reference,
                            book: item.reference.split(' ').first,
                            chapter: 1,
                            verse: 1,
                            text: item.text,
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isLive
                                ? colors.goldPrimary.withAlpha(28)
                                : colors.primary.withAlpha(20),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isLive
                                  ? colors.goldPrimary
                                  : colors.primary.withAlpha(70),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                item.reference,
                                style: GoogleFonts.outfit(
                                  color: isLive
                                      ? colors.textGold
                                      : colors.primary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                item.time,
                                style: GoogleFonts.firaCode(
                                  fontSize: 9,
                                  color: colors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(width: 8),
            GlassIconButton(
              icon: Icons.list_alt,
              size: 28,
              iconSize: 14,
              tooltip: 'All spoken references',
              onPressed: () => showSpokenReferencesSheet(
                context,
                verses: verses,
                onSelectVerse: onSelectVerse,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// Bottom sheet with the full live session transcript (settled lines plus the
/// current interim), with a copy-all action.
void showTranscriptSheet(
  BuildContext context, {
  required List<TranscriptItem> history,
  required String interim,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final colors = ctx.colors;
      return Container(
        height: MediaQuery.of(ctx).size.height * 0.6,
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.surface.withAlpha(245),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.borderGlass, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(100),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.radio, size: 15, color: colors.roseDanger),
                const SizedBox(width: 6),
                Text(
                  'Live Session Transcript',
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: colors.foreground,
                  ),
                ),
                const Spacer(),
                GlassIconButton(
                  icon: Icons.copy_rounded,
                  tooltip: 'Copy all transcript',
                  size: 28,
                  iconSize: 14,
                  onPressed: () {
                    final buffer = StringBuffer();
                    for (final item in history) {
                      buffer.writeln('[${item.time}] ${item.text}');
                    }
                    if (interim.trim().isNotEmpty) {
                      buffer.writeln('[live] $interim');
                    }
                    Clipboard.setData(
                      ClipboardData(text: buffer.toString().trim()),
                    );
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                ),
                const SizedBox(width: 6),
                GlassIconButton(
                  icon: Icons.close,
                  tooltip: 'Close',
                  size: 28,
                  iconSize: 14,
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: SelectableRegion(
                focusNode: FocusNode(),
                selectionControls: materialTextSelectionControls,
                child: history.isEmpty && interim.isEmpty
                    ? Center(
                        child: Text(
                          'No speech captured yet.',
                          style: GoogleFonts.outfit(
                            color: colors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      )
                    : ListView(
                        children: [
                          for (final item in history)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: RichText(
                                text: TextSpan(
                                  children: [
                                    TextSpan(
                                      text: '[${item.time}] ',
                                      style: GoogleFonts.firaCode(
                                        color: colors.textMuted,
                                        fontSize: 11,
                                      ),
                                    ),
                                    TextSpan(
                                      text: item.text,
                                      style: GoogleFonts.outfit(
                                        color: colors.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (interim.trim().isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Text(
                                '● [live] $interim',
                                style: GoogleFonts.firaCode(
                                  color: colors.textGold,
                                  fontStyle: FontStyle.italic,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Bottom sheet with the full list of spoken references (reference, verse
/// text, time). Tapping a card selects that verse.
void showSpokenReferencesSheet(
  BuildContext context, {
  required List<DetectedCitation> verses,
  required ValueChanged<VerseItem> onSelectVerse,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final colors = ctx.colors;
      return Container(
        height: MediaQuery.of(ctx).size.height * 0.6,
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.surface.withAlpha(245),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.borderGlass, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(100),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome, size: 15, color: colors.primary),
                const SizedBox(width: 6),
                Text(
                  'Spoken References (${verses.length})',
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: colors.foreground,
                  ),
                ),
                const Spacer(),
                GlassIconButton(
                  icon: Icons.close,
                  tooltip: 'Close',
                  size: 28,
                  iconSize: 14,
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.separated(
                itemCount: verses.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (ctx, idx) {
                  final item = verses[idx];
                  final isLive =
                      DisplaySyncService
                          .instance
                          .state
                          .activeScripture
                          ?.reference ==
                      item.reference;
                  return GlassMorphicCard(
                    isSelected: isLive,
                    borderRadius: 10,
                    padding: const EdgeInsets.all(10),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      onSelectVerse(
                        VerseItem(
                          reference: item.reference,
                          book: item.reference.split(' ').first,
                          chapter: 1,
                          verse: 1,
                          text: item.text,
                        ),
                      );
                    },
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: colors.primary.withAlpha(40),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: colors.primary.withAlpha(90),
                            ),
                          ),
                          child: Text(
                            item.reference,
                            style: GoogleFonts.outfit(
                              color: colors.primary,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            item.text,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.outfit(
                              fontSize: 11,
                              color: colors.textSecondary,
                              height: 1.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          item.time,
                          style: GoogleFonts.firaCode(
                            fontSize: 10,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      );
    },
  );
}
