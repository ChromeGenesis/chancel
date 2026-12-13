import 'dart:async' show unawaited;
import 'dart:io' show File;
import 'package:flutter/foundation.dart';
import '../models/models.dart';
import 'database/app_database.dart';
import 'display_sync.dart';
import 'logger.dart';
import 'video_duration_cache.dart';
import 'video_thumbnail_manager.dart';

class MediaEngine extends ChangeNotifier {
  static final MediaEngine instance = MediaEngine._();

  List<MediaItem> _mediaList = [];
  List<String> _videoList = [];
  List<String> _photoList = [];
  bool _isLoaded = false;
  Future<void>? _loadFuture;

  /// Operator metadata per imported file (favourite, tags, firing history).
  /// Rows only exist for files that have been touched, so a plain lookup is
  /// the common case.
  final Map<String, MediaFileMeta> _meta = {};

  /// Paths that were in the library but are not on disk any more (renamed or
  /// moved outside the app). Populated by [verifyFiles], which the media
  /// library runs on open and after every import.
  final Set<String> _missingPaths = {};

  /// Guards [verifyFiles] against overlapping scans when the library view is
  /// reopened while a scan is still walking the list.
  bool _isVerifying = false;

  bool _usageListenerAttached = false;

  /// Bumps on every library/metadata change. Widgets that derive sorted or
  /// filtered views use it as a cache key instead of re-sorting the whole
  /// library on each rebuild (display ticks, hover, thumbnail arrivals).
  int _revision = 0;
  int get revision => _revision;

  @override
  void notifyListeners() {
    _revision++;
    super.notifyListeners();
  }

  List<MediaItem> get mediaList => _mediaList;

  // Identity-stable wrappers. These getters run inside builds and were
  // allocating a fresh unmodifiable copy per read; a view is enough because
  // the underlying lists are only mutated in place (the load path resets the
  // wrappers after replacing the list).
  List<String>? _videoView;
  List<String>? _photoView;
  Set<String>? _missingView;

  List<String> get videoList => _videoView ??= List.unmodifiable(_videoList);
  List<String> get photoList => _photoView ??= List.unmodifiable(_photoList);
  bool get isLoaded => _isLoaded;

  /// Library entries whose file is gone from disk.
  Set<String> get missingPaths =>
      _missingView ??= Set.unmodifiable(_missingPaths);
  bool get hasMissingFiles => _missingPaths.isNotEmpty;
  bool get isVerifyingFiles => _isVerifying;

  MediaEngine._() {
    _mediaList = List.from(defaultMedia);
    _loadFuture = _loadSavedMedia();
  }

  // ── Per-file metadata (favourite, tags, usage) ───────────────────────────

  MediaFileMeta metaFor(String path) =>
      _meta[path] ?? MediaFileMeta(path: path);

  bool isFavourite(String path) => _meta[path]?.isFavourite ?? false;

  int usageCountFor(String path) => _meta[path]?.useCount ?? 0;

  int lastUsedAtFor(String path) => _meta[path]?.lastUsedAt ?? 0;

  List<String> tagsFor(String path) => _meta[path]?.tags ?? const [];

  /// How this file was last shown on the projector. New files start on Smart:
  /// whole frame visible, blurred sides, no crop.
  MediaFitMode displayFitFor(String path) =>
      _meta[path]?.displayFit ?? MediaFitMode.smart;

  void setDisplayFit(String path, MediaFitMode fit) {
    if (path.isEmpty) return;
    _writeMeta(metaFor(path).copyWith(displayFit: fit));
  }

  /// Every tag in use, sorted — the tag filter row and the editor's
  /// suggestions both read this.
  List<String> get allTags =>
      normalizeMediaTags(_meta.values.expand((m) => m.tags));

  List<String> get favouritePaths => [
    for (final entry in _meta.entries)
      if (entry.value.isFavourite) entry.key,
  ];

  void toggleFavourite(String path) {
    if (path.isEmpty) return;
    _writeMeta(metaFor(path).copyWith(isFavourite: !isFavourite(path)));
  }

  void setTags(String path, Iterable<String> tags) {
    if (path.isEmpty) return;
    _writeMeta(metaFor(path).copyWith(tags: normalizeMediaTags(tags)));
  }

