import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

class DisplaySyncService extends ChangeNotifier {
  static final DisplaySyncService instance = DisplaySyncService._();

  static const String _storageKey = 'rhema_display_state';
  DisplayState _state = DisplayState();

  DisplayState get state => _state;

  DisplaySyncService._() {
    _loadState();
  }

  Future<void> _loadState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_storageKey);
      if (saved != null) {
        _state = DisplayState.fromJson(json.decode(saved));
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Error loading display state: $e');
    }
  }

  Future<void> _saveState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, json.encode(_state.toJson()));
    } catch (e) {
      debugPrint('Error saving display state: $e');
    }
    notifyListeners();
  }

  void setLiveVerse(VerseItem verse) {
    _state = _state.copyWith(
      contentType: ContentType.scripture,
      activeScripture: verse,
      isLive: true,
      isBlack: false,
      isClear: false,
    );
    _saveState();
  }

  void setLiveSongSlide(LiveSongSlidePayload songSlide) {
    _state = _state.copyWith(
      contentType: ContentType.song,
      activeSongSlide: songSlide,
      isLive: true,
      isBlack: false,
      isClear: false,
    );
    _saveState();
  }

  void setLiveMedia(MediaItem media) {
    _state = _state.copyWith(
      contentType: ContentType.media,
      activeMedia: media,
      theme: _state.theme.copyWith(
        customBg: media.cssBackground ?? '',
      ),
      isLive: true,
      isBlack: false,
      isClear: false,
    );
    _saveState();
  }

  void setBackground(String bg) {
    _state = _state.copyWith(
      theme: _state.theme.copyWith(customBg: bg),
    );
    _saveState();
  }

  void toggleLive([bool? live]) {
    _state = _state.copyWith(
      isLive: live ?? !_state.isLive,
      isBlack: false,
      isClear: false,
    );
    _saveState();
  }

  void toggleBlack() {
    _state = _state.copyWith(
      isBlack: !_state.isBlack,
      isClear: false,
    );
    _saveState();
  }

  void toggleClear() {
    _state = _state.copyWith(
      isClear: !_state.isClear,
      isBlack: false,
    );
    _saveState();
  }

  void setLogo() {
    _state = _state.copyWith(
      contentType: ContentType.logo,
      isLive: true,
      isBlack: false,
      isClear: false,
    );
    _saveState();
  }

  void updateTheme(DisplayThemeConfig newTheme) {
    _state = _state.copyWith(theme: newTheme);
    _saveState();
  }
}
