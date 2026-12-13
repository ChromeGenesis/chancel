import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../models/models.dart';
import '../../../services/bible_engine_interlinear.dart';
import '../../../services/deepgram_live_service.dart';
import '../../../services/display_sync.dart';
import '../../../services/theme_service.dart';
import '../../../widgets/glass_widgets.dart';

// ScriptureSheetShell lives in lib/widgets/shared/scripture_sheet_shell.dart
// and is exported via glass_widgets.dart.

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
      return ScriptureSheetShell(
        icon: Icons.radio,
        iconColor: colors.roseDanger,
        title: 'Live Session Transcript',
        actions: [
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
              Clipboard.setData(ClipboardData(text: buffer.toString().trim()));
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
          ),
        ],
        child: SelectableRegion(
          // No explicit focusNode: SelectableRegion owns and disposes its
          // default. Creating one per build leaked an unattached node each
          // time this sheet rebuilt.
          selectionControls: materialTextSelectionControls,
          child: history.isEmpty && interim.isEmpty
              ? Center(
                  child: Text(
                    'No speech captured yet.',
                    style: OutfitStyle.get(
                      color: colors.textMuted,
                      fontSize: 12,
                    ),
                  ),
                )
              : ListView.builder(
                  // builder (not children:) so a long session doesn't
                  // materialize every transcript row at open time (#72).
                  itemCount:
                      history.length + (interim.trim().isNotEmpty ? 1 : 0),
                  itemBuilder: (ctx, idx) {
                    if (idx == history.length) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Text(
                          '● [live] $interim',
                          style: FiraCodeStyle.get(
                            color: colors.textGold,
                            fontStyle: FontStyle.italic,
                            fontSize: 12,
                          ),
                        ),
                      );
                    }
                    final item = history[idx];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: RichText(
                        text: TextSpan(
                          children: [
                            TextSpan(
                              text: '[${item.time}] ',
                              style: FiraCodeStyle.get(
                                color: colors.textMuted,
                                fontSize: 11,
                              ),
                            ),
                            TextSpan(
                              text: item.text,
                              style: OutfitStyle.get(
                                color: colors.textSecondary,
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
      );
    },
  );
}

/// Bottom sheet displaying the full Strong's lexicon entry for a Hebrew or
/// Greek word. Shows original text, transliteration, pronunciation, KJV
/// renderings, scholarly definition, derivation, and the concordance list
/// of verses where the word appears.
void showStrongsSheet(
  BuildContext context,
  String strongsId, {
  ValueChanged<String>? onSelectReference,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final colors = ctx.colors;
      return FutureBuilder<StrongsEntry?>(
        future: BibleInterlinear.lookupStrongs(strongsId),
        builder: (ctx, snap) {
          final entry = snap.data;
          return ScriptureSheetShell(
            icon: Icons.book,
            iconColor: entry?.isHebrew == true
                ? const Color(0xFF4FC3F7) // blue for Hebrew
                : const Color(0xFFEF5350), // red for Greek
            title: entry != null
                ? '${entry.language} ${entry.id}'
                : 'Strong\'s $strongsId',
            child: snap.connectionState == ConnectionState.waiting
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : entry == null
                ? Center(
                    child: Text(
                      'No entry found for $strongsId',
                      style: OutfitStyle.get(
                        color: colors.textMuted,
                        fontSize: 13,
                      ),
                    ),
                  )
                : ListView(
                    children: [
                      // ── Original text (large) ──
                      Center(
                        child: Text(
                          entry.lemma,
                          style: NotoSansStyle.get(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: entry.isHebrew
                                ? const Color(0xFF4FC3F7)
                                : const Color(0xFFEF5350),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),

                      // ── Transliteration + pronunciation ──
                      _StrongsInfoRow(
                        label: 'Transliteration',
                        value: entry.transliteration.isNotEmpty
                            ? entry.transliteration
                            : '—',
                      ),
                      if (entry.pronunciation != null &&
                          entry.pronunciation!.isNotEmpty)
                        _StrongsInfoRow(
                          label: 'Pronunciation',
                          value: entry.pronunciation!,
                        ),

                      const SizedBox(height: 12),
                      Divider(color: colors.borderSubtle, height: 1),
                      const SizedBox(height: 12),

                      // ── KJV renderings ──
                      if (entry.kjvDef.isNotEmpty) ...[
                        Text(
                          'KJV Renderings',
                          style: OutfitStyle.get(
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                            color: colors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: colors.surfaceVariant.withAlpha(30),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: colors.borderSubtle.withAlpha(60),
                            ),
                          ),
                          child: Text(
                            entry.kjvDef,
                            style: OutfitStyle.get(
                              fontSize: 12,
                              color: colors.textPrimary,
                              height: 1.4,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],

                      // ── Definition ──
                      if (entry.strongsDef.isNotEmpty) ...[
                        Text(
                          'Definition',
                          style: OutfitStyle.get(
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                            color: colors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          entry.strongsDef,
                          style: OutfitStyle.get(
                            fontSize: 12,
                            color: colors.foreground,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],

                      // ── Derivation ──
                      if (entry.derivation.isNotEmpty) ...[
                        Text(
                          'Derivation',
                          style: OutfitStyle.get(
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                            color: colors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          entry.derivation,
                          style: OutfitStyle.get(
                            fontSize: 12,
                            color: colors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ],

                      // ── Concordance (lazy — doesn't block the lexicon) ──
                      const SizedBox(height: 14),
                      Divider(color: colors.borderSubtle, height: 1),
                      const SizedBox(height: 12),
                      _StrongsConcordanceSection(
                        strongsId: strongsId,
                        onSelectReference: (reference) {
                          Navigator.of(ctx).pop();
                          onSelectReference?.call(reference);
                        },
                      ),
                    ],
                  ),
          );
        },
      );
    },
  );
}

/// Lazy "Appears in N verses" concordance for the Strong's sheet. The count
/// and first references arrive after the lexicon content renders; tapping a
/// reference closes the sheet and selects that verse.
class _StrongsConcordanceSection extends StatelessWidget {
  final String strongsId;
  final ValueChanged<String> onSelectReference;

  const _StrongsConcordanceSection({
    required this.strongsId,
    required this.onSelectReference,
  });

  static const int _previewCount = 20;

  Future<({int total, List<String> refs})> _load() async {
    final total = await BibleInterlinear.countVersesByStrongs(strongsId);
    final refs = await BibleInterlinear.searchByStrongs(
      strongsId,
      limit: _previewCount,
    );
    return (total: total, refs: refs);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return FutureBuilder<({int total, List<String> refs})>(
      future: _load(),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Center(
              child: SizedBox(
                height: 14,
                width: 14,
                child: CircularProgressIndicator(strokeWidth: 1.5),
              ),
            ),
          );
        }
        final data = snap.data;
        if (data == null || data.total == 0) {
          return Text(
            'Appears in no verses',
            style: OutfitStyle.get(color: colors.textMuted, fontSize: 11),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Appears in ${data.total} verse${data.total == 1 ? '' : 's'}',
              style: OutfitStyle.get(
                fontWeight: FontWeight.bold,
                fontSize: 11,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final ref in data.refs)
                  GestureDetector(
                    onTap: () => onSelectReference(ref),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: colors.primary.withAlpha(35),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: colors.primary.withAlpha(80),
                          ),
                        ),
                        child: Text(
                          ref,
                          style: OutfitStyle.get(
                            color: colors.primary,
                            fontWeight: FontWeight.w600,
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Small label + value row used in the Strong's sheet.
class _StrongsInfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _StrongsInfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label: ',
            style: OutfitStyle.get(
              fontWeight: FontWeight.w600,
              fontSize: 11,
              color: colors.textSecondary,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: OutfitStyle.get(fontSize: 11, color: colors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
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
      return ScriptureSheetShell(
        icon: Icons.auto_awesome,
        iconColor: colors.primary,
        title: 'Spoken References (${verses.length})',
        child: ListView.separated(
          itemCount: verses.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (ctx, idx) {
            final item = verses[idx];
            final isLive =
                DisplaySyncService.instance.state.activeScripture?.reference ==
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
                      border: Border.all(color: colors.primary.withAlpha(90)),
                    ),
                    child: Text(
                      item.reference,
                      style: OutfitStyle.get(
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
                      style: OutfitStyle.get(
                        fontSize: 11,
                        color: colors.textSecondary,
                        height: 1.3,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    item.time,
                    style: FiraCodeStyle.get(
                      fontSize: 10,
                      color: colors.textMuted,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
    },
  );
}
