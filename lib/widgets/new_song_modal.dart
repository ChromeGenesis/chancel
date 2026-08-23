import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/models.dart';
import '../services/song_engine.dart';
import '../services/theme_service.dart';
import 'glass_widgets.dart';

class NewSongModal extends StatefulWidget {
  final SongItem? existingSong;
  final VoidCallback onSongAdded;

  const NewSongModal({
    super.key,
    this.existingSong,
    required this.onSongAdded,
  });

  static Future<void> show(
    BuildContext context, {
    SongItem? existingSong,
    required VoidCallback onSongAdded,
  }) {
    return showDialog(
      context: context,
      barrierColor: Colors.black.withAlpha(180),
      builder: (ctx) => NewSongModal(
        existingSong: existingSong,
        onSongAdded: onSongAdded,
      ),
    );
  }

  @override
  State<NewSongModal> createState() => _NewSongModalState();
}

class _NewSongModalState extends State<NewSongModal> {
  late final TextEditingController _titleController;
  late final TextEditingController _artistController;
  late final TextEditingController _lyricsController;
  final FocusNode _lyricsFocusNode = FocusNode();
  late String _selectedKey;

  final List<String> _musicalKeys = [
    'C',
    'Db',
    'D',
    'Eb',
    'E',
    'F',
    'F#',
    'G',
    'Ab',
    'A',
    'Bb',
    'B',
  ];

  @override
  void initState() {
    super.initState();
    final song = widget.existingSong;
    _titleController = TextEditingController(text: song?.title ?? '');
    _artistController = TextEditingController(text: song?.artist ?? '');
    _selectedKey = song?.key ?? 'C';

    String initialLyrics = '';
    if (song != null) {
      final buffer = StringBuffer();
      for (int i = 0; i < song.sections.length; i++) {
        final sec = song.sections[i];
        buffer.writeln('[${sec.name}]');
        for (final line in sec.lines) {
          buffer.writeln(line);
        }
        if (i < song.sections.length - 1) {
          buffer.writeln();
        }
      }
      initialLyrics = buffer.toString();
    }

    _lyricsController = TextEditingController(text: initialLyrics);
    _lyricsController.addListener(_onLyricsChanged);
  }

