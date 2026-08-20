import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'bible_engine.dart';
import 'display_sync.dart';
import 'logger.dart';
import 'media_engine.dart';
import 'song_engine.dart';

/// Single source of truth for managing and broadcasting Order of Service plans.
class ServiceOrderService extends ChangeNotifier {
  static final ServiceOrderService instance = ServiceOrderService._();

  static const String _storageKey = 'rhema_service_plans_v1';
  static const String _activePlanKey = 'rhema_active_plan_id';

  List<ServicePlan> _plans = [];
  String? _activePlanId;
  int _activeCueIndex = 0;
  bool _isLoaded = false;

  ServiceOrderService._() {
    _loadPlans();
  }

  bool get isLoaded => _isLoaded;
  List<ServicePlan> get plans => List.unmodifiable(_plans);
  int get activeCueIndex => _activeCueIndex;

  ServicePlan? get activePlan {
    if (_plans.isEmpty) return null;
    if (_activePlanId == null) return _plans.first;
    return _plans.firstWhere(
      (p) => p.id == _activePlanId,
      orElse: () => _plans.first,
    );
  }

  ServiceCueItem? get currentCue {
    final plan = activePlan;
    if (plan == null || plan.items.isEmpty) return null;
    if (_activeCueIndex < 0 || _activeCueIndex >= plan.items.length) return null;
    return plan.items[_activeCueIndex];
  }

  Future<void> _loadPlans() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedJson = prefs.getString(_storageKey);
      _activePlanId = prefs.getString(_activePlanKey);

      if (savedJson != null && savedJson.isNotEmpty) {
        final List<dynamic> decoded = json.decode(savedJson);
        _plans = decoded.map((e) => ServicePlan.fromJson(e as Map<String, dynamic>)).toList();
      }

      if (_plans.isEmpty) {
        _plans = _buildDefaultTemplates();
        await _savePlans();
      }

