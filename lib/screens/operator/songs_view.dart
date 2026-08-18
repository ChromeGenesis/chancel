import 'dart:async';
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

  List<SongItem> _filteredSongs = [];
  Timer? _debounceTimer;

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
      _filteredSongs = List.from(_songEngine.songs);
    }
  }

  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 100), () {
      if (mounted) _filterSongs();
    });
  }

  void _filterSongs() {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) {
      setState(() {
        _filteredSongs = List.from(_songEngine.songs);
      });
      return;
    }

    setState(() {
      _filteredSongs = _songEngine.songs
          .where(
            (s) =>
                s.title.toLowerCase().contains(query) ||
                s.artist.toLowerCase().contains(query),
          )
          .toList();
    });
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final displaySync = DisplaySyncService.instance;
    final colors = context.colors;
    final isDark = context.isDark;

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
                    child: TextField(
                      controller: _searchController,
                      onChanged: _onSearchChanged,
                      style: GoogleFonts.outfit(
                        fontSize: 12,
                        color: colors.foreground,
                      ),
                      decoration: glassInputDecoration(
                        context: context,
                        hintText: 'Search songs & hymns...',
                        prefixIcon: Icon(
                          Icons.search,
                          size: 16,
                          color: colors.primary,
                        ),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close, size: 14),
                                color: colors.textMuted,
                                splashRadius: 14,
                                onPressed: () {
                                  _searchController.clear();
                                  _filterSongs();
                                },
                              )
                            : null,
                      ),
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
              const SizedBox(height: 10),

              // Optimized Smooth Scrolling Song List
              Expanded(
                child: ListView.builder(
                  itemCount: _filteredSongs.length,
                  itemExtent: 54.0,
                  physics: const BouncingScrollPhysics(),
                  itemBuilder: (ctx, idx) {
                    final song = _filteredSongs[idx];
                    final isSelected = widget.selectedSong?.id == song.id;

                    final bg = isSelected
                        ? (isDark
                              ? colors.goldPrimary.withAlpha(40)
                              : colors.goldPrimary.withAlpha(25))
                        : (isDark
                              ? colors.surface.withAlpha(30)
                              : Colors.white.withAlpha(190));

                    final border = isSelected
                        ? colors.goldPrimary
                        : (isDark
                              ? Colors.white.withAlpha(20)
                              : Colors.black.withAlpha(15));

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => widget.onSelectSong(song),
                          child: Ink(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: border,
                                width: isSelected ? 1.4 : 1.0,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        song.title,
                                        style: GoogleFonts.outfit(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                          color: isSelected
                                              ? colors.goldPrimary
                                              : colors.foreground,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        song.artist,
                                        style: GoogleFonts.outfit(
                                          fontSize: 10,
                                          color: colors.textMuted,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.surfaceVariant,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '${song.sections.length} Slides',
                                    style: GoogleFonts.outfit(
                                      color: colors.primary,
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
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
                          Text(
                            'Click any slide to project live',
                            style: GoogleFonts.outfit(
                              fontSize: 10,
                              color: colors.textMuted,
                            ),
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
                                  ...section.lines.map(
                                    (l) => Text(
                                      l,
                                      style: GoogleFonts.outfit(
                                        color: colors.foreground,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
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