  void _onLyricsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _lyricsController.removeListener(_onLyricsChanged);
    _titleController.dispose();
    _artistController.dispose();
    _lyricsController.dispose();
    _lyricsFocusNode.dispose();
    super.dispose();
  }

  List<SongSection> get _parsedSections {
    final text = _lyricsController.text.trim();
    if (text.isEmpty) return [];
    return SongEngine.parseLyricsToSections(text);
  }

  int get _bilingualLineCount {
    int count = 0;
    for (final sec in _parsedSections) {
      for (final line in sec.lines) {
        if (ParsedLyricLine.parse(line).hasTranslation) {
          count++;
        }
      }
    }
    return count;
  }

  void _insertTranslation() {
    final text = _lyricsController.text;
    final selection = _lyricsController.selection;

    if (selection.isValid && selection.start >= 0 && selection.end > selection.start) {
      // User selected some text: wrap it in parentheses as translation
      final selectedText = text.substring(selection.start, selection.end);
      final wrapped = '($selectedText)';
      final newText = text.replaceRange(selection.start, selection.end, wrapped);
      _lyricsController.value = TextEditingValue(
        text: newText,
        selection: TextSelection(
          baseOffset: selection.start + 1,
          extentOffset: selection.start + 1 + selectedText.length,
        ),
      );
    } else {
      // Insert (Translation) at current cursor or end of line
      const insertStr = ' (Translation)';
      final insertPos = selection.isValid && selection.start >= 0 ? selection.start : text.length;
      final newText = text.replaceRange(insertPos, insertPos, insertStr);
      _lyricsController.value = TextEditingValue(
        text: newText,
        selection: TextSelection(
          baseOffset: insertPos + 2,
          extentOffset: insertPos + insertStr.length - 1, // Highlights "Translation" so user types immediately
        ),
      );
    }
    _lyricsFocusNode.requestFocus();
  }

  void _insertTag(String tag) {
    final text = _lyricsController.text;
    final selection = _lyricsController.selection;
    final tagText = text.isEmpty || text.endsWith('\n')
        ? '$tag\n'
        : '\n\n$tag\n';

    if (selection.isValid && selection.start >= 0) {
      final newText = text.replaceRange(
        selection.start,
        selection.end,
        tagText,
      );
      final newCursorPos = selection.start + tagText.length;
      _lyricsController.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: newCursorPos),
      );
    } else {
      final newText = text + tagText;
      _lyricsController.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: newText.length),
      );
    }
    _lyricsFocusNode.requestFocus();
  }

  void _handleSave() {
    final title = _titleController.text.trim();
    final artist = _artistController.text.trim().isEmpty
        ? 'Worship Leader'
        : _artistController.text.trim();
    final lyrics = _lyricsController.text.trim();

    if (title.isEmpty || lyrics.isEmpty) {
      GlassSnackbar.show(
        context,
        type: SnackType.error,
        title: 'Missing details',
        message: 'Please provide both a song title and lyrics',
      );
      return;
    }

    if (widget.existingSong != null) {
      SongEngine.instance.updateCustomSong(
        id: widget.existingSong!.id,
        title: title,
        artist: artist,
        lyrics: lyrics,
        key: _selectedKey,
      );
    } else {
      SongEngine.instance.addSong(
        title: title,
        artist: artist,
        lyrics: lyrics,
        key: _selectedKey,
      );
    }

    widget.onSongAdded();
    GlassSnackbar.show(
      context,
      type: SnackType.success,
      title: widget.existingSong != null ? 'Song Updated' : 'Song Added',
      message: '"$title" saved with ${_parsedSections.length} slides.',
    );
    Navigator.of(context).pop();
  }

  Widget _buildQuickTagChip({
    required BuildContext context,
    required String label,
    required String tag,
    Color? color,
  }) {
    final colors = context.colors;
    final isDark = context.isDark;
    final tagColor = color ?? colors.primary;

    return HoverBuilder(
      builder: (context, isHovered) {
        return GestureDetector(
          onTap: () => _insertTag(tag),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: isHovered
                  ? tagColor.withAlpha(isDark ? 50 : 60)
                  : tagColor.withAlpha(isDark ? 20 : 30),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: isHovered
                    ? tagColor
                    : tagColor.withAlpha(isDark ? 70 : 50),
                width: 1.0,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add, size: 11, color: tagColor),
                const SizedBox(width: 3),
                Text(
                  label,
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: tagColor,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final sections = _parsedSections;
    final slideCount = sections.where((s) => s.lines.isNotEmpty).length;
    final isEditing = widget.existingSong != null;

    return GlassModalShell(
      width: 980,
      maxHeight: 780,
      icon: Icon(
        isEditing ? Icons.edit_note : Icons.music_note,
        color: colors.goldPrimary,
        size: 20,
      ),
      title: isEditing ? 'Edit Song / Hymn' : 'Add New Song / Hymn',
      subtitle: isEditing
          ? 'Modify song details and lyrics with real-time multi-slide preview'
          : 'Compose or paste lyrics with real-time multi-slide preview',
      actions: [
        // Slide count pill in footer
        if (slideCount > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: colors.primary.withAlpha(isDark ? 30 : 40),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.primary.withAlpha(70)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.slideshow_rounded, size: 14, color: colors.primary),
                const SizedBox(width: 6),
                Text(
                  '$slideCount ${slideCount == 1 ? 'Slide' : 'Slides'} Generated',
                  style: GoogleFonts.outfit(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: colors.primary,
                  ),
                ),
              ],
            ),
          ),
        const Spacer(),
        GlassButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 8),
        GlassButton(
          label: isEditing ? 'Save Changes' : 'Save & Broadcast',
          isPrimary: true,
          icon: const Icon(Icons.check, size: 14),
          onPressed: _handleSave,
        ),
      ],
      body: SizedBox(
        height: 560,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── LEFT COLUMN: Metadata & Lyrics Editor ─────────────────────────
            Expanded(
              flex: 6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Combined Metadata Row: Title + Key + Artist
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 5,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SectionLabel(
                              'Song Title',
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0,
                              isUppercase: false,
                            ),
                            const SizedBox(height: 4),
                            TextField(
                              controller: _titleController,
                              autofocus: true,
                              style: OutfitStyle.get(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: colors.textPrimary,
                              ),
                              decoration: glassInputDecoration(
                                context: context,
                                hintText: 'e.g. Eze Abata, Way Maker',
                                hintStyle: OutfitStyle.get(
                                  color: colors.textSecondary.withAlpha(140),
                                  fontSize: 12,
                                ),
                                prefixIcon: Icon(
                                  Icons.title,
                                  size: 15,
                                  color: colors.goldPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SectionLabel(
                              'Key',
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0,
                              isUppercase: false,
                            ),
                            const SizedBox(height: 4),
                            GlassSelect<String>(
                              value: _selectedKey,
                              items: _musicalKeys
                                  .map(
                                    (k) =>
                                        GlassSelectItem(value: k, label: k),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _selectedKey = v);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 4,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SectionLabel(
                              'Artist / Author',
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0,
                              isUppercase: false,
                            ),
                            const SizedBox(height: 4),
                            TextField(
                              controller: _artistController,
                              style: OutfitStyle.get(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: colors.textPrimary,
                              ),
                              decoration: glassInputDecoration(
                                context: context,
                                hintText: 'e.g. Chinyere Udoma',
                                hintStyle: OutfitStyle.get(
                                  color: colors.textSecondary.withAlpha(140),
                                  fontSize: 12,
                                ),
                                prefixIcon: Icon(
                                  Icons.person_outline,
                                  size: 15,
                                  color: colors.goldPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Quick Section Tags Toolbar
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const SectionLabel(
                        'Lyrics & Stanzas',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                        isUppercase: false,
                      ),
                      Text(
                        'Blank lines auto-split slides',
                        style: GoogleFonts.outfit(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: colors.goldPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // Quick-Insert Tag Chips Bar
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _buildQuickTagChip(
                        context: context,
                        label: 'Verse',
                        tag: '[Verse]',
                        color: colors.primary,
                      ),
                      _buildQuickTagChip(
                        context: context,
                        label: 'Chorus',
                        tag: '[Chorus]',
                        color: colors.goldPrimary,
                      ),
                      _buildQuickTagChip(
                        context: context,
                        label: 'Bridge',
                        tag: '[Bridge]',
                        color: colors.emeraldLive,
                      ),
                      _buildQuickTagChip(
                        context: context,
                        label: 'Pre-Chorus',
                        tag: '[Pre-Chorus]',
                        color: Colors.cyanAccent,
                      ),
                      _buildQuickTagChip(
                        context: context,
                        label: 'Tag',
                        tag: '[Tag]',
                        color: Colors.amberAccent,
                      ),
                      _buildQuickTagChip(
                        context: context,
                        label: 'Outro',
                        tag: '[Outro]',
                        color: colors.roseDanger,
                      ),
                      HoverBuilder(
                        builder: (context, isHovered) {
                          return GestureDetector(
                            onTap: _insertTranslation,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: isHovered
                                    ? colors.goldPrimary.withAlpha(
                                        isDark ? 65 : 75,
                                      )
                                    : colors.goldPrimary.withAlpha(
                                        isDark ? 35 : 45,
                                      ),
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(
                                  color: isHovered
                                      ? colors.goldPrimary
                                      : colors.goldPrimary.withAlpha(
                                          isDark ? 140 : 120,
                                        ),
                                  width: 1.0,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.translate,
                                    size: 12,
                                    color: colors.goldPrimary,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '+ Translation (...)',
                                    style: GoogleFonts.outfit(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: colors.goldPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Persistent Translation Helper & Status Banner
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceVariant.withAlpha(
                        isDark ? 150 : 200,
                      ),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _bilingualLineCount > 0
                            ? colors.goldPrimary.withAlpha(160)
                            : colors.border.withAlpha(isDark ? 80 : 60),
                        width: 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _bilingualLineCount > 0
                              ? Icons.auto_awesome
                              : Icons.translate,
                          size: 14,
                          color: colors.goldPrimary,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            _bilingualLineCount > 0
                                ? '$_bilingualLineCount bilingual subtext line${_bilingualLineCount == 1 ? '' : 's'} detected • interlinear preview active'
                                : 'Add English translations in (brackets) or click "+ Translation" to show subtext.',
                            style: OutfitStyle.get(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _bilingualLineCount > 0
                                  ? colors.goldPrimary
                                  : colors.textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Lyrics Textarea (Expanded to horizontally bottom-align with preview card)
                  Expanded(
                    child: TextField(
                      controller: _lyricsController,
                      focusNode: _lyricsFocusNode,
                      maxLines: null,
                      expands: true,
                      textAlignVertical: TextAlignVertical.top,
                      style: OutfitStyle.get(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                        height: 1.45,
                      ),
                      decoration: glassInputDecoration(
                        context: context,
                        contentPadding: const EdgeInsets.all(14),
                        hintText:
                            'Paste or type lyrics here...\n\n• Blank lines will automatically split stanzas into separate slides.\n• Add translations in brackets like "Obata obie okwu m (When God arrives...)" or with slashes "// ..."\n\nExample:\n[Chorus]\nObata obie okwu m (When God arrives, prayers are answered)\nObata obu wa agha (When God arrives, He fights my battles)\n\n[Verse 1]\nWay Maker, Miracle Worker\nPromise Keeper, Light in the darkness\nMy God, that is who You are',
                        hintStyle: OutfitStyle.get(
                          color: colors.textSecondary.withAlpha(160),
                          fontSize: 12.5,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),

            // Vertical Divider
            Container(width: 1, color: colors.divider),
            const SizedBox(width: 16),

            // ── RIGHT COLUMN: Live Slide Deck Preview ─────────────────────────
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.visibility_outlined,
                            size: 14,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 6),
                          const SectionLabel(
                            'Live Slide Preview',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0,
                            isUppercase: false,
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_bilingualLineCount > 0) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colors.goldPrimary.withAlpha(isDark ? 35 : 45),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: colors.goldPrimary.withAlpha(90),
                                  width: 0.8,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.translate, size: 9, color: colors.goldPrimary),
                                  const SizedBox(width: 3),
                                  Text(
                                    'BILINGUAL',
                                    style: GoogleFonts.outfit(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                      color: colors.goldPrimary,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceVariant,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _titleController.text.trim().isEmpty
                                  ? 'Key of $_selectedKey'
                                  : '${_titleController.text.trim()} • Key of $_selectedKey',
                              style: OutfitStyle.get(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: colors.primary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Slide Cards Container
                  Expanded(
                    child:
                        sections.isEmpty ||
                            sections.every((s) => s.lines.isEmpty)
                        ? Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: colors.surface.withAlpha(isDark ? 50 : 80),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: colors.border.withAlpha(
                                  isDark ? 30 : 20,
                                ),
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.auto_awesome,
                                  size: 28,
                                  color: colors.goldPrimary.withAlpha(140),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Real-Time Slide Breakdown',
                                  style: OutfitStyle.get(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'As you type or paste lyrics on the left, presentation slides will automatically chunk and render here.',
                                  textAlign: TextAlign.center,
                                  style: OutfitStyle.get(
                                    fontSize: 11.5,
                                    color: colors.textSecondary,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            itemCount: sections.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (ctx, idx) {
                              final section = sections[idx];
                              if (section.lines.isEmpty) {
                                return const SizedBox.shrink();
                              }

                              final isChorus = section.name
                                  .toLowerCase()
                                  .contains('chorus');
                              final isBridge = section.name
                                  .toLowerCase()
                                  .contains('bridge');

                              final accent = isChorus
                                  ? colors.goldPrimary
                                  : isBridge
                                  ? colors.emeraldLive
                                  : colors.primary;

                              return Container(
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  color: colors.surface.withAlpha(
                                    isDark ? 90 : 130,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: accent.withAlpha(isDark ? 80 : 60),
                                    width: 1.0,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: accent.withAlpha(
                                              isDark ? 45 : 55,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: Text(
                                            section.name.toUpperCase(),
                                            style: OutfitStyle.get(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              color: accent,
                                              letterSpacing: 0.4,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          'Slide ${idx + 1} of ${sections.length}',
                                          style: GoogleFonts.firaCode(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w700,
                                            color: colors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                     const SizedBox(height: 5),
                                     ...section.lines.map((line) {
                                       final parsed = ParsedLyricLine.parse(line);
                                       return Padding(
                                         padding: const EdgeInsets.symmetric(vertical: 1.5),
                                         child: Column(
                                           crossAxisAlignment: CrossAxisAlignment.start,
                                           children: [
                                             Text(
                                               parsed.hasTranslation ? parsed.primary : line,
                                               style: OutfitStyle.get(
                                                 fontSize: 12,
                                                 fontWeight: FontWeight.w700,
                                                 color: colors.textPrimary,
                                                 height: 1.3,
                                               ),
                                             ),
                                             if (parsed.hasTranslation)
                                               Padding(
                                                 padding: const EdgeInsets.only(top: 1.5),
                                                 child: Text(
                                                   parsed.translation!,
                                                   style: OutfitStyle.get(
                                                     fontSize: 10.5,
                                                     fontWeight: FontWeight.w600,
                                                     color: colors.goldPrimary,
                                                     fontStyle: FontStyle.italic,
                                                   ),
                                                 ),
                                               ),
                                           ],
                                         ),
                                       );
                                     }),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
