import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/song_engine.dart';
import '../services/theme_service.dart';
import 'glass_widgets.dart';

class NewSongModal extends StatefulWidget {
  final VoidCallback onSongAdded;

  const NewSongModal({super.key, required this.onSongAdded});

  static Future<void> show(
    BuildContext context, {
    required VoidCallback onSongAdded,
  }) {
    return showDialog(
      context: context,
      barrierColor: Colors.black.withAlpha(180),
      builder: (ctx) => NewSongModal(onSongAdded: onSongAdded),
    );
  }

  @override
  State<NewSongModal> createState() => _NewSongModalState();
}

class _NewSongModalState extends State<NewSongModal> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _artistController = TextEditingController();
  final TextEditingController _lyricsController = TextEditingController();
  String _selectedKey = 'C';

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
  void dispose() {
    _titleController.dispose();
    _artistController.dispose();
    _lyricsController.dispose();
    super.dispose();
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
        message: 'Please provide song title and lyrics',
      );
      return;
    }

    SongEngine.instance.addSong(
      title: title,
      artist: artist,
      lyrics: lyrics,
      key: _selectedKey,
    );

    widget.onSongAdded();
    GlassSnackbar.show(
      context,
      type: SnackType.success,
      title: 'Song Added',
      message: '"$title" added to your worship library.',
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return GlassModalShell(
      width: 580,
      maxHeight: 700,
      icon: Icon(Icons.music_note, color: colors.goldPrimary, size: 20),
      title: 'Add New Song / Hymn',
      subtitle: 'Create a multi-slide worship presentation',
      actions: [
        GlassButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 8),
        GlassButton(
          label: 'Save & Broadcast',
          isPrimary: true,
          icon: const Icon(Icons.check, size: 14),
          onPressed: _handleSave,
        ),
      ],
      body: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title & Key Row
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionLabel(
                        'Song Title',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0,
                        isUppercase: false,
                      ),
                      const SizedBox(height: 4),
                      TextField(
                        controller: _titleController,
                        autofocus: true,
                        style: GoogleFonts.outfit(
                          fontSize: 13,
                          color: colors.textPrimary,
                        ),
                        decoration: glassInputDecoration(
                          context: context,
                          hintText: 'e.g. Way Maker, Great Are You Lord',
                          prefixIcon: Icon(
                            Icons.title,
                            size: 16,
                            color: colors.goldPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 1,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionLabel(
                        'Key',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0,
                        isUppercase: false,
                      ),
                      const SizedBox(height: 4),
                      GlassSelect<String>(
                        value: _selectedKey,
                        items: _musicalKeys
                            .map((k) => GlassSelectItem(value: k, label: k))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _selectedKey = v);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Artist / Author
            const SectionLabel(
              'Artist / Author',
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0,
              isUppercase: false,
            ),
            const SizedBox(height: 4),
            TextField(
              controller: _artistController,
              style: GoogleFonts.outfit(
                fontSize: 13,
                color: colors.textPrimary,
              ),
              decoration: glassInputDecoration(
                context: context,
                hintText: 'e.g. Sinach, Hillsong Worship, Traditional',
                prefixIcon: Icon(
                  Icons.person_outline,
                  size: 16,
                  color: colors.goldPrimary,
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Lyrics
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const SectionLabel(
                  'Lyrics (Separate slides with blank lines)',
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0,
                  isUppercase: false,
                ),
                Text(
                  'Use [Verse 1], [Chorus] for tags',
                  style: GoogleFonts.outfit(
                    fontSize: 10,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            TextField(
              controller: _lyricsController,
              maxLines: 8,
              style: GoogleFonts.outfit(
                fontSize: 12,
                color: colors.textPrimary,
                height: 1.4,
              ),
              decoration: glassInputDecoration(
                context: context,
                hintText:
                    '[Verse 1]\nYou are here, moving in our midst\nI worship You, I worship You\n\n[Chorus]\nWay Maker, Miracle Worker\nPromise Keeper, Light in the darkness\nMy God, that is who You are',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
