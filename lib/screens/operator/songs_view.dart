import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/models.dart';
import '../../services/display_sync.dart';
import '../../services/song_engine.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass_widgets.dart';
import '../../widgets/new_song_modal.dart';

class SongsView extends StatefulWidget {
  final SongItem? selectedSong;
  final ValueChanged<SongItem> onSelectSong;
  final VoidCallback onSongAdded;

  const SongsView({
    super.key,
    required this.selectedSong,
    required this.onSelectSong,
    required this.onSongAdded,
  });

  @override
  State<SongsView> createState() => _SongsViewState();
}

class _SongsViewState extends State<SongsView> {
  final TextEditingController _searchController = TextEditingController();
  final SongEngine _songEngine = SongEngine.instance;

  String _selectedFilter = 'all'; // 'all' | 'custom'
  List<SongItem> _filteredSongs = [];

  @override
  void initState() {
    super.initState();
    if (!_songEngine.isLoaded) {
      _songEngine.loadSongsAsync().then((_) {
        if (mounted) {
          _filterSongs();
          if (widget.selectedSong == null && _songEngine.songs.isNotEmpty) {
            widget.onSelectSong(_songEngine.songs.first);
          }
        }
      });
    } else {
      _filterSongs();
    }
  }

  void _filterSongs() {
    final query = _searchController.text.trim();
    setState(() {
      _filteredSongs = _songEngine.searchSongs(query, filter: _selectedFilter);
    });
  }

