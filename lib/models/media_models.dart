/// Media-related data models (MediaItem, MediaFileMeta).
library;

/// How a photo or video fills the projected stage.
///
/// [smart] keeps the whole frame visible and fills the leftover stage with a
/// blurred copy of the same image, so a portrait poster stays uncropped on a
/// 16:9 screen. [fit] keeps the whole frame visible on black. [fill] covers
/// the stage and crops the overhanging axis.
enum MediaFitMode {
  smart,
  fit,
  fill;

  static MediaFitMode fromStorage(String? raw) {
    return switch (raw) {
      'fit' => MediaFitMode.fit,
      'fill' => MediaFitMode.fill,
      _ => MediaFitMode.smart,
    };
  }
}

/// Per-file library metadata for an imported video or photo.
///
/// Keyed by path (the `media_file_paths` primary key), because a media file
/// exists on disk and in the library at that one identity — favourites, tags
/// and firing history all describe the file the operator sees in the grid, not
/// some row id that would need re-linking when the grid is rebuilt.
class MediaFileMeta {
  final String path;
  final bool isFavourite;

  /// Free-form operator labels ("baptism", "Easter 2026"), stored folded
  /// (lowercase, trimmed) so `Easter` and `easter` are one tag.
  final List<String> tags;

  /// Times this file has been shown live.
  final int useCount;

  /// Epoch milliseconds of the last live use (0 = never).
  final int lastUsedAt;

  /// How this file fills the projector. Remembered per file: a portrait
  /// poster can stay on Smart while a 16:9 video stays on Fill.
  final MediaFitMode displayFit;

  const MediaFileMeta({
    required this.path,
    this.isFavourite = false,
    this.tags = const [],
    this.useCount = 0,
    this.lastUsedAt = 0,
    this.displayFit = MediaFitMode.smart,
  });

  MediaFileMeta copyWith({
    bool? isFavourite,
    List<String>? tags,
    int? useCount,
    int? lastUsedAt,
    MediaFitMode? displayFit,
  }) => MediaFileMeta(
    path: path,
    isFavourite: isFavourite ?? this.isFavourite,
    tags: tags ?? this.tags,
    useCount: useCount ?? this.useCount,
    lastUsedAt: lastUsedAt ?? this.lastUsedAt,
    displayFit: displayFit ?? this.displayFit,
  );
}

/// Video containers the import picker accepts. Lower-case, with dots, so a
/// case-insensitive suffix test is enough.
const Set<String> kVideoMediaExtensions = {
  '.mp4',
  '.mov',
  '.avi',
  '.mkv',
  '.webm',
  '.wmv',
  '.m4v',
};

/// SSOT for "does this path point at a video?".
///
/// The drag-to-schedule path, the drop path and cue firing each had their own
/// extension list, and they disagreed: a dropped .mkv or .webm was stored as a
/// photo cue and fired as a still image.
bool isVideoMediaPath(String? path) {
  if (path == null || path.isEmpty) return false;
  final lower = path.toLowerCase();
  for (final ext in kVideoMediaExtensions) {
    if (lower.endsWith(ext)) return true;
  }
  return false;
}

/// Normalizes one operator-typed tag list: trimmed, lowercased, deduped, and
/// with empties dropped. The SSOT for what a tag is, shared by the editor and
/// the database write path.
List<String> normalizeMediaTags(Iterable<String> raw) {
  final seen = <String>{};
  for (final tag in raw) {
    final clean = tag.trim().toLowerCase();
    if (clean.isEmpty) continue;
    seen.add(clean);
  }
  final list = seen.toList()..sort();
  return list;
}

class MediaItem {
  final String id;
  final String title;
  final String category;
  final String type;
  final String? titleText;
  final String? subtitleText;
  final String? cssBackground;
  final String? imagePath;
  final String thumb;

  MediaItem({
    required this.id,
    required this.title,
    required this.category,
    required this.type,
    this.titleText,
    this.subtitleText,
    this.cssBackground,
    this.imagePath,
    this.thumb = 'amber',
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'category': category,
    'type': type,
    'titleText': titleText,
    'subtitleText': subtitleText,
    'cssBackground': cssBackground,
    'imagePath': imagePath,
    'thumb': thumb,
  };

  factory MediaItem.fromJson(Map<String, dynamic> json) => MediaItem(
    id: json['id'] ?? '',
    title: json['title'] ?? '',
    category: json['category'] ?? 'Announcement',
    type: json['type'] ?? 'slide',
    titleText: json['titleText'],
    subtitleText: json['subtitleText'],
    cssBackground: json['cssBackground'],
    imagePath: json['imagePath'],
    thumb: json['thumb'] ?? 'amber',
  );
}
