import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/display_sync.dart';
import '../../services/song_engine.dart';
import '../../services/song_search_ranker.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass_widgets.dart';
import '../../widgets/new_song_modal.dart';

class SongsView extends StatefulWidget {
  final SongItem? selectedSong;
  final ValueChanged<SongItem> onSelectSong;
  final VoidCallback onSongAdded;
  final FocusNode? searchFocusNode;

  const SongsView({
    super.key,
    required this.selectedSong,
    required this.onSelectSong,
    required this.onSongAdded,
    this.searchFocusNode,
  });

  @override
  State<SongsView> createState() => _SongsViewState();
}

class _SongsViewState extends State<SongsView> {
  final TextEditingController _searchController = TextEditingController();
  final SongEngine _songEngine = SongEngine.instance;

  String _selectedFilter = 'all'; // 'all' | 'custom'
  List<SongItem> _filteredSongs = [];
  int _filterSeq = 0;

  @override
  void initState() {
    super.initState();
    _filteredSongs = _selectedFilter == 'custom'
        ? List.from(_songEngine.customSongs)
        : List.from(_songEngine.songs);

    if (!_songEngine.isLoaded) {
      _songEngine.loadSongsAsync().then((_) {
        if (mounted) {
          _filterSongs();
          if (widget.selectedSong == null && _songEngine.songs.isNotEmpty) {
            final activeSlide = DisplaySyncService.instance.state.activeSongSlide;
            final activeSongId = activeSlide is LiveSongSlidePayload
                ? activeSlide.songId
                : (activeSlide is Map ? activeSlide['songId'] as String? : null);
            final liveSong = activeSongId != null ? _songEngine.getSongById(activeSongId) : null;
            final toSelect = (liveSong != null && _songEngine.songs.any((s) => s.id == liveSong.id))
                ? liveSong
                : _songEngine.songs.first;
            widget.onSelectSong(toSelect);
          }
        }
      });
    } else {
      if (widget.selectedSong == null && _filteredSongs.isNotEmpty) {
        final activeSlide = DisplaySyncService.instance.state.activeSongSlide;
        final activeSongId = activeSlide is LiveSongSlidePayload
            ? activeSlide.songId
            : (activeSlide is Map ? activeSlide['songId'] as String? : null);
        final liveSong = activeSongId != null ? _songEngine.getSongById(activeSongId) : null;
        final toSelect = (liveSong != null && _filteredSongs.any((s) => s.id == liveSong.id))
            ? liveSong
            : _filteredSongs.first;
        widget.onSelectSong(toSelect);
      }
    }
  }

  void _filterSongs() {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      setState(() {
        _filteredSongs = _selectedFilter == 'custom'
            ? List.from(_songEngine.customSongs)
            : List.from(_songEngine.songs);
      });
      return;
    }

