import '../models/models.dart';
import '../widgets/shared/media_grid_query.dart' show mediaFileName;

/// Bounded history of what was live before the current item.
///
/// A misfire during a service (wrong song, verse, photo or cue) should be one
/// action away from recovery. The history stores whole [DisplayState]
/// snapshots so the previous item, its slide, translation and media framing
/// come back exactly as they were; [DisplaySyncService] decides which state
/// transitions are worth remembering.
///
/// Identity is the item, not every transport tick:
/// - a different song, verse, media file, countdown or splash is a new entry;
/// - within a song, a direct slide jump is a new entry, but ordinary
///   Previous/Next stepping never reaches this class;
/// - play/pause, zoom, interlinear, alerts, themes and overlays are not
///   content changes and never create an entry.
class AirHistory {
  AirHistory({this.limit = defaultLimit});

  static const int defaultLimit = 6;

  /// Maximum number of previous items retained. Older entries fall off the
  /// front so a long service never grows this list without bound.
  final int limit;

  final List<DisplayState> _entries = [];

  bool get canUndo => _entries.isNotEmpty;
  int get length => _entries.length;

  /// Human label for the item [takePrevious] would restore, or an empty
  /// string when there is nothing to go back to.
  String get label => _entries.isEmpty ? '' : describe(_entries.last);

  /// Records [previous] when [next] moves to a different live item.
  void remember(DisplayState previous, DisplayState next) {
    if (limit < 1) return;
    if (contentKey(previous) == contentKey(next)) return;
    _entries.add(previous);
    while (_entries.length > limit) {
      _entries.removeAt(0);
    }
  }

  /// Removes and returns the most recent previous state.
  DisplayState? takePrevious() {
    if (_entries.isEmpty) return null;
    return _entries.removeLast();
  }

  void clear() => _entries.clear();

  /// Stable identity of the live item. Slide index is included so a direct
  /// jump to another part of the same song is undoable; ordinary Next/Prev
  /// stepping is routed around this class by DisplaySyncService.
  static String contentKey(DisplayState state) {
    switch (state.contentType) {
      case ContentType.song:
        final slide = state.activeSongSlide;
        return 'song:${slide?.songId ?? ''}:${slide?.slideIndex ?? -1}';
      case ContentType.scripture:
        final verse = state.activeScripture;
        return 'scripture:${verse?.reference ?? ''}:'
            '${verse?.translation ?? ''}';
      case ContentType.media:
        return 'media:${state.activeMedia?.id ?? ''}';
      case ContentType.photo:
        return 'photo:${state.activePhotoPath}';
      case ContentType.video:
        return 'video:${state.activeVideoPath}';
      case ContentType.countdown:
        return 'countdown:${state.activeCountdown?.id ?? ''}';
      case ContentType.splash:
        return 'splash';
    }
  }

  /// Short operator-facing name for a state: song title, verse reference,
  /// media name, countdown title or splash name.
  static String describe(DisplayState state) {
    switch (state.contentType) {
      case ContentType.song:
        final title = state.activeSongSlide?.songTitle.trim() ?? '';
        return title.isEmpty ? 'the previous song' : title;
      case ContentType.scripture:
        final reference = state.activeScripture?.reference.trim() ?? '';
        return reference.isEmpty ? 'the previous verse' : reference;
      case ContentType.media:
        final media = state.activeMedia;
        if (media == null) return 'the previous media';
        final titleText = media.titleText?.trim() ?? '';
        if (media.category.toLowerCase() == 'stage agenda' &&
            titleText.isNotEmpty) {
          return titleText;
        }
        final title = media.title.trim();
        return title.isEmpty ? 'the previous media' : title;
      case ContentType.photo:
        return _fileLabel(state.activePhotoPath, 'the previous photo');
      case ContentType.video:
        return _fileLabel(state.activeVideoPath, 'the previous video');
      case ContentType.countdown:
        final title = state.activeCountdown?.title.trim() ?? '';
        return title.isEmpty ? 'the previous countdown' : title;
      case ContentType.splash:
        final name = state.churchSplash.name.trim();
        return name.isEmpty ? 'the welcome screen' : name;
    }
  }

  static String _fileLabel(String path, String fallback) {
    final name = mediaFileName(path).trim();
    return name.isEmpty ? fallback : name;
  }
}
