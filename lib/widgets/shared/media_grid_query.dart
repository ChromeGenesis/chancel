import 'dart:io';

import '../../models/models.dart';

/// Filename of a media path.
///
/// Splits on both separators rather than on [Platform.pathSeparator]: paths
/// reach the library from the OS picker (backslashes on Windows), from
/// drag-and-drop, and from cue data written on another machine, so the same
/// list can hold `C:/media/a.mp4` and `C:\\media\\a.mp4`. Splitting on one
/// separator left the other form unfilenamed — which showed up as a full path
/// printed as a card title and a search that matched folders instead of names.
String mediaFileName(String path) {
  final normalized = path.replaceAll(r'\', '/');
  final index = normalized.lastIndexOf('/');
  return index == -1 ? normalized : normalized.substring(index + 1);
}

/// Filter ids understood by the media grids.
abstract final class MediaGridFilter {
  /// Everything in the library.
  static const String all = 'all';

  /// Starred files only.
  static const String favourites = 'favourites';

  /// Library entries whose file is gone from disk — the "what broke" view.
  static const String missing = 'missing';

  /// Files carrying one tag: `tag:<normalized tag>`.
  static String tag(String tag) => 'tag:${tag.trim().toLowerCase()}';

  /// Tag carried by [filter], or null when [filter] is not a tag filter.
  static String? tagOf(String filter) =>
      filter.startsWith('tag:') ? filter.substring(4) : null;
}

/// Sort ids understood by the media grids.
abstract final class MediaGridSort {
  static const String newest = 'newest';
  static const String oldest = 'oldest';
  static const String name = 'name';
  static const String mostUsed = 'mostUsed';
  static const String lastUsed = 'lastUsed';
}

/// One media grid's filter + sort state, applied to a path list.
///
/// The Photos and Videos tabs each keep their own copy of this and share the
/// query below, so "Most Used" or a favourite filter can never mean two
/// different things in two tabs.
List<String> queryMediaPaths({
  required List<String> paths,
  required String searchQuery,
  required String sortBy,
  required String filter,
  required MediaFileMeta Function(String path) metaFor,
  required Set<String> missingPaths,
}) {
  Iterable<String> result = paths;

  final query = searchQuery.trim().toLowerCase();
  if (query.isNotEmpty) {
    result = result.where(
      (p) => mediaFileName(p).toLowerCase().contains(query),
    );
  }

  switch (filter) {
    case MediaGridFilter.favourites:
      result = result.where((p) => metaFor(p).isFavourite);
    case MediaGridFilter.missing:
      result = result.where(missingPaths.contains);
    default:
      final tag = MediaGridFilter.tagOf(filter);
      if (tag != null) {
        result = result.where((p) => metaFor(p).tags.contains(tag));
      }
  }

  final list = result.toList();
  switch (sortBy) {
    case MediaGridSort.oldest:
      return list.reversed.toList();
    case MediaGridSort.name:
      // Decorate–sort–undecorate: the comparator computed lowercased
      // filenames (2 allocs) on every one of the O(n log n) comparisons.
      final keys = <String, String>{
        for (final p in list) p: mediaFileName(p).toLowerCase(),
      };
      list.sort((a, b) => keys[a]!.compareTo(keys[b]!));
      return list;
    case MediaGridSort.mostUsed:
    case MediaGridSort.lastUsed:
      final byRecency = sortBy == MediaGridSort.lastUsed;
      final keys = <String, int>{
        for (final p in list)
          p: byRecency ? metaFor(p).lastUsedAt : metaFor(p).useCount,
      };
      // Dart's sort is not stable, so ties are broken explicitly by library
      // order (newest first): files with no history stay newest-first instead
      // of being reshuffled on every rebuild.
      final order = <String, int>{
        for (var i = 0; i < list.length; i++) list[i]: i,
      };
      final ordered = List<String>.from(list);
      ordered.sort((a, b) {
        final ranked = keys[b]!.compareTo(keys[a]!);
        return ranked != 0 ? ranked : order[a]!.compareTo(order[b]!);
      });
      return ordered;
    default:
      return list;
  }
}