  /// Records one live showing of [path]. Wired to the display state rather
  /// than to each grid's tap handler, so a cue fired from the run sheet counts
  /// exactly like a tap in the library.
  void recordUsage(String path, {int? atMs}) {
    if (path.isEmpty) return;
    final current = metaFor(path);
    _writeMeta(
      current.copyWith(
        useCount: current.useCount + 1,
        lastUsedAt: atMs ?? DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  void _writeMeta(MediaFileMeta meta) {
    final previous = _meta[meta.path];
    if (previous != null &&
        previous.isFavourite == meta.isFavourite &&
        previous.useCount == meta.useCount &&
        previous.lastUsedAt == meta.lastUsedAt &&
        previous.displayFit == meta.displayFit &&
        listEquals(previous.tags, meta.tags)) {
      return;
    }
    _meta[meta.path] = meta;
    AppDatabase.instance.saveMediaFileMeta(meta);
    notifyListeners();
  }

  /// Every path this engine owns, videos and photos.
  Iterable<String> get allPaths => [..._videoList, ..._photoList];

  /// Checks the library against the filesystem and publishes the paths that
  /// no longer exist. Batched with a yield between chunks so a library of
  /// hundreds of files on a slow USB drive cannot freeze the console.
  Future<void> verifyFiles() async {
    if (_isVerifying) return;
    _isVerifying = true;
    final missing = <String>{};
    try {
      var checked = 0;
      for (final path in allPaths) {
        if (path.isEmpty) continue;
        // Async stat: a dead USB stick or network share blocks the UI isolate
        // for as long as the OS takes to time out, and a yield between files
        // cannot rescue a single blocking existsSync.
        if (!await File(path).exists()) missing.add(path);
        if (++checked % 25 == 0) {
          await Future<void>.delayed(Duration.zero);
        }
      }
    } catch (e) {
      Logger.error('MediaEngine.verifyFiles error: $e');
    } finally {
      _isVerifying = false;
      final changed = !setEquals(missing, _missingPaths);
      _missingPaths
        ..clear()
        ..addAll(missing);
      if (changed) notifyListeners();
    }
  }

  /// Points an existing library entry at its new location after the file was
  /// renamed or moved outside the app. Favourite, tags and firing history
  /// follow the file — that is the whole point of relinking rather than
  /// re-importing.
  Future<void> relink({
    required String oldPath,
    required String newPath,
    required String mediaType,
  }) async {
    if (oldPath == newPath || newPath.isEmpty) return;
    final list = mediaType == 'photo' ? _photoList : _videoList;
    final index = list.indexOf(oldPath);
    if (index == -1) return;

    list[index] = newPath;
    AppDatabase.instance.relinkMediaFilePath(
      oldPath: oldPath,
      newPath: newPath,
      mediaType: mediaType,
    );
    if (mediaType == 'video') VideoDurationCache.instance.removePath(oldPath);

    final carried = _meta.remove(oldPath);
    if (carried != null) {
      // Rebuilt rather than copied: the path is this record's identity, so
      // there is no copyWith that could silently keep the old one.
      _meta[newPath] = MediaFileMeta(
        path: newPath,
        isFavourite: carried.isFavourite,
        tags: carried.tags,
        useCount: carried.useCount,
        lastUsedAt: carried.lastUsedAt,
        displayFit: carried.displayFit,
      );
    }
    _missingPaths.remove(oldPath);
    notifyListeners();

    if (mediaType == 'photo') {
      AppDatabase.instance.saveMediaFilePaths('photo', _photoList);
    } else {
      AppDatabase.instance.saveMediaFilePaths('video', _videoList);
      unawaited(VideoThumbnailManager.instance.deleteThumbnail(oldPath));
      unawaited(VideoThumbnailManager.instance.initCache([newPath]));
    }
  }

  /// Drops a library entry whose file is gone, plus its metadata.
  void forgetMissing(String path) {
    _videoList.remove(path);
    _photoList.remove(path);
    AppDatabase.instance.saveMediaFilePaths('video', _videoList);
    AppDatabase.instance.saveMediaFilePaths('photo', _photoList);
    _meta.remove(path);
    AppDatabase.instance.deleteMediaFileMeta(path);
    _missingPaths.remove(path);
    unawaited(VideoThumbnailManager.instance.deleteThumbnail(path));
    notifyListeners();
  }

  /// Starts recording usage from the live display state; idempotent, so both
  /// [init] and the media library can call it.
  void attachUsageTracking() {
    if (_usageListenerAttached) return;
    _usageListenerAttached = true;
    DisplaySyncService.instance.addListener(_onDisplayStateChanged);
    _lastLiveVideo = DisplaySyncService.instance.state.activeVideoPath;
    _lastLivePhoto = DisplaySyncService.instance.state.activePhotoPath;
  }

  String _lastLiveVideo = '';
  String _lastLivePhoto = '';

  /// Usage is counted on the *edge* into live, not on every display
  /// notification: the display state notifies at 4 Hz during playback, and
  /// counting each one would turn one showing into hundreds of firings.
  void _onDisplayStateChanged() {
    final state = DisplaySyncService.instance.state;
    final video = state.activeVideoPath;
    final photo = state.activePhotoPath;

    if (video != _lastLiveVideo) {
      _lastLiveVideo = video;
      if (video.isNotEmpty && _videoList.contains(video)) recordUsage(video);
    }
    if (photo != _lastLivePhoto) {
      _lastLivePhoto = photo;
      if (photo.isNotEmpty && _photoList.contains(photo)) recordUsage(photo);
    }
  }

  /// Memoizes the in-flight load so constructor-initiated loading and a
  /// later [init] call share one pass instead of running the DB load twice.
  Future<void> init() => _loadFuture ??= _loadSavedMedia();

  Future<void> _loadSavedMedia() async {
    try {
      final db = AppDatabase.instance;
      await db.init();

      final dbMedia = db.getAllMediaItems();
      if (dbMedia.isNotEmpty) {
        _mediaList = dbMedia;
      } else {
        db.saveAllMediaItems(_mediaList);
      }

      _videoList = db.getMediaFilePaths('video');
      _photoList = db.getMediaFilePaths('photo');
      _videoView = null;
      _photoView = null;
      _meta
        ..clear()
        ..addAll(db.getAllMediaFileMeta());
      attachUsageTracking();
      unawaited(verifyFiles());

      // Thumbnail verification and duration probing are deferred until the
      // Videos deck is actually opened (prepareVideoCaches). At startup they
      // only competed with the songs DB copy for disk and mpv decoders.
    } catch (e) {
      Logger.error('Error loading media from SQLite: $e');
    } finally {
      _isLoaded = true;
      notifyListeners();
    }
  }

  bool _videoCachesPrepared = false;

  /// One-shot preparation of video thumbnails and durations.
  ///
  /// Called when the Videos deck first opens. Verifies cached thumbnails and
  /// queues duration probes for saved videos. Previously this ran from
  /// [_loadSavedMedia] at launch, spawning up to two mpv probes and a
  /// thumbnail pass for a deck nobody had opened.
  Future<void> prepareVideoCaches() async {
    if (_videoCachesPrepared) return;
    _videoCachesPrepared = true;
    await init();
    final videos = videoList;
    if (videos.isEmpty) return;
    await VideoThumbnailManager.instance.initCache(videos);
    await VideoDurationCache.instance.init(videos);
  }

  void addVideo(String path) {
    if (path.isEmpty) return;
    if (!_videoList.contains(path)) {
      _videoList.insert(0, path);
      AppDatabase.instance.addMediaFilePath('video', path);
      notifyListeners();
      unawaited(VideoThumbnailManager.instance.initCache([path]));
    }
  }

  void removeVideo(String path) {
    _videoList.remove(path);
    AppDatabase.instance.removeMediaFilePath('video', path);
    _forgetMeta(path);
    notifyListeners();
    unawaited(VideoThumbnailManager.instance.deleteThumbnail(path));
    VideoDurationCache.instance.removePath(path);
  }

  /// Metadata is dropped with the library entry; keeping a favourite flag for
  /// a file nobody can see again is just a growing orphan table.
  void _forgetMeta(String path) {
    if (_meta.remove(path) == null) return;
    _missingPaths.remove(path);
    AppDatabase.instance.deleteMediaFileMeta(path);
  }

  void addPhoto(String path) {
    if (path.isEmpty) return;
    if (!_photoList.contains(path)) {
      _photoList.insert(0, path);
      AppDatabase.instance.addMediaFilePath('photo', path);
      notifyListeners();
    }
  }

  void removePhoto(String path) {
    _photoList.remove(path);
    AppDatabase.instance.removeMediaFilePath('photo', path);
    _forgetMeta(path);
    notifyListeners();
  }

  MediaItem addCustomSlide({
    required String title,
    String category = 'Announcement',
    String titleText = '',
    String subtitleText = '',
    String cssBackground = '',
  }) {
    final newSlide = MediaItem(
      id: 'slide-${DateTime.now().millisecondsSinceEpoch}',
      title: title.isEmpty ? 'Custom Slide' : title,
      category: category,
      type: 'slide',
      titleText: titleText,
      subtitleText: subtitleText,
      cssBackground: cssBackground.isEmpty
          ? 'linear-gradient(135deg, #0f172a 0%, #1e1b4b 60%, #020617 100%)'
          : cssBackground,
      thumb: 'custom',
    );
    _mediaList.insert(0, newSlide);
    AppDatabase.instance.saveMediaItem(newSlide);
    notifyListeners();
    return newSlide;
  }

  void updateMedia(String id, MediaItem updated) {
    final idx = _mediaList.indexWhere((m) => m.id == id);
    if (idx != -1) {
      _mediaList[idx] = updated;
      AppDatabase.instance.saveMediaItem(updated);
      notifyListeners();
    }
  }

  void deleteMedia(String id) {
    _mediaList.removeWhere((m) => m.id == id);
    AppDatabase.instance.deleteMediaItem(id);
    notifyListeners();
  }

  static final List<MediaItem> defaultMedia = [
    MediaItem(
      id: 'stained-glass',
      title: 'Cathedral Stained Glass',
      category: 'Background',
      type: 'gradient-art',
      cssBackground:
          'radial-gradient(circle at 50% 30%, rgba(217, 119, 6, 0.35), transparent 70%), linear-gradient(135deg, #020617 0%, #0f172a 50%, #1e1b4b 100%)',
      thumb: 'amber',
    ),
    MediaItem(
      id: 'deep-sanctuary',
      title: 'Midnight Worship Rays',
      category: 'Background',
      type: 'gradient-art',
      cssBackground:
          'radial-gradient(ellipse at top, rgba(56, 189, 248, 0.25), transparent 60%), linear-gradient(180deg, #030712 0%, #082f49 70%, #020617 100%)',
      thumb: 'blue',
    ),
    MediaItem(
      id: 'emerald-grace',
      title: 'Emerald Living Waters',
      category: 'Background',
      type: 'gradient-art',
      cssBackground:
          'radial-gradient(circle at top right, rgba(16, 185, 129, 0.25), transparent 60%), linear-gradient(135deg, #022c22 0%, #064e3b 50%, #020617 100%)',
      thumb: 'emerald',
    ),
    MediaItem(
      id: 'royal-praise',
      title: 'Royal Burgundy Glory',
      category: 'Background',
      type: 'gradient-art',
      cssBackground:
          'radial-gradient(circle at 50% 20%, rgba(225, 29, 72, 0.25), transparent 70%), linear-gradient(135deg, #4c0519 0%, #1f040d 60%, #020617 100%)',
      thumb: 'rose',
    ),
    MediaItem(
      id: 'golden-altar',
      title: 'Golden Sabbath Glow',
      category: 'Background',
      type: 'gradient-art',
      cssBackground:
          'radial-gradient(ellipse at bottom, rgba(245, 158, 11, 0.3), transparent 70%), linear-gradient(180deg, #0f172a 0%, #1e1b4b 50%, #451a03 100%)',
      thumb: 'amber',
    ),
    MediaItem(
      id: 'welcome-slide',
      title: 'Welcome to Service',
      category: 'Announcement',
      type: 'slide',
      titleText: 'WELCOME TO WORSHIP',
      subtitleText: 'We are blessed to have you in God’s house today',
      cssBackground:
          'linear-gradient(135deg, #0f172a 0%, #1e1b4b 60%, #020617 100%)',
      thumb: 'indigo',
    ),
    MediaItem(
      id: 'tithes-offering',
      title: 'Tithes & Offering',
      category: 'Announcement',
      type: 'slide',
      titleText: 'TITHES & OFFERINGS',
      subtitleText: '"God loveth a cheerful giver" — 2 Corinthians 9:7',
      cssBackground:
          'radial-gradient(circle at top, rgba(245, 158, 11, 0.3), transparent 70%), linear-gradient(135deg, #0f172a 0%, #020617 100%)',
      thumb: 'amber',
    ),
  ];
}
