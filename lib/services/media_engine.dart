import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

class MediaEngine {
  static final MediaEngine instance = MediaEngine._();
  static const String _storageKey = 'rhema_media_library';

  List<MediaItem> _mediaList = [];

  List<MediaItem> get mediaList => _mediaList;

  MediaEngine._() {
    _mediaList = List.from(defaultMedia);
    _loadSavedMedia();
  }

  Future<void> _loadSavedMedia() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_storageKey);
      if (saved != null) {
        final List<dynamic> list = json.decode(saved);
        _mediaList = list
            .map((e) => MediaItem.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (e) {
      debugPrint('Error loading media: $e');
    }
  }

  Future<void> _saveMedia() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = _mediaList.map((m) => m.toJson()).toList();
      await prefs.setString(_storageKey, json.encode(list));
    } catch (e) {
      debugPrint('Error saving media: $e');
    }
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
    _saveMedia();
    return newSlide;
  }

  void updateMedia(String id, MediaItem updated) {
    final idx = _mediaList.indexWhere((m) => m.id == id);
    if (idx != -1) {
      _mediaList[idx] = updated;
      _saveMedia();
    }
  }

  void deleteMedia(String id) {
    _mediaList.removeWhere((m) => m.id == id);
    _saveMedia();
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
