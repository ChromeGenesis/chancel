import 'dart:async' show unawaited;
import 'package:flutter/foundation.dart';
import '../models/models.dart';
import 'database/app_database.dart';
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

  List<MediaItem> get mediaList => _mediaList;
  List<String> get videoList => List.unmodifiable(_videoList);
  List<String> get photoList => List.unmodifiable(_photoList);
  bool get isLoaded => _isLoaded;

  MediaEngine._() {
    _mediaList = List.from(defaultMedia);
    _loadFuture = _loadSavedMedia();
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

      if (_videoList.isNotEmpty) {
        unawaited(VideoThumbnailManager.instance.initCache(_videoList));
        unawaited(VideoDurationCache.instance.init(_videoList));
      }
    } catch (e) {
      Logger.error('Error loading media from SQLite: $e');
    } finally {
      _isLoaded = true;
      notifyListeners();
    }
  }

  void addVideo(String path) {
    if (path.isEmpty) return;
    if (!_videoList.contains(path)) {
      _videoList.insert(0, path);
      AppDatabase.instance.saveMediaFilePaths('video', _videoList);
      notifyListeners();
      unawaited(VideoThumbnailManager.instance.initCache([path]));
    }
  }

  void removeVideo(String path) {
    _videoList.remove(path);
    AppDatabase.instance.saveMediaFilePaths('video', _videoList);
    notifyListeners();
    unawaited(VideoThumbnailManager.instance.deleteThumbnail(path));
  }

  void addPhoto(String path) {
    if (path.isEmpty) return;
    if (!_photoList.contains(path)) {
      _photoList.insert(0, path);
      AppDatabase.instance.saveMediaFilePaths('photo', _photoList);
      notifyListeners();
    }
  }

  void removePhoto(String path) {
    _photoList.remove(path);
    AppDatabase.instance.saveMediaFilePaths('photo', _photoList);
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
