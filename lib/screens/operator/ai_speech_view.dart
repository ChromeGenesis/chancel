import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/models.dart';
import '../../services/bible_models.dart';
import '../../services/deepgram_live_service.dart';
import '../../services/display_sync.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass_widgets.dart';

class AiSpeechView extends StatelessWidget {
  final bool isListening;
  final bool autoPush;
  final ValueChanged<bool> onAutoPushChanged;
  final List<TranscriptItem> transcriptHistory;
  final String currentInterim;
  final List<DetectedCitation> detectedVerses;
  final ScrollController transcriptScrollController;
  final ValueChanged<VerseItem> onSelectVerse;
  final void Function(VerseItem)? onCopyVerse;
  final BibleTestamentFilter testamentFilter;
  final ValueChanged<BibleTestamentFilter> onTestamentFilterChanged;

  const AiSpeechView({
    super.key,
    required this.isListening,
    required this.autoPush,
    required this.onAutoPushChanged,
    required this.transcriptHistory,
    required this.currentInterim,
    required this.detectedVerses,
    required this.transcriptScrollController,
    required this.onSelectVerse,
    this.onCopyVerse,
    this.testamentFilter = BibleTestamentFilter.all,
    required this.onTestamentFilterChanged,
  });

  void _copyAllTranscript(BuildContext context) {
    if (transcriptHistory.isEmpty && currentInterim.isEmpty) return;
    final buffer = StringBuffer();
    for (final item in transcriptHistory) {
      buffer.writeln('[${item.time}] ${item.text}');
    }
    if (currentInterim.isNotEmpty) {
      buffer.writeln('[live] $currentInterim');
    }
    Clipboard.setData(ClipboardData(text: buffer.toString().trim()));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Transcript copied to clipboard',
          style: GoogleFonts.outfit(fontSize: 12),
        ),
        duration: const Duration(seconds: 2),
        backgroundColor: const Color(0xFF0F172A),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  void _copySingleItem(BuildContext context, TranscriptItem item) {
    Clipboard.setData(ClipboardData(text: item.text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Copied speech: "${item.text}"',
          style: GoogleFonts.outfit(fontSize: 12),
        ),
        duration: const Duration(seconds: 1),
        backgroundColor: const Color(0xFF0F172A),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final displaySync = DisplaySyncService.instance;
    final colors = context.colors;

    return Row(
      children: [
        // Live speech stream
        Expanded(
          flex: 6,
          child: RepaintBoundary(
            child: GlassMorphicCard(
              padding: const EdgeInsets.all(14),
              style: const GlassCardStyle(
                backgroundAlpha: 45,
                borderAlpha: 40,
                blurSigma: 12,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isListening ? Icons.radio : Icons.mic_none,
                            size: 16,
                            color: isListening
                                ? colors.roseDanger
                                : colors.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Live Speech Transcript',
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: colors.foreground,
                            ),
                          ),
                          if (transcriptHistory.isNotEmpty || currentInterim.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            GlassIconButton(
                              icon: Icons.copy_rounded,
                              tooltip: 'Copy all transcript',
                              size: 26,
                              iconSize: 13,
                              onPressed: () => _copyAllTranscript(context),
                            ),
                          ],
                        ],
                      ),
                      Row(
                        children: [
                          Text(
                            'Auto-push spoken verses',
                            style: GoogleFonts.outfit(
                              fontSize: 11,
                              color: colors.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Switch(
                            value: autoPush,
                            activeThumbColor: colors.primary,
                            onChanged: onAutoPushChanged,
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: transcriptHistory.isEmpty && currentInterim.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.mic,
                                  size: 36,
                                  color: colors.textMuted.withAlpha(80),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Click "AI Mic" in the header to start sermon listening',
                                  style: GoogleFonts.outfit(
                                    color: colors.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : SelectableRegion(
                            focusNode: FocusNode(),
                            selectionControls: materialTextSelectionControls,
                            child: ListView.builder(
                              controller: transcriptScrollController,
                              itemCount:
                                  transcriptHistory.length +
                                  (currentInterim.isNotEmpty ? 1 : 0),
                              itemBuilder: (ctx, idx) {
                                if (idx == transcriptHistory.length) {
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 3.0,
                                    ),
                                    child: Text(
                                      '● [live] $currentInterim',
                                      style: GoogleFonts.firaCode(
                                        color: colors.textGold,
                                        fontStyle: FontStyle.italic,
                                        fontSize: 12,
                                      ),
                                    ),
                                  );
                                }
                                final item = transcriptHistory[idx];
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 2.0,
                                  ),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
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
                                      const SizedBox(width: 4),
                                      InkWell(
                                        onTap: () => _copySingleItem(context, item),
                                        borderRadius: BorderRadius.circular(4),
                                        hoverColor: colors.primary.withAlpha(30),
                                        child: Padding(
                                          padding: const EdgeInsets.all(2.0),
                                          child: Icon(
                                            Icons.copy_rounded,
                                            size: 13,
                                            color: colors.textMuted.withAlpha(120),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),

        // Auto-detected Citations
        Expanded(
          flex: 4,
          child: RepaintBoundary(
            child: GlassMorphicCard(
              padding: const EdgeInsets.all(14),
              style: const GlassCardStyle(
                backgroundAlpha: 45,
                borderAlpha: 40,
                blurSigma: 12,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.auto_awesome,
                            size: 16,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Detected Citations (${detectedVerses.length})',
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: colors.foreground,
                            ),
                          ),
                        ],
                      ),
                      // Testament Filter (All / OT / NT)
                      GlassSegmentedControl<BibleTestamentFilter>(
                        selectedValue: testamentFilter,
                        onValueChanged: onTestamentFilterChanged,
                        children: const {
                          BibleTestamentFilter.all: Text('All'),
                          BibleTestamentFilter.ot: Text('OT'),
                          BibleTestamentFilter.nt: Text('NT'),
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: detectedVerses.isEmpty
                        ? Center(
                            child: Text(
                              'References spoken by preacher will appear here instantly',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.outfit(
                                color: colors.textMuted,
                                fontSize: 11,
                              ),
                            ),
                          )
                        : ListView.separated(
                            itemCount: detectedVerses.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (ctx, idx) {
                              final item = detectedVerses[idx];
                              final isLive =
                                  displaySync
                                      .state
                                      .activeScripture
                                      ?.reference ==
                                  item.reference;
                              return GlassMorphicCard(
                                isSelected: isLive,
                                padding: const EdgeInsets.all(10),
                                onTap: () {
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
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          item.reference,
                                          style: GoogleFonts.outfit(
                                            color: colors.primary,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                          ),
                                        ),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              item.time,
                                              style: GoogleFonts.firaCode(
                                                color: colors.textMuted,
                                                fontSize: 10,
                                              ),
                                            ),
                                            if (onCopyVerse != null) ...[
                                              const SizedBox(width: 6),
                                              InkWell(
                                                onTap: () {
                                                  onCopyVerse!(
                                                    VerseItem(
                                                      reference: item.reference,
                                                      book: item.reference.split(' ').first,
                                                      chapter: 1,
                                                      verse: 1,
                                                      text: item.text,
                                                    ),
                                                  );
                                                },
                                                borderRadius: BorderRadius.circular(4),
                                                hoverColor: colors.primary.withAlpha(30),
                                                child: Padding(
                                                  padding: const EdgeInsets.all(2.0),
                                                  child: Icon(
                                                    Icons.copy_rounded,
                                                    size: 13,
                                                    color: colors.textMuted.withAlpha(140),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      item.text,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.outfit(
                                        color: colors.textSecondary,
                                        fontSize: 11,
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
            ),
          ),
        ),
      ],
    );
  }
}
