import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/media_engine.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'media_grid_query.dart';

/// Corner star for a media card. Favourites are how an operator pins the
/// handful of files a service actually uses, so it lives on the card face
/// rather than in a context menu.
class MediaFavouriteStar extends StatelessWidget {
  final String path;
  final double size;

  const MediaFavouriteStar({super.key, required this.path, this.size = 24});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final engine = MediaEngine.instance;
    final isFavourite = engine.isFavourite(path);

    return Tooltip(
      message: isFavourite ? 'Remove from favourites' : 'Mark as favourite',
      child: GestureDetector(
        // The tap must not also fire the card's "show this live" handler.
        onTap: () => engine.toggleFavourite(path),
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.black.withAlpha(150),
            shape: BoxShape.circle,
          ),
          child: Icon(
            isFavourite
                ? Icons.star_rounded
                : Icons.star_border_rounded,
            size: size * 0.6,
            color: isFavourite ? colors.goldPrimary : Colors.white70,
          ),
        ),
      ),
    );
  }
}

/// Opens the tag editor for one library file.
Future<void> showMediaTagsModal(BuildContext context, String path) {
  return showDialog(
    context: context,
    barrierColor: Colors.black.withAlpha(180),
    builder: (_) => _MediaTagsDialog(path: path),
  );
}

class _MediaTagsDialog extends StatefulWidget {
  final String path;

  const _MediaTagsDialog({required this.path});

  @override
  State<_MediaTagsDialog> createState() => _MediaTagsDialogState();
}

class _MediaTagsDialogState extends State<_MediaTagsDialog> {
  late final TextEditingController _controller;
  final MediaEngine _engine = MediaEngine.instance;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: _engine.tagsFor(widget.path).join(', '),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    _engine.setTags(widget.path, _controller.text.split(','));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final suggestions = _engine.allTags;
    final current = normalizeMediaTags(_controller.text.split(','));

    return GlassModalShell(
      width: 460,
      maxHeight: 560,
      icon: Icon(Icons.sell_outlined, color: colors.goldPrimary, size: 20),
      title: 'Tags',
      subtitle: mediaFileName(widget.path),
      actions: [
        GlassButton(label: 'Cancel', onPressed: () => Navigator.of(context).pop()),
        const SizedBox(width: 8),
        GlassButton(
          label: 'Save Tags',
          isPrimary: true,
          icon: const Icon(Icons.check, size: 14),
          onPressed: _save,
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GlassInput(
            controller: _controller,
            placeholder: 'e.g. baptism, easter, youth',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Text(
            'Comma-separated. Tags filter the library and travel with the file '
            'through relinks.',
            style: OutfitStyle.get(fontSize: 11, color: colors.textSecondary),
          ),
          if (suggestions.isNotEmpty) ...[
            const SizedBox(height: 16),
            const SectionLabel('EXISTING TAGS'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final tag in suggestions)
                  GlassChip(
                    label: tag,
                    isSelected: current.contains(tag),
                    onTap: () {
                      final next = List<String>.from(current);
                      if (!next.remove(tag)) next.add(tag);
                      _controller.text = next.join(', ');
                      setState(() {});
                    },
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// What a card shows in place of its thumbnail when the file is gone: the
/// filename, and the two honest ways out — point the entry at where the file
/// moved to, or drop the entry.
class MediaMissingFileOverlay extends StatelessWidget {
  final String path;
  final String mediaType;

  const MediaMissingFileOverlay({
    super.key,
    required this.path,
    required this.mediaType,
  });

  Future<void> _relink(BuildContext context) async {
    final isPhoto = mediaType == 'photo';
    final file = await openFile(
      acceptedTypeGroups: [
        XTypeGroup(
          label: isPhoto ? 'Images' : 'Videos',
          extensions: isPhoto
              ? ['png', 'jpg', 'jpeg', 'webp', 'bmp']
              : ['mp4', 'mov', 'avi', 'mkv', 'webm', 'wmv'],
        ),
      ],
    );
    if (file == null) return;
    await MediaEngine.instance.relink(
      oldPath: path,
      newPath: file.path,
      mediaType: mediaType,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.scaffoldBackground.withAlpha(context.isDark ? 200 : 235),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: colors.roseDanger.withAlpha(140)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.link_off_rounded, size: 13, color: colors.roseDanger),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'File missing',
                  style: OutfitStyle.get(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: colors.roseDanger,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            mediaFileName(path),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: OutfitStyle.get(fontSize: 10, color: colors.textSecondary),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              GlassButton(
                label: 'Relink…',
                fontSize: 10.5,
                isPrimary: true,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                onPressed: () => _relink(context),
              ),
              const SizedBox(width: 6),
              GlassButton(
                label: 'Remove',
                fontSize: 10.5,
                isDanger: true,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                onPressed: () =>
                    MediaEngine.instance.forgetMissing(path),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
