import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../services/deepgram_live_service.dart';
import '../../../services/display_sync.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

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