  void _confirmDeleteSong(SongItem song) {
    showDialog(
      context: context,
      builder: (ctx) => GlassModalShell(
        width: 420,
        maxHeight: 240,
        icon: Icon(Icons.delete_outline, color: ctx.colors.roseDanger, size: 20),
        title: 'Delete Custom Song',
        subtitle: 'Are you sure you want to remove "${song.title}"?',
        actions: [
          GlassButton(
            label: 'Cancel',
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          const SizedBox(width: 8),
          GlassButton(
            label: 'Delete Song',
            isPrimary: true,
            icon: const Icon(Icons.delete_forever, size: 14),
            onPressed: () {
              Navigator.of(ctx).pop();
              _songEngine.deleteCustomSong(song.id);
              final displaySync = DisplaySyncService.instance;
              if (displaySync.state.activeSongSlide?.songId == song.id) {
                displaySync.toggleLive(false);
              }
              _filterSongs();
              if (widget.selectedSong?.id == song.id) {
                if (_filteredSongs.isNotEmpty) {
                  widget.onSelectSong(_filteredSongs.first);
                } else if (_songEngine.songs.isNotEmpty) {
                  widget.onSelectSong(_songEngine.songs.first);
                }
              }
              GlassSnackbar.show(
                context,
                type: SnackType.info,
                title: 'Song Deleted',
                message: '"${song.title}" was removed.',
              );
            },
          ),
        ],
        body: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: Text(
            'This will permanently delete this song from your custom library. Bundled default hymns remain untouched.',
            style: GoogleFonts.outfit(
              fontSize: 12,
              color: ctx.colors.textSecondary,
              height: 1.4,
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final displaySync = DisplaySyncService.instance;
    final colors = context.colors;

    return Row(
      children: [
        // Song Library
        Expanded(
          flex: 4,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: DebouncedSearchField(
                      controller: _searchController,
                      hintText: 'Search songs & hymns...',
                      onDebouncedChanged: (_) => _filterSongs(),
                      debounceMs: 100,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(width: 8),
                  GlassIconButton(
                    icon: Icons.add,
                    tooltip: 'Add Custom Song',
                    onPressed: () {
                      NewSongModal.show(
                        context,
                        onSongAdded: () {
                          widget.onSongAdded();
                          _filterSongs();
                        },
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Filter Tabs (All vs Custom)
              Row(
                children: [
                  GlassChip(
                    label: 'All Songs (${_songEngine.songs.length})',
                    isSelected: _selectedFilter == 'all',
                    onTap: () {
                      setState(() => _selectedFilter = 'all');
                      _filterSongs();
                    },
                  ),
                  const SizedBox(width: 6),
                  GlassChip(
                    label: 'Custom (${_songEngine.customSongs.length})',
                    icon: const Icon(Icons.star, size: 12),
                    isSelected: _selectedFilter == 'custom',
                    onTap: () {
                      setState(() => _selectedFilter = 'custom');
                      _filterSongs();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Optimized Smooth Scrolling Song List
              Expanded(
                child: _filteredSongs.isEmpty
                    ? Center(
                        child: Text(
                          _selectedFilter == 'custom'
                              ? 'No custom songs added yet'
                              : 'No songs found',
                          style: GoogleFonts.outfit(
                            color: colors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _filteredSongs.length,
                        itemExtent: 54.0,
                        physics: const BouncingScrollPhysics(),
                        itemBuilder: (ctx, idx) {
                          final song = _filteredSongs[idx];
                          final isCustom = _songEngine.isCustomSong(song.id);
                          return SongListTile(
                            song: song,
                            isSelected: widget.selectedSong?.id == song.id,
                            isCustom: isCustom,
                            onTap: () => widget.onSelectSong(song),
                            onDelete: isCustom
                                ? () => _confirmDeleteSong(song)
                                : null,
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),

        // Song Sections Clicker
        Expanded(
          flex: 6,
          child: widget.selectedSong == null
              ? Center(
                  child: Text(
                    'Select a song from library',
                    style: GoogleFonts.outfit(color: colors.textMuted),
                  ),
                )
              : GlassMorphicCard(
                  padding: const EdgeInsets.all(14),
                  style: const GlassCardStyle(
                    backgroundAlpha: 45,
                    borderAlpha: 40,
                    blurSigma: 0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.selectedSong!.title,
                                style: GoogleFonts.outfit(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: colors.foreground,
                                ),
                              ),
                              Text(
                                '${widget.selectedSong!.artist} • Key of ${widget.selectedSong!.key}',
                                style: GoogleFonts.outfit(
                                  fontSize: 11,
                                  color: colors.primary,
                                ),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_songEngine.isCustomSong(widget.selectedSong!.id)) ...[
                                GlassIconButton(
                                  icon: Icons.delete_outline,
                                  tooltip: 'Delete this song',
                                  iconColor: colors.roseDanger,
                                  onPressed: () => _confirmDeleteSong(widget.selectedSong!),
                                ),
                                const SizedBox(width: 8),
                              ],
                              Text(
                                'Click any slide to project live',
                                style: GoogleFonts.outfit(
                                  fontSize: 10,
                                  color: colors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: ListView.separated(
                          itemCount: widget.selectedSong!.sections.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (ctx, idx) {
                            final section = widget.selectedSong!.sections[idx];
                            final isLive =
                                displaySync.state.contentType ==
                                    ContentType.song &&
                                displaySync.state.activeSongSlide?.songId ==
                                    widget.selectedSong!.id &&
                                displaySync.state.activeSongSlide?.slideIndex ==
                                    idx;

                            return GlassMorphicCard(
                              isSelected: isLive,
                              padding: const EdgeInsets.all(12),
                              onTap: () {
                                displaySync.setLiveSongSlide(
                                  LiveSongSlidePayload(
                                    songId: widget.selectedSong!.id,
                                    songTitle: widget.selectedSong!.title,
                                    songArtist: widget.selectedSong!.artist,
                                    sectionName: section.name,
                                    lines: section.lines,
                                    slideIndex: idx,
                                    totalSlides:
                                        widget.selectedSong!.sections.length,
                                  ),
                                );
                              },
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    section.name.toUpperCase(),
                                    style: GoogleFonts.outfit(
                                      color: colors.primary,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  ...section.lines.map((l) {
                                    final parsed = ParsedLyricLine.parse(l);
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 2.0),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            parsed.hasTranslation ? parsed.primary : l,
                                            style: GoogleFonts.outfit(
                                              color: colors.foreground,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          if (parsed.hasTranslation)
                                            Padding(
                                              padding: const EdgeInsets.only(top: 1.5),
                                              child: Text(
                                                parsed.translation!,
                                                style: GoogleFonts.outfit(
                                                  color: colors.goldPrimary.withAlpha(220),
                                                  fontSize: 10.5,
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
        ),
      ],
    );
  }
}
