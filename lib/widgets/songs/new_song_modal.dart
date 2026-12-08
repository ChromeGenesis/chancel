import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/extension_service.dart';
import '../../services/song_engine.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'song_metadata_form.dart';
import 'song_lyrics_editor_pane.dart';
import 'song_slide_preview_grid.dart';

class NewSongModal extends StatefulWidget {
  final SongItem? existingSong;
  final VoidCallback onSongAdded;

  const NewSongModal({super.key, this.existingSong, required this.onSongAdded});

  static Future<void> show(
    BuildContext context, {
    SongItem? existingSong,
    required VoidCallback onSongAdded,
  }) {
    return showDialog(
      context: context,
      barrierColor: Colors.black.withAlpha(180),
      builder: (ctx) =>
          NewSongModal(existingSong: existingSong, onSongAdded: onSongAdded),
    );
  }

  @override
  State<NewSongModal> createState() => _NewSongModalState();
}

class _NewSongModalState extends State<NewSongModal> {
  late final TextEditingController _titleController;
  late final TextEditingController _artistController;
  late final TextEditingController _ccliController;
  late final TextEditingController _lyricsController;
  final FocusNode _lyricsFocusNode = FocusNode();
  late String _selectedKey;

  @override
  void initState() {
    super.initState();
    final song = widget.existingSong;
    _titleController = TextEditingController(text: song?.title ?? '');
    _artistController = TextEditingController(text: song?.artist ?? '');
    _ccliController = TextEditingController(text: song?.ccli ?? '');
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
    _recomputeParsed();
  }

  // Lyrics are parsed once per change (debounced ~120 ms) and cached here —
  // previously the getter re-ran parseLyricsToSections up to 3× per keystroke
  // and every paste of a long hymn stalled the editor.
  List<SongSection> _parsedSections = const [];
  int _bilingualLineCount = 0;
  Timer? _parseDebounce;

  void _onLyricsChanged() {
    _parseDebounce?.cancel();
    _parseDebounce = Timer(const Duration(milliseconds: 120), _recomputeParsed);
  }

  void _recomputeParsed() {
    if (!mounted) return;
    final text = _lyricsController.text.trim();
    final sections = text.isEmpty
        ? const <SongSection>[]
        : SongEngine.parseLyricsToSections(text);
    var bilingual = 0;
    for (final sec in sections) {
      for (final line in sec.lines) {
        if (ParsedLyricLine.parse(line).hasTranslation) {
          bilingual++;
        }
      }
    }
    setState(() {
      _parsedSections = sections;
      _bilingualLineCount = bilingual;
    });
  }

  @override
  void dispose() {
    _parseDebounce?.cancel();
    _lyricsController.removeListener(_onLyricsChanged);
    _titleController.dispose();
    _artistController.dispose();
    _ccliController.dispose();
    _lyricsController.dispose();
    _lyricsFocusNode.dispose();
    super.dispose();
  }

  void _insertTranslation() {
    final text = _lyricsController.text;
    final selection = _lyricsController.selection;

    if (selection.isValid &&
        selection.start >= 0 &&
        selection.end > selection.start) {
      final selectedText = text.substring(selection.start, selection.end);
      final wrapped = '($selectedText)';
      final newText = text.replaceRange(
        selection.start,
        selection.end,
        wrapped,
      );
      _lyricsController.value = TextEditingValue(
        text: newText,
        selection: TextSelection(
          baseOffset: selection.start + 1,
          extentOffset: selection.start + 1 + selectedText.length,
        ),
      );
    } else {
      const insertStr = ' (Translation)';
      final insertPos = selection.isValid && selection.start >= 0
          ? selection.start
          : text.length;
      final newText = text.replaceRange(insertPos, insertPos, insertStr);
      _lyricsController.value = TextEditingValue(
        text: newText,
        selection: TextSelection(
          baseOffset: insertPos + 2,
          extentOffset: insertPos + insertStr.length - 1,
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

  Future<void> _fetchLyrics() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      GlassSnackbar.show(
        context,
        type: SnackType.error,
        title: 'Title needed',
        message: 'Add a song title before fetching lyrics.',
      );
      return;
    }
    final text = await ExtensionService.instance.lyricsFor(
      title,
      _artistController.text.trim(),
    );
    if (!mounted) return;
    if (text == null || text.trim().isEmpty) {
      GlassSnackbar.show(
        context,
        type: SnackType.error,
        title: 'No lyrics found',
        message: 'No enabled lyrics extension returned text for this song.',
      );
      return;
    }
    _lyricsController.text = text.trim();
    GlassSnackbar.show(
      context,
      type: SnackType.success,
      title: 'Lyrics loaded',
      message: 'Review them, then save the song.',
    );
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
        ccli: _ccliController.text.trim(),
      );
    } else {
      SongEngine.instance.addSong(
        title: title,
        artist: artist,
        lyrics: lyrics,
        key: _selectedKey,
        ccli: _ccliController.text.trim(),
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

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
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
        if (slideCount > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: colors.primary.withAlpha(context.isDark ? 30 : 40),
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
                  style: OutfitStyle.get(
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
                  SongMetadataForm(
                    titleController: _titleController,
                    artistController: _artistController,
                    ccliController: _ccliController,
                    selectedKey: _selectedKey,
                    onKeyChanged: (v) => setState(() => _selectedKey = v),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: SongLyricsEditorPane(
                      lyricsController: _lyricsController,
                      lyricsFocusNode: _lyricsFocusNode,
                      bilingualLineCount: _bilingualLineCount,
                      onInsertTranslation: _insertTranslation,
                      onInsertTag: _insertTag,
                      onFetchLyrics: _fetchLyrics,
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
              child: SongSlidePreviewGrid(
                sections: sections,
                title: _titleController.text.trim(),
                selectedKey: _selectedKey,
                bilingualLineCount: _bilingualLineCount,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
