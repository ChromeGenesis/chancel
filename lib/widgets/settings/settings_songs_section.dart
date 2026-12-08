import 'package:flutter/material.dart';

import '../../services/ccli_report_service.dart';
import '../../services/song_engine.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import '../songs/song_duplicates_modal.dart';
import 'settings_content.dart';

/// Library upkeep for the song workspace.
///
/// Duplicate review lives here rather than in the Song Lyrics toolbar because
/// it is a maintenance task on the library, not an action on any song.
class SettingsSongsSection extends StatelessWidget {
  /// Invoked after a merge so a caller with a live song view behind it can
  /// refresh. Null when there is nothing behind the dialog to refresh — the
  /// review screen re-scans itself either way.
  final VoidCallback? onLibraryChanged;

  const SettingsSongsSection({super.key, this.onLibraryChanged});

  static String _count(int value) => value.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (match) => '${match[1]},',
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final songCount = SongEngine.instance.songs.length;
    final customCount = SongEngine.instance.customSongs.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(
          title: 'Library',
          description:
              'Everything available in the Song Lyrics workspace, including '
              'songs added by enabled extensions.',
          child: Row(
            children: [
              SettingsStat(
                value: _count(songCount),
                label: 'songs in catalogue',
              ),
              const SizedBox(width: 48),
              SettingsStat(value: _count(customCount), label: 'added by hand'),
            ],
          ),
        ),
        const SizedBox(height: 30),
        SettingsGroup(
          title: 'CCLI reporting',
          description:
              'Chancel records every song fired live. Export the tally to '
              'submit your church’s CCLI usage report, or keep a copy for '
              'your own records.',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final format in CcliReportFormat.values)
                SizedBox(
                  height: 38,
                  child: GlassButton(
                    label: 'Export ${format.name.toUpperCase()}',
                    fontSize: 13,
                    icon: Icon(
                      Icons.file_download_outlined,
                      size: 15,
                      color: colors.textPrimary,
                    ),
                    onPressed: () async {
                      final file = await CcliReportService.instance.export(
                        format,
                      );
                      if (file == null || !context.mounted) return;
                      GlassSnackbar.show(
                        context,
                        type: SnackType.success,
                        title: 'CCLI report exported',
                        message: file.path,
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 30),
        SettingsGroup(
          title: 'Duplicate review',
          description:
              'Hand-typed songs accumulate copies over time. A library that '
              'lists one hymn three times is a coin flip at service time over '
              'which card to fire. Reviewing groups them and keeps one.',
          child: Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              height: 38,
              child: GlassButton(
                label: 'Review duplicate songs',
                fontSize: 13,
                icon: Icon(
                  Icons.filter_none,
                  size: 15,
                  color: colors.textPrimary,
                ),
                onPressed: () => SongDuplicatesModal.show(
                  context,
                  onMerged: onLibraryChanged,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
