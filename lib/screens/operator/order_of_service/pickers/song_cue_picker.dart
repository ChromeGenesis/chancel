import 'package:flutter/material.dart';

import '../../../../models/models.dart';
import '../../../../services/song_engine.dart';
import '../../../../services/theme_service.dart';
import '../../../../widgets/glass_widgets.dart';

class SongCuePicker extends StatefulWidget {
  final String? selectedSongId;
  final ValueChanged<SongItem> onSongSelected;

  const SongCuePicker({
    super.key,
    required this.selectedSongId,
    required this.onSongSelected,
  });

  @override
  State<SongCuePicker> createState() => _SongCuePickerState();
}

class _SongCuePickerState extends State<SongCuePicker> {
  final TextEditingController _searchController = TextEditingController();
  final SongEngine _songEngine = SongEngine.instance;
  List<SongItem> _searchedSongs = [];

  @override
  void initState() {
    super.initState();
    _searchedSongs = _songEngine.songs;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchDebounced(String query) {
    setState(() {
      _searchedSongs = _songEngine.searchSongs(query.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      children: [
        DebouncedSearchField(
          controller: _searchController,
          hintText:
              'Search songs library (${_songEngine.songs.length} hymns & songs)...',
          onDebouncedChanged: _onSearchDebounced,
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _searchedSongs.isEmpty
              ? Center(
                  child: Text(
                    'No songs matched query',
                    style: OutfitStyle.get(
                      fontSize: 12,
                      color: colors.textSecondary,
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: _searchedSongs.length,
                  itemBuilder: (ctx, idx) {
                    final song = _searchedSongs[idx];
                    final isChosen = widget.selectedSongId == song.id;
                    return SongListTile(
                      song: song,
                      isSelected: isChosen,
                      isCustom: _songEngine.isCustomSong(song.id),
                      onTap: () => widget.onSongSelected(song),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

