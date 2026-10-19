import 'package:flutter/material.dart';

import '../../services/song_engine.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import '../songs/song_duplicates_modal.dart';

/// Library upkeep for the song workspace.
///
/// Duplicate review lives here rather than in the Song Lyrics toolbar because
/// it is a maintenance task on the library, not an action on any song: sitting
/// between the search box and "Add Custom Song" it read as one more per-song
/// control, and it pushed the browse filters along. It is also reachable from
/// the Song Lyrics workspace itself (Ctrl+D), so moving it costs the operator
/// nothing during a service.
class SettingsSongsSection extends StatelessWidget {
  /// Invoked after a merge so a caller with a live song view behind it can
  /// refresh. Null when there is nothing behind the dialog to refresh — the
  /// review screen re-scans itself either way.
  final VoidCallback? onLibraryChanged;

  const SettingsSongsSection({super.key, this.onLibraryChanged});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final songCount = SongEngine.instance.songs.length;
    final customCount = SongEngine.instance.customSongs.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel(
          'Song Library',
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
          isUppercase: false,
        ),
        const SizedBox(height: 4),
        Text(
          '$songCount songs · $customCount added by hand',
          style: OutfitStyle.get(fontSize: 10.5, color: colors.textSecondary),
        ),
        const SizedBox(height: 14),
        GlassButton(
          label: 'Review duplicate songs',
          icon: const Icon(Icons.filter_none, size: 14),
          onPressed: () => SongDuplicatesModal.show(
            context,
            onMerged: onLibraryChanged,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Hand-typed songs accumulate copies over time, and a library that '
          'lists one hymn three times is a coin flip at service time over '
          'which card to fire. Reviewing groups them and keeps one.',
          style: OutfitStyle.get(fontSize: 10.5, color: colors.textSecondary),
        ),
      ],
    );
  }
}