import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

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
  State<SongsView> createState() => SongsViewState();
}

class SongsViewState extends State<SongsView> {
  final TextEditingController _searchController = TextEditingController();
  final SongEngine _songEngine = SongEngine.instance;
  final ScrollController _listController = ScrollController();
  final Map<int, GlobalKey> _tileKeys = {};

  // Precomputed lyric-match rows per search batch (#27): each visible tile
  // reads its match from here instead of walking every section/line per
  // rebuild on the UI thread.
  final Map<String, LyricMatchResult?> _lyricMatches = {};

  // Narrow sync listener (#26): the view only renders the live song slide,
  // so it rebuilds when that signature changes — not on every 4 Hz
  // DisplaySyncService notification (video progress, transport, etc.).
  late final _SongLiveSelector _songLiveSelector = _SongLiveSelector(
    DisplaySyncService.instance,
  );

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
            final activeSongId =
                DisplaySyncService.instance.state.activeSongSlide?.songId;
            final liveSong = activeSongId != null
                ? _songEngine.getSongById(activeSongId)
                : null;
            final toSelect =
                (liveSong != null &&
                    _songEngine.songs.any((s) => s.id == liveSong.id))
                ? liveSong
                : _songEngine.songs.first;
            widget.onSelectSong(toSelect);
          }
        }
      });
    } else {
      if (widget.selectedSong == null && _filteredSongs.isNotEmpty) {
        final activeSongId =
            DisplaySyncService.instance.state.activeSongSlide?.songId;
        final liveSong = activeSongId != null
            ? _songEngine.getSongById(activeSongId)
            : null;
        final toSelect =
            (liveSong != null && _filteredSongs.any((s) => s.id == liveSong.id))
            ? liveSong
            : _filteredSongs.first;
        widget.onSelectSong(toSelect);
      }
    }
  }

  /// Moves the highlighted song tile by [delta] (keyboard arrow navigation),
  /// keeping the newly selected tile scrolled into view.
  void moveSelection(int delta) {
    if (_filteredSongs.isEmpty) return;
    final currentIndex = _filteredSongs.indexWhere(
      (s) => s.id == widget.selectedSong?.id,
    );
    final nextIndex = currentIndex == -1
        ? 0
        : (currentIndex + delta).clamp(0, _filteredSongs.length - 1);
    if (nextIndex == currentIndex) return;
    widget.onSelectSong(_filteredSongs[nextIndex]);
    _ensureTileVisible(nextIndex);
  }

  void _ensureTileVisible(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_listController.hasClients) return;
      final tileContext = _tileKeys[index]?.currentContext;
      if (tileContext == null) {
        // Tile not built (far outside viewport) — jump proportionally.
        final position = _listController.position;
        final target =
            (index / _filteredSongs.length) * position.maxScrollExtent;
        _listController.animateTo(
          target.clamp(0.0, position.maxScrollExtent),
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOutCubic,
        );
        return;
      }
      // Minimal-scroll reveal: only move when the tile is clipped.
      final tileBox = tileContext.findRenderObject();
      final viewport = RenderAbstractViewport.of(tileBox);
      if (tileBox is! RenderBox) return;
      final offsetTop = viewport.getOffsetToReveal(tileBox, 0).offset;
      final offsetBottom = viewport.getOffsetToReveal(tileBox, 1.0).offset;
      final current = _listController.offset;
      final extent = _listController.position.viewportDimension;
      double target = current;
      if (offsetTop < current) {
        target = offsetTop;
      } else if (offsetBottom > current + extent) {
        target = offsetBottom;
      }
      if ((target - current).abs() < 0.5) return;
      _listController.animateTo(
        target.clamp(0.0, _listController.position.maxScrollExtent),
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _filterSongs() {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      setState(() {
        _tileKeys.clear();
        _lyricMatches.clear();
        _filteredSongs = _selectedFilter == 'custom'
            ? List.from(_songEngine.customSongs)
            : List.from(_songEngine.songs);
      });
      return;
    }

    final seq = ++_filterSeq;
    _songEngine.searchSongsAsync(query, filter: _selectedFilter).then((
      results,
    ) {
      if (mounted && seq == _filterSeq) {
        setState(() {
          _tileKeys.clear();
          _filteredSongs = results;
          _lyricMatches.clear();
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
        icon: Icon(
          Icons.delete_outline,
          color: ctx.colors.roseDanger,
          size: 20,
        ),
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

  void _projectSongLive(SongItem song) {
    widget.onSelectSong(song);
    if (song.sections.isEmpty) return;

    final searchQuery = _searchController.text.trim();
    final lyricMatch = searchQuery.isNotEmpty
        ? SongSearchRanker.findBestLyricMatch(song, searchQuery)
        : null;
    final targetIndex =
        (lyricMatch != null && lyricMatch.sectionIndex < song.sections.length)
        ? lyricMatch.sectionIndex
        : 0;
    final targetSection = song.sections[targetIndex];

    DisplaySyncService.instance.setLiveSongSlide(
      LiveSongSlidePayload(
        songId: song.id,
        songTitle: song.title,
        songArtist: song.artist,
        sectionName: targetSection.name,
        lines: targetSection.lines,
        slideIndex: targetIndex,
        totalSlides: song.sections.length,
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _listController.dispose();
    _songLiveSelector.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final displaySync = DisplaySyncService.instance;
    final colors = context.colors;
    // (#80) Build the custom-song lookup once per rebuild instead of running
    // a linear scan for every visible tile.
    final customSongIds = _songEngine.customSongs.map((s) => s.id).toSet();

    return ListenableBuilder(
      listenable: _songLiveSelector,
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
                            if (_filteredSongs.isEmpty) return;
                            final selected = widget.selectedSong;
                            final song =
                                (selected != null &&
                                    _filteredSongs.any(
                                      (s) => s.id == selected.id,
                                    ))
                                ? selected
                                : _filteredSongs.first;
                            _projectSongLive(song);
                          },
                          debounceMs: 100,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(width: 8),
                      GlassIconButton(
                        icon: Icons.add,
                        tooltip: 'Add Custom Song',
                        size: 34,
                        iconSize: 18,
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
                  // (#80) Lookup built once per rebuild below — not per tile.
                  Expanded(
                    child: _filteredSongs.isEmpty
                        ? _buildSongListEmptyState(colors)
                        : ListView.builder(
                            itemCount: _filteredSongs.length,
                            controller: _listController,
                            physics: const BouncingScrollPhysics(),
                            itemBuilder: (ctx, idx) {
                              final song = _filteredSongs[idx];
                              final isCustom =
                                  song.id.startsWith('song-custom-') ||
                                  customSongIds.contains(song.id);
                              return SongListTile(
                                key: _tileKeys.putIfAbsent(
                                  idx,
                                  () => GlobalKey(),
                                ),
                                song: song,
                                isSelected: widget.selectedSong?.id == song.id,
                                searchQuery: _searchController.text,
                                lyricMatch: _lyricMatches.putIfAbsent(
                                  song.id,
                                  () => SongSearchRanker.findBestLyricMatch(
                                    song,
                                    _searchController.text.trim(),
                                  ),
                                ),
                                onTap: () => widget.onSelectSong(song),
                                onDoubleTap: () => _projectSongLive(song),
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
                                        fontSize: 16,
                                        color: colors.foreground,
                                        letterSpacing: -0.2,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 3),
                                    Row(
                                      children: [
                                        Tooltip(
                                          message:
                                              '${widget.selectedSong!.sections.length} ${widget.selectedSong!.sections.length == 1 ? "Section" : "Sections"}',
                                          child: InfoPill(
                                            label:
                                                '${widget.selectedSong!.sections.length}',
                                            color: colors.primary,
                                            icon: Icons.layers_outlined,
                                            fontSize: 10,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            '${widget.selectedSong!.artist} • Key of ${widget.selectedSong!.key}',
                                            style: OutfitStyle.get(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                              color: colors.textSecondary,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              if (_songEngine.isCustomSong(
                                widget.selectedSong!.id,
                              )) ...[
                                const SizedBox(width: 8),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    GlassIconButton(
                                      icon: Icons.edit_outlined,
                                      tooltip: 'Edit this song',
                                      iconColor: colors.goldPrimary,
                                      size: 34,
                                      iconSize: 16,
                                      onPressed: () => _openEditSongModal(
                                        widget.selectedSong!,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    GlassIconButton(
                                      icon: Icons.delete_outline,
                                      tooltip: 'Delete this song',
                                      iconColor: colors.roseDanger,
                                      size: 34,
                                      iconSize: 16,
                                      onPressed: () => _confirmDeleteSong(
                                        widget.selectedSong!,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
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
                                final isLive =
                                    displaySync.state.contentType ==
                                        ContentType.song &&
                                    displaySync.state.activeSongSlide?.songId ==
                                        widget.selectedSong!.id &&
                                    displaySync
                                            .state
                                            .activeSongSlide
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
                                            .selectedSong!
                                            .sections
                                            .length,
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
                                          fontSize: 12,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      ...section.lines.map((l) {
                                        final parsed = ParsedLyricLine.parse(l);
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 2.5,
                                          ),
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
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                  height: 1.35,
                                                ),
                                              ),
                                              if (parsed.hasTranslation)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        top: 2.0,
                                                      ),
                                                  child: Text(
                                                    parsed.translation!,
                                                    style: OutfitStyle.get(
                                                      color: colors.primary
                                                          .withAlpha(220),
                                                      fontSize: 11.5,
                                                      fontStyle:
                                                          FontStyle.italic,
                                                      height: 1.3,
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

/// ChangeNotifier that forwards only the DisplaySyncService notifications
/// that change what SongsView renders — the live content type or the active
/// song slide (songId / slideIndex). Everything else (video progress ticks,
/// transport flags, theme payloads) is swallowed.
class _SongLiveSelector extends ChangeNotifier {
  final DisplaySyncService _sync;
  String _signature = '';

  _SongLiveSelector(this._sync) {
    _sync.addListener(_onSyncChanged);
  }

  void _onSyncChanged() {
    final state = _sync.state;
    final slide = state.activeSongSlide;
    final signature =
        '${state.contentType.name}|${state.isLive}|${slide?.songId}|${slide?.slideIndex}';
    if (signature != _signature) {
      _signature = signature;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _sync.removeListener(_onSyncChanged);
    super.dispose();
  }
}