    final seq = ++_filterSeq;
    _songEngine.searchSongsAsync(
      query,
      filter: _selectedFilter,
    ).then((results) {
      if (mounted && seq == _filterSeq) {
        setState(() {
          _filteredSongs = results;
        });
        if (results.isNotEmpty &&
            (widget.selectedSong == null ||
                !results.any((s) => s.id == widget.selectedSong?.id))) {
          widget.onSelectSong(results.first);
        }
      }
    });
  }

  Widget _buildSongListEmptyState(RhemaColors colors) {
    final query = _searchController.text.trim();
    final isCustomTab = _selectedFilter == 'custom';

    if (query.isNotEmpty) {
      return MediaEmptyState(
        icon: Icons.search_off_rounded,
        title: isCustomTab ? 'No Custom Songs Found' : 'No Songs Found',
        subtitle: 'No matches for "$query"',
      );
    }

    if (isCustomTab) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MediaEmptyState(
            icon: Icons.star_border_rounded,
            title: 'No Custom Songs',
            subtitle: 'Add your own hymns, lyrics, and choruses',
          ),
          const SizedBox(height: 12),
          GlassButton(
            label: 'Add First Song',
            icon: const Icon(Icons.add, size: 14),
            fontSize: 11.5,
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
      );
    }

    return const MediaEmptyState(
      icon: Icons.music_off_outlined,
      title: 'No Songs in Library',
      subtitle: 'The hymn database is currently empty',
    );
  }

  void _openEditSongModal(SongItem song) {
    NewSongModal.show(
      context,
      existingSong: song,
      onSongAdded: () {
        widget.onSongAdded();
        _filterSongs();
        final updated = _songEngine.getSongById(song.id);
        if (updated != null) {
          widget.onSelectSong(updated);
        }
      },
    );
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
            style: OutfitStyle.get(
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
    final searchQuery = _searchController.text.trim();

    return ListenableBuilder(
      listenable: displaySync,
      builder: (context, _) {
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
                          focusNode: widget.searchFocusNode,
                          hintText: 'Search songs & hymns...',
                          onDebouncedChanged: (_) => _filterSongs(),
                          onSubmitted: () {
                            if (_filteredSongs.isNotEmpty) {
                              // Always target the top matching song from search
                              final songToPush = _filteredSongs.first;
                              widget.onSelectSong(songToPush);
                              if (songToPush.sections.isNotEmpty) {
                                final lyricMatch = searchQuery.isNotEmpty
                                    ? SongSearchRanker.findBestLyricMatch(
                                        songToPush,
                                        searchQuery,
                                      )
                                    : null;
                                final targetIndex = (lyricMatch != null &&
                                        lyricMatch.sectionIndex <
                                            songToPush.sections.length)
                                    ? lyricMatch.sectionIndex
                                    : 0;
                                final targetSection =
                                    songToPush.sections[targetIndex];

                                DisplaySyncService.instance.setLiveSongSlide(
                                  LiveSongSlidePayload(
                                    songId: songToPush.id,
                                    songTitle: songToPush.title,
                                    songArtist: songToPush.artist,
                                    sectionName: targetSection.name,
                                    lines: targetSection.lines,
                                    slideIndex: targetIndex,
                                    totalSlides: songToPush.sections.length,
                                  ),
                                );
                              }
                            }
                          },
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
                        ? _buildSongListEmptyState(colors)
                        : ListView.builder(
                            itemCount: _filteredSongs.length,
                            physics: const BouncingScrollPhysics(),
                            itemBuilder: (ctx, idx) {
                              final song = _filteredSongs[idx];
                              final isCustom = _songEngine.isCustomSong(song.id);
                              return SongListTile(
                                song: song,
                                isSelected: widget.selectedSong?.id == song.id,
                                searchQuery: _searchController.text,
                                onTap: () => widget.onSelectSong(song),
                                onEdit: isCustom
                                    ? () => _openEditSongModal(song)
                                    : null,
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
                  ? const Center(
                      child: MediaEmptyState(
                        icon: Icons.library_music_outlined,
                        title: 'No Song Selected',
                        subtitle:
                            'Select a song from library to view and project slides',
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
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      widget.selectedSong!.title,
                                      style: OutfitStyle.get(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                        color: colors.foreground,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      '${widget.selectedSong!.artist} • Key of ${widget.selectedSong!.key}',
                                      style: OutfitStyle.get(
                                        fontSize: 11,
                                        color: colors.primary,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_songEngine.isCustomSong(
                                      widget.selectedSong!.id)) ...[
                                    GlassIconButton(
                                      icon: Icons.edit_outlined,
                                      tooltip: 'Edit this song',
                                      iconColor: colors.goldPrimary,
                                      onPressed: () => _openEditSongModal(
                                          widget.selectedSong!),
                                    ),
                                    const SizedBox(width: 6),
                                    GlassIconButton(
                                      icon: Icons.delete_outline,
                                      tooltip: 'Delete this song',
                                      iconColor: colors.roseDanger,
                                      onPressed: () => _confirmDeleteSong(
                                          widget.selectedSong!),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  Text(
                                    'Click any slide to project live',
                                    style: OutfitStyle.get(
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
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (ctx, idx) {
                                final section =
                                    widget.selectedSong!.sections[idx];
                                final isLive = displaySync.state.contentType ==
                                        ContentType.song &&
                                    displaySync.state.activeSongSlide?.songId ==
                                        widget.selectedSong!.id &&
                                    displaySync.state.activeSongSlide
                                            ?.slideIndex ==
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
                                        totalSlides: widget
                                            .selectedSong!.sections.length,
                                      ),
                                    );
                                  },
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        section.name.toUpperCase(),
                                        style: OutfitStyle.get(
                                          color: colors.primary,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 11,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      ...section.lines.map((l) {
                                        final parsed =
                                            ParsedLyricLine.parse(l);
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(
                                              vertical: 2.0),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                parsed.hasTranslation
                                                    ? parsed.primary
                                                    : l,
                                                style: OutfitStyle.get(
                                                  color: colors.foreground,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              if (parsed.hasTranslation)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                          top: 1.5),
                                                  child: Text(
                                                    parsed.translation!,
                                                    style: OutfitStyle.get(
                                                      color: colors.primary
                                                          .withAlpha(220),
                                                      fontSize: 10.5,
                                                      fontStyle:
                                                          FontStyle.italic,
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
      },
    );
  }
}