      if (_activePlanId == null || !_plans.any((p) => p.id == _activePlanId)) {
        _activePlanId = _plans.first.id;
      }
    } catch (e) {
      Logger.error('Error loading service order plans: $e');
      if (_plans.isEmpty) {
        _plans = _buildDefaultTemplates();
      }
    } finally {
      _isLoaded = true;
      notifyListeners();
    }
  }

  Future<void> _savePlans() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = json.encode(_plans.map((p) => p.toJson()).toList());
      await prefs.setString(_storageKey, encoded);
      if (_activePlanId != null) {
        await prefs.setString(_activePlanKey, _activePlanId!);
      }
    } catch (e) {
      Logger.error('Error saving service order plans: $e');
    }
  }

  void selectPlan(String planId) {
    if (_activePlanId == planId) return;
    _activePlanId = planId;
    _activeCueIndex = 0;
    _savePlans();
    notifyListeners();
  }

  Future<void> createPlan(ServicePlan plan) async {
    _plans.insert(0, plan);
    _activePlanId = plan.id;
    _activeCueIndex = 0;
    await _savePlans();
    notifyListeners();
  }

  Future<void> updatePlan(ServicePlan updated) async {
    final index = _plans.indexWhere((p) => p.id == updated.id);
    if (index != -1) {
      _plans[index] = updated.copyWith(
        updatedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      );
      await _savePlans();
      notifyListeners();
    }
  }

  Future<void> duplicatePlan(String planId) async {
    final existing = _plans.firstWhere((p) => p.id == planId, orElse: () => _plans.first);
    final now = DateTime.now();
    final newId = 'plan_${now.millisecondsSinceEpoch}';
    final duplicated = existing.copyWith(
      id: newId,
      title: '${existing.title} (Copy)',
      createdAtEpochMs: now.millisecondsSinceEpoch,
      updatedAtEpochMs: now.millisecondsSinceEpoch,
    );
    _plans.insert(0, duplicated);
    _activePlanId = newId;
    _activeCueIndex = 0;
    await _savePlans();
    notifyListeners();
  }

  Future<void> deletePlan(String planId) async {
    if (_plans.length <= 1) {
      // Keep at least one plan
      final fresh = _buildSundayMorningTemplate();
      _plans = [fresh];
      _activePlanId = fresh.id;
    } else {
      _plans.removeWhere((p) => p.id == planId);
      if (_activePlanId == planId) {
        _activePlanId = _plans.first.id;
      }
    }
    _activeCueIndex = 0;
    await _savePlans();
    notifyListeners();
  }

  // ── Cue Item Operations ───────────────────────────────────────────────────

  Future<void> addCue(ServiceCueItem cue) async {
    final plan = activePlan;
    if (plan == null) return;
    final updatedItems = List<ServiceCueItem>.from(plan.items)..add(cue);
    await updatePlan(plan.copyWith(items: updatedItems));
  }

  Future<void> insertCue(int index, ServiceCueItem cue) async {
    final plan = activePlan;
    if (plan == null) return;
    final updatedItems = List<ServiceCueItem>.from(plan.items);
    if (index >= 0 && index <= updatedItems.length) {
      updatedItems.insert(index, cue);
    } else {
      updatedItems.add(cue);
    }
    await updatePlan(plan.copyWith(items: updatedItems));
  }

  Future<void> updateCue(ServiceCueItem updated) async {
    final plan = activePlan;
    if (plan == null) return;
    final updatedItems = plan.items.map((i) => i.id == updated.id ? updated : i).toList();
    await updatePlan(plan.copyWith(items: updatedItems));

    // If this cue is currently active and broadcasting live, immediately hot-sync changes to the live monitor
    final displaySync = DisplaySyncService.instance;
    if (displaySync.state.isLive && currentCue?.id == updated.id) {
      await fireCue(updated);
    }
  }

  Future<void> removeCue(String cueId) async {
    final plan = activePlan;
    if (plan == null) return;
    final delIdx = plan.items.indexWhere((i) => i.id == cueId);
    final updatedItems = plan.items.where((i) => i.id != cueId).toList();
    if (delIdx != -1 && delIdx <= _activeCueIndex && _activeCueIndex > 0) {
      _activeCueIndex--;
    }
    if (_activeCueIndex >= updatedItems.length && updatedItems.isNotEmpty) {
      _activeCueIndex = updatedItems.length - 1;
    }
    await updatePlan(plan.copyWith(items: updatedItems));
  }

  Future<void> reorderCues(int oldIndex, int newIndex) async {
    final plan = activePlan;
    if (plan == null) return;
    final activeId = currentCue?.id;
    final items = List<ServiceCueItem>.from(plan.items);
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }
    final item = items.removeAt(oldIndex);
    items.insert(newIndex, item);
    if (activeId != null) {
      final newActiveIdx = items.indexWhere((i) => i.id == activeId);
      if (newActiveIdx != -1) {
        _activeCueIndex = newActiveIdx;
      }
    }
    await updatePlan(plan.copyWith(items: items));
  }

  Future<void> toggleCueCompleted(String cueId) async {
    final plan = activePlan;
    if (plan == null) return;
    final updatedItems = plan.items.map((i) {
      if (i.id == cueId) {
        return i.copyWith(isCompleted: !i.isCompleted);
      }
      return i;
    }).toList();
    await updatePlan(plan.copyWith(items: updatedItems));
  }

  // ── Cue Transport & Live Execution ────────────────────────────────────────

  void jumpToCue(int index) {
    final plan = activePlan;
    if (plan == null || plan.items.isEmpty) return;
    if (index >= 0 && index < plan.items.length) {
      _activeCueIndex = index;
      notifyListeners();
    }
  }

  Future<void> advanceCue() async {
    final plan = activePlan;
    if (plan == null || plan.items.isEmpty) return;
    if (_activeCueIndex < plan.items.length - 1) {
      _activeCueIndex++;
      notifyListeners();
      await fireCue(plan.items[_activeCueIndex]);
    }
  }

  Future<void> previousCue() async {
    final plan = activePlan;
    if (plan == null || plan.items.isEmpty) return;
    if (_activeCueIndex > 0) {
      _activeCueIndex--;
      notifyListeners();
      await fireCue(plan.items[_activeCueIndex]);
    }
  }

  /// Broadcasts or previews the given cue item to the projector display.
  Future<void> fireCue(ServiceCueItem cue, {bool rehearsal = false}) async {
    final displaySync = DisplaySyncService.instance;
    final songEngine = SongEngine.instance;
    final mediaEngine = MediaEngine.instance;

    // Track active cue index
    final plan = activePlan;
    if (plan != null) {
      final idx = plan.items.indexWhere((i) => i.id == cue.id);
      if (idx != -1) {
        _activeCueIndex = idx;
        notifyListeners();
      }
    }

    switch (cue.type) {
      case ServiceCueType.song:
        final song = songEngine.resolveSong(
          id: cue.songId,
          title: cue.title,
          fallbackArtist: cue.subtitle,
        );

        if (song.sections.isNotEmpty && song.sections.first.lines.isNotEmpty) {
          final firstSec = song.sections.first;
          final slide = LiveSongSlidePayload(
            songId: song.id,
            songTitle: song.title,
            songArtist: song.artist,
            sectionName: firstSec.name,
            lines: firstSec.lines,
            slideIndex: 0,
            totalSlides: song.sections.fold(0, (acc, s) => acc + s.lines.length),
          );
          displaySync.setLiveSongSlide(slide);
        }
        break;

      case ServiceCueType.scripture:
        final ref = cue.scriptureRef ?? cue.title;
        final translation = cue.translation ?? 'KJV';
        final matchedVerse = await BibleEngine.resolveVerse(
          ref,
          translation: translation,
          fallbackText: cue.subtitle,
        );
        if (matchedVerse != null) {
          displaySync.setLiveVerse(matchedVerse);
        }
        break;

      case ServiceCueType.countdown:
        final seconds = cue.countdownSeconds ?? (cue.durationMinutes * 60);
        final currentLive = displaySync.state.activeCountdown;
        final int targetEpoch;
        if (currentLive != null &&
            currentLive.isRunning &&
            currentLive.id == (cue.countdownId ?? 'cue_countdown_${cue.id}') &&
            currentLive.totalSeconds == seconds) {
          targetEpoch = currentLive.targetEpochMs;
        } else {
          targetEpoch = DateTime.now().millisecondsSinceEpoch +
              ((seconds > 0 ? seconds : 300) * 1000);
        }
        final countdown = CountdownItem(
          id: cue.countdownId ?? 'cue_countdown_${cue.id}',
          title: cue.title,
          subtitle: cue.subtitle.isNotEmpty ? cue.subtitle : 'Service Starting Soon',
          totalSeconds: seconds > 0 ? seconds : 300,
          isRunning: true,
          targetEpochMs: targetEpoch,
        );
        displaySync.setLiveCountdown(countdown);
        break;

      case ServiceCueType.media:
        if (cue.mediaPath != null && cue.mediaPath!.isNotEmpty) {
          final path = cue.mediaPath!;
          final isVideo = path.endsWith('.mp4') || path.endsWith('.mov') || path.endsWith('.avi');
          if (isVideo) {
            displaySync.setLiveVideo(path);
          } else {
            displaySync.setLivePhoto(path);
          }
        } else if (cue.mediaId != null && cue.mediaId!.isNotEmpty) {
          final media = mediaEngine.mediaList.firstWhere(
            (m) => m.id == cue.mediaId,
            orElse: () => MediaItem(
              id: cue.mediaId!,
              title: cue.title,
              category: 'Presentation',
              type: 'slide',
              titleText: cue.title,
              subtitleText: cue.subtitle,
            ),
          );
          displaySync.setLiveMedia(media);
        }
        break;

      case ServiceCueType.alert:
        final alert = AlertItem(
          id: 'cue_alert_${cue.id}',
          text: cue.alertText ?? cue.title,
          category: 'Notice',
          isLive: true,
        );
        displaySync.setLiveAlert(alert);
        break;

      case ServiceCueType.logo:
        displaySync.showLogo();
        break;

      case ServiceCueType.header:
        // Stage markers do not modify TV projection directly, just advance the cue
        break;
    }
  }

  // ── Default Service Templates ─────────────────────────────────────────────

  List<ServicePlan> _buildDefaultTemplates() {
    return [
      _buildSundayMorningTemplate(),
      _buildMidweekCommunionTemplate(),
      _buildYouthEncounterTemplate(),
    ];
  }

  ServicePlan _buildSundayMorningTemplate() {
    final now = DateTime.now();
    return ServicePlan(
      id: 'template_sunday_morning',
      title: 'Sunday Morning Celebration',
      theme: 'Faith Unshakable Series',
      leader: 'Pastor David & Worship Team',
      date: '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
      createdAtEpochMs: now.millisecondsSinceEpoch,
      updatedAtEpochMs: now.millisecondsSinceEpoch,
      items: [
        const ServiceCueItem(
          id: 'cue_sun_1',
          type: ServiceCueType.countdown,
          title: 'Pre-Service Countdown (5m)',
          subtitle: 'Welcome to Sanctuary',
          durationMinutes: 5,
          notes: 'Start exactly 5 minutes before scheduled start time',
          payload: {'countdownSeconds': 300},
        ),
        const ServiceCueItem(
          id: 'cue_sun_2',
          type: ServiceCueType.logo,
          title: 'Opening Emblem & Welcome',
          subtitle: 'Mcfan Sanctuary Identity',
          durationMinutes: 3,
          notes: 'Host opening prayer & call to worship',
        ),
        const ServiceCueItem(
          id: 'cue_sun_3',
          type: ServiceCueType.song,
          title: 'Praise: Goodness of God',
          subtitle: 'Bethel Music / Jenn Johnson',
          durationMinutes: 8,
          notes: 'High energy; repeat chorus 2x on bridge',
        ),
        const ServiceCueItem(
          id: 'cue_sun_4',
          type: ServiceCueType.song,
          title: 'Worship: Way Maker',
          subtitle: 'Sinach / Leeland',
          durationMinutes: 10,
          notes: 'Transition into deep worship; cue chorus when leader signals',
        ),
        const ServiceCueItem(
          id: 'cue_sun_5',
          type: ServiceCueType.header,
          title: 'Welcome & Pastoral Greetings',
          subtitle: 'Guest Recognition & Notices',
          durationMinutes: 5,
          notes: 'Display announcement slides if needed',
        ),
        const ServiceCueItem(
          id: 'cue_sun_6',
          type: ServiceCueType.scripture,
          title: 'Hebrews 11:1-6',
          subtitle: 'Now faith is the substance of things hoped for...',
          durationMinutes: 4,
          notes: 'Congregational scripture reading',
          payload: {'scriptureRef': 'Hebrews 11:1', 'translation': 'KJV'},
        ),
        const ServiceCueItem(
          id: 'cue_sun_7',
          type: ServiceCueType.header,
          title: 'Sermon / Message',
          subtitle: 'Living by Faith in Difficult Times',
          durationMinutes: 35,
          notes: 'Keep AI Auto-Push on or cue scriptures as cited',
        ),
        const ServiceCueItem(
          id: 'cue_sun_8',
          type: ServiceCueType.logo,
          title: 'Tithes & Offering Ministration',
          subtitle: 'First Bank Giving Template',
          durationMinutes: 7,
          notes: 'Switch to giving template card on TV',
          payload: {'logoTemplateId': 'giving'},
        ),
        const ServiceCueItem(
          id: 'cue_sun_9',
          type: ServiceCueType.header,
          title: 'Benediction & Closing Fellowship',
          subtitle: 'Final blessing',
          durationMinutes: 3,
          notes: 'Play post-service background music and outro slides',
        ),
      ],
    );
  }

  ServicePlan _buildMidweekCommunionTemplate() {
    final now = DateTime.now();
    return ServicePlan(
      id: 'template_midweek_communion',
      title: 'Midweek Communion & Word',
      theme: 'Covenant Blessings',
      leader: 'Rev. Emmanuel',
      date: '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
      createdAtEpochMs: now.millisecondsSinceEpoch,
      updatedAtEpochMs: now.millisecondsSinceEpoch,
      items: [
        const ServiceCueItem(
          id: 'cue_mid_1',
          type: ServiceCueType.countdown,
          title: 'Pre-Service Countdown (3m)',
          subtitle: 'Midweek Bible Study',
          durationMinutes: 3,
          notes: 'Prepare communion elements on altar table',
          payload: {'countdownSeconds': 180},
        ),
        const ServiceCueItem(
          id: 'cue_mid_2',
          type: ServiceCueType.song,
          title: 'Hymn: Amazing Grace',
          subtitle: 'John Newton',
          durationMinutes: 6,
          notes: 'Congregational hymn',
        ),
        const ServiceCueItem(
          id: 'cue_mid_3',
          type: ServiceCueType.scripture,
          title: '1 Corinthians 11:23-26',
          subtitle: 'For I have received of the Lord that which also I delivered unto you...',
          durationMinutes: 5,
          notes: 'Holy Communion ordinance scripture',
          payload: {'scriptureRef': '1 Corinthians 11:23', 'translation': 'KJV'},
        ),
        const ServiceCueItem(
          id: 'cue_mid_4',
          type: ServiceCueType.header,
          title: 'Exhortation & Breaking of Bread',
          subtitle: 'Communion Distribution',
          durationMinutes: 20,
          notes: 'Soft instrumental worship in background',
        ),
        const ServiceCueItem(
          id: 'cue_mid_5',
          type: ServiceCueType.header,
          title: 'Closing Prayer & Blessing',
          subtitle: 'Dismissal',
          durationMinutes: 4,
          notes: 'Closing prayer',
        ),
      ],
    );
  }

  ServicePlan _buildYouthEncounterTemplate() {
    final now = DateTime.now();
    return ServicePlan(
      id: 'template_youth_encounter',
      title: 'Youth & Worship Encounter',
      theme: 'Ignite the Fire',
      leader: 'Youth Ministry Team',
      date: '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
      createdAtEpochMs: now.millisecondsSinceEpoch,
      updatedAtEpochMs: now.millisecondsSinceEpoch,
      items: [
        const ServiceCueItem(
          id: 'cue_yth_1',
          type: ServiceCueType.countdown,
          title: 'Neon Glow Countdown (5m)',
          subtitle: 'Youth Service Starting',
          durationMinutes: 5,
          notes: 'Dynamic countdown',
          payload: {'countdownSeconds': 300},
        ),
        const ServiceCueItem(
          id: 'cue_yth_2',
          type: ServiceCueType.song,
          title: 'Praise Set: 10,000 Reasons',
          subtitle: 'Matt Redman',
          durationMinutes: 12,
          notes: 'Full band intro',
        ),
        const ServiceCueItem(
          id: 'cue_yth_3',
          type: ServiceCueType.scripture,
          title: '1 Timothy 4:12',
          subtitle: 'Let no man despise thy youth...',
          durationMinutes: 3,
          notes: 'Youth theme verse',
          payload: {'scriptureRef': '1 Timothy 4:12', 'translation': 'KJV'},
        ),
        const ServiceCueItem(
          id: 'cue_yth_4',
          type: ServiceCueType.header,
          title: 'Interactive Word & Altar Call',
          subtitle: 'Ignited for Purpose',
          durationMinutes: 30,
          notes: 'Altar ministry prayer',
        ),
      ],
    );
  }
}
