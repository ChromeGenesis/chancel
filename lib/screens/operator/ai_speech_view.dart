import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/models.dart';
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
  });

  @override
  Widget build(BuildContext context) {
    final displaySync = DisplaySyncService.instance;
    final isDark = context.isDark;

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
                                ? const Color(0xFFEF4444)
                                : Colors.amber,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Live Speech Transcript',
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Text(
                            'Auto-push spoken verses',
                            style: GoogleFonts.outfit(
                              fontSize: 11,
                              color: isDark
                                  ? Colors.white60
                                  : const Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Switch(
                            value: autoPush,
                            activeThumbColor: const Color(0xFFF59E0B),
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
                                  color: isDark
                                      ? Colors.white24
                                      : Colors.black26,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Click "AI Mic" in the header to start sermon listening',
                                  style: GoogleFonts.outfit(
                                    color: isDark
                                        ? Colors.white54
                                        : const Color(0xFF64748B),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.builder(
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
                                      color: const Color(0xFFFBBF24),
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
                                child: RichText(
                                  text: TextSpan(
                                    children: [
                                      TextSpan(
                                        text: '[${item.time}] ',
                                        style: GoogleFonts.firaCode(
                                          color: isDark
                                              ? Colors.white38
                                              : const Color(0xFF94A3B8),
                                          fontSize: 11,
                                        ),
                                      ),
                                      TextSpan(
                                        text: item.text,
                                        style: GoogleFonts.outfit(
                                          color: isDark
                                              ? Colors.white70
                                              : const Color(0xFF334155),
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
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
                          const Icon(
                            Icons.auto_awesome,
                            size: 16,
                            color: Color(0xFFF59E0B),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Detected Citations (${detectedVerses.length})',
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                        ],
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
                                color: isDark
                                    ? Colors.white38
                                    : const Color(0xFF94A3B8),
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
                                            color: const Color(0xFFF59E0B),
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                          ),
                                        ),
                                        Text(
                                          item.time,
                                          style: GoogleFonts.firaCode(
                                            color: isDark
                                                ? Colors.white38
                                                : const Color(0xFF94A3B8),
                                            fontSize: 10,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      item.text,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.outfit(
                                        color: isDark
                                            ? Colors.white70
                                            : const Color(0xFF334155),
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
