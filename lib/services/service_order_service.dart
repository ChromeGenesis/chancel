import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'bible_engine.dart';
import 'database/app_database.dart';
import 'database/database_seeder.dart';
import 'display_sync.dart';
import 'logger.dart';
import 'media_engine.dart';
import 'song_engine.dart';
import 'splash_templates.dart';

final RegExp _refBoundary = RegExp(r'[0-9A-Za-z]');

/// Single source of truth for managing and broadcasting Order of Service plans.
class ServiceOrderService extends ChangeNotifier {
  static final ServiceOrderService instance = ServiceOrderService._();

  static const String _activePlanKey = 'chancel_active_plan_id';

  List<ServicePlan> _plans = [];
  String? _activePlanId;
  int _activeCueIndex = 0;
  bool _isLoaded = false;
  Future<void>? _loadFuture;

  // Inspector notes edits arrive per keystroke; persistence and the live
  // projector hot-sync are coalesced to once per typing pause.
  static const Duration _notesDebounce = Duration(milliseconds: 500);
  Timer? _notesPersistDebounce;
  Timer? _notesLiveSyncDebounce;

  ServiceOrderService._() {
    _loadFuture = _loadPlans();
  }

  /// Memoizes the in-flight load so constructor-initiated loading and a
  /// later [init] call share one pass instead of running the DB load twice.
  Future<void> init() => _loadFuture ??= _loadPlans();

  bool get isLoaded => _isLoaded;

  // Cached defensive view (#75): List.unmodifiable allocated a fresh wrapper
  // on every read, and the getter runs inside builds. Rebuilt only when the
  // list may have changed (every mutation path calls notifyListeners).
  List<ServicePlan>? _plansView;

  @override
  void notifyListeners() {
    _plansView = null;
    super.notifyListeners();
  }

  List<ServicePlan> get plans => _plansView ??= List.unmodifiable(_plans);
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
    if (_activeCueIndex < 0 || _activeCueIndex >= plan.items.length) {
      return null;
    }
    return plan.items[_activeCueIndex];
  }

  /// Single Source of Truth: returns true if this cue is actively being projected on air.
  bool isCueLive(ServiceCueItem cue, DisplayState displayState) {
    if (!displayState.isLive || displayState.isBlack || displayState.isClear) {
      return false;
    }

    switch (cue.type) {
      case ServiceCueType.song:
        if (displayState.contentType != ContentType.song ||
            displayState.activeSongSlide == null) {
          return false;
        }
        final activeSlide = displayState.activeSongSlide!;
        if (cue.songId != null && cue.songId!.isNotEmpty) {
          return activeSlide.songId == cue.songId;
        }
        return activeSlide.songTitle.toLowerCase().contains(
              cue.title.toLowerCase(),
            ) ||
            cue.title.toLowerCase().contains(
              activeSlide.songTitle.toLowerCase(),
            );

      case ServiceCueType.scripture:
        if (displayState.contentType != ContentType.scripture ||
            displayState.activeScripture == null) {
          return false;
        }
        final activeVerse = displayState.activeScripture!;
        final ref = (cue.scriptureRef ?? cue.title).toLowerCase().trim();
        final activeRef = activeVerse.reference.toLowerCase().trim();
        if (ref.isEmpty || activeRef.isEmpty) return false;
        // Bidirectional prefix match on a reference boundary: a cue "John 3"
        // is live for "John 3:16" (chapter cue covering a verse), and "John
        // 3:16" is live for cue "John 3:16". Plain contains() was too loose —
        // "John 3:1" matched "1 John 3:10" style references and any cue text
        // embedded mid-reference, faking Live badges on unrelated verses.
        bool boundaryMatch(String prefix, String full) {
          if (!full.startsWith(prefix)) return false;
          return full.length == prefix.length ||
              !_refBoundary.hasMatch(
                full.substring(prefix.length, prefix.length + 1),
              );
        }
        return boundaryMatch(ref, activeRef) || boundaryMatch(activeRef, ref);

      case ServiceCueType.countdown:
        final cueCdId = cue.countdownId ?? 'cue_countdown_${cue.id}';
        // A cue delivered as a corner overlay is live while its timer runs,
        // even though the content type on air is still scripture/song. The
        // tray's LIVE badge must not go dark just because the service chose
        // the non-displacing delivery.
        final overlay = displayState.overlayTimer;
        if (overlay != null &&
            (overlay.id == cueCdId || overlay.title == cue.title)) {
          return true;
        }
        if (displayState.contentType != ContentType.countdown ||
            displayState.activeCountdown == null) {
          return false;
        }
        final activeCd = displayState.activeCountdown!;
        return activeCd.id == cueCdId || activeCd.title == cue.title;

      case ServiceCueType.media:
        if (displayState.contentType == ContentType.video) {
          return cue.mediaPath == displayState.activeVideoPath;
        }
        if (displayState.contentType == ContentType.photo) {
          return cue.mediaPath == displayState.activePhotoPath;
        }
        if (displayState.contentType == ContentType.media &&
            displayState.activeMedia != null) {
          return displayState.activeMedia!.id == cue.mediaId ||
              displayState.activeMedia!.title == cue.title;
        }
        return false;

      case ServiceCueType.logo:
        if (displayState.contentType != ContentType.logo) return false;
        final splash = displayState.churchSplash;

        // 1. Direct custom preset ID match
        final cueSplashId = cue.splashId;
        if (cueSplashId != null &&
            cueSplashId.isNotEmpty &&
            splash.id.isNotEmpty &&
            !cueSplashId.startsWith('tpl-')) {
          return splash.id == cueSplashId;
        }

        // 2. Name / Title match
        final cueTitle = cue.title.trim().toLowerCase();
        final splashName = splash.name.trim().toLowerCase();
        final nameMatches =
            cueTitle.isNotEmpty &&
            splashName.isNotEmpty &&
            (cueTitle == splashName ||
                cueTitle.contains(splashName) ||
                splashName.contains(cueTitle));

        // 3. Template style match
        final tplId = cue.logoTemplateId;
        final templateMatches =
            tplId == null ||
            tplId.isEmpty ||
            splash.template == tplId ||
            splash.id.contains(tplId) ||
            tplId.contains(splash.template);

        if (nameMatches) {
          return templateMatches;
        }

        // Fallback for default generic splash
        if (cueTitle == 'church splash' || cueTitle.isEmpty) {
          return templateMatches;
        }

        return false;

      case ServiceCueType.alert:
        return displayState.activeAlert != null &&
            displayState.activeAlert!.text == (cue.alertText ?? cue.title);

      case ServiceCueType.header:
        return displayState.contentType == ContentType.media &&
            displayState.activeMedia != null &&
            displayState.activeMedia!.id == 'cue_stage_${cue.id}';
    }
  }

  Future<void> _loadPlans() async {
    try {
      final db = AppDatabase.instance;
      await db.init();

      final prefs = await SharedPreferences.getInstance();
      _activePlanId = prefs.getString(_activePlanKey);

      _plans = db.getAllPlans();

      if (_plans.isEmpty) {
        DatabaseSeeder.seedDefaultServicePlans(db.db);
        _plans = db.getAllPlans();
      }

      if (_activePlanId == null || !_plans.any((p) => p.id == _activePlanId)) {
        _activePlanId = _plans.isNotEmpty ? _plans.first.id : null;
      }
    } catch (e) {
      Logger.error('Error loading service order plans from SQLite: $e');
      if (_plans.isEmpty) {
        _plans = DatabaseSeeder.buildDefaultServicePlans();
      }
    } finally {
      _isLoaded = true;
      notifyListeners();
    }
  }

  Future<void> _saveActivePlanPref() async {
    if (_activePlanId != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_activePlanKey, _activePlanId!);
    }
  }

  void selectPlan(String planId) {
    if (_activePlanId == planId) return;
    _activePlanId = planId;
    _activeCueIndex = 0;
    _saveActivePlanPref();
    notifyListeners();
  }

  Future<void> createPlan(ServicePlan plan) async {
    _plans.insert(0, plan);
    _activePlanId = plan.id;
    _activeCueIndex = 0;
    AppDatabase.instance.savePlan(plan);
    await _saveActivePlanPref();
    notifyListeners();
  }

  /// Adds a plan from another machine as a new local plan.
  ///
  /// The incoming id is deliberately discarded: a plan exported from this
  /// machine and imported back must not overwrite the original.
  Future<void> importPlan(ServicePlan plan) async {
    final now = DateTime.now();
    final base = now.millisecondsSinceEpoch;
    var id = 'plan_$base';
    var suffix = 0;
    while (_plans.any((existing) => existing.id == id)) {
      suffix++;
      id = 'plan_${base}_$suffix';
    }
    var cueIndex = 0;
    final cuePrefix = id.replaceFirst('plan_', '');
    final importedItems = plan.items
        .map(
          (cue) => cue.copyWith(
            // Cue ids are globally unique in the database. Reusing the
            // exported ids would overwrite the source plan's cues.
            id: 'cue_${cuePrefix}_${cueIndex++}',
          ),
        )
        .toList();
    final imported = plan.copyWith(
      id: id,
      title: plan.title.endsWith(' (Imported)')
          ? plan.title
          : '${plan.title} (Imported)',
      items: importedItems,
      createdAtEpochMs: base,
      updatedAtEpochMs: base,
    );
    await createPlan(imported);
  }

  Future<void> updatePlan(ServicePlan updated) async {
    final index = _plans.indexWhere((p) => p.id == updated.id);
    if (index != -1) {
      final modified = updated.copyWith(
        updatedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      );
      _plans[index] = modified;
      AppDatabase.instance.savePlan(modified);
      notifyListeners();
    }
  }

  Future<void> duplicatePlan(String planId) async {
    final existing = _plans.firstWhere(
      (p) => p.id == planId,
      orElse: () => _plans.first,
    );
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
    AppDatabase.instance.savePlan(duplicated);
    await _saveActivePlanPref();
    notifyListeners();
  }

  Future<void> deletePlan(String planId) async {
    if (_plans.length <= 1) {
      // Keep at least one plan, but remove the replaced one first so it does
      // not reappear after a restart.
      AppDatabase.instance.deletePlan(planId);
      final fresh = DatabaseSeeder.buildDefaultServicePlans().first;
      _plans = [fresh];
      _activePlanId = fresh.id;
      AppDatabase.instance.savePlan(fresh);
    } else {
      _plans.removeWhere((p) => p.id == planId);
      AppDatabase.instance.deletePlan(planId);
      if (_activePlanId == planId) {
        _activePlanId = _plans.first.id;
      }
    }
    _activeCueIndex = 0;
    await _saveActivePlanPref();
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
    final updatedItems = plan.items
        .map((i) => i.id == updated.id ? updated : i)
        .toList();
    await updatePlan(plan.copyWith(items: updatedItems));

    // If this cue is currently active and broadcasting live, immediately hot-sync changes to the live monitor
    final displaySync = DisplaySyncService.instance;
    if (displaySync.state.isLive && currentCue?.id == updated.id) {
      await fireCue(updated);
    }
  }

  /// Notes-only edit path for the inspector's per-keystroke text field.
  /// Updates memory immediately so anything rendering notes stays truthful,
  /// but the SQLite write and the live-projector hot-sync are debounced:
  /// this used to run the full [updateCue] (whole-plan persistence + cue
  /// re-fire) on every character typed.
  void updateCueNotes(String cueId, String notes) {
    final plan = activePlan;
    if (plan == null) return;
    final idx = plan.items.indexWhere((i) => i.id == cueId);
    if (idx == -1 || plan.items[idx].notes == notes) return;

    final updated = plan.items[idx].copyWith(notes: notes);
    final updatedItems = List<ServiceCueItem>.from(plan.items);
    updatedItems[idx] = updated;
    final planIdx = _plans.indexWhere((p) => p.id == plan.id);
    if (planIdx == -1) return;
    _plans[planIdx] = plan.copyWith(
      items: updatedItems,
      updatedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
    );
    notifyListeners();

    _notesPersistDebounce?.cancel();
    _notesPersistDebounce = Timer(_notesDebounce, () {
      final p = activePlan;
      if (p != null) AppDatabase.instance.savePlan(p);
    });

    // Only stage-header cues project the notes (as their subtitle fallback) —
    // re-firing any other live cue type just spams (or restarts!) the
    // projector without changing what's displayed.
    if (updated.type != ServiceCueType.header) return;
    _notesLiveSyncDebounce?.cancel();
    _notesLiveSyncDebounce = Timer(_notesDebounce, () {
      final displaySync = DisplaySyncService.instance;
      if (displaySync.state.isLive && currentCue?.id == updated.id) {
        fireCue(updated);
      }
    });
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

  /// Moves the cue at [from] to [to] within the active plan.
  ///
  /// Both indices are **post-removal** — exactly what
  /// `ReorderableListView.onReorderItem` reports. That callback already
  /// discounts the item being lifted, so do NOT pre-adjust [to] here.
  Future<void> moveCue(int from, int to) async {
    final plan = activePlan;
    if (plan == null) return;
    if (from < 0 || from >= plan.items.length) return;
    final clamped = to.clamp(0, plan.items.length - 1);
    if (from == clamped) return;
    final activeId = currentCue?.id;
    final items = List<ServiceCueItem>.from(plan.items);
    final item = items.removeAt(from);
    items.insert(clamped, item);
    if (activeId != null) {
      final newActiveIdx = items.indexWhere((i) => i.id == activeId);
      if (newActiveIdx != -1) {
        _activeCueIndex = newActiveIdx;
      }
    }
    await updatePlan(plan.copyWith(items: items));
  }

  /// Inserts a copy of [cueId] directly below it and returns the new id
  /// (null when there is no plan or no such cue).
  ///
  /// The copy is fresh work — completion is cleared — and carries a new id so
  /// the two rows stay independently editable/draggable. When the copy lands
  /// above the active cue, the active index shifts with it so the same cue
  /// stays current.
  Future<String?> duplicateCue(String cueId) async {
    final plan = activePlan;
    if (plan == null) return null;
    final idx = plan.items.indexWhere((i) => i.id == cueId);
    if (idx == -1) return null;

    final copy = plan.items[idx].copyWith(
      id: 'cue_${DateTime.now().microsecondsSinceEpoch}',
      isCompleted: false,
    );
    final items = List<ServiceCueItem>.from(plan.items)..insert(idx + 1, copy);
    if (idx < _activeCueIndex) _activeCueIndex++;
    await updatePlan(plan.copyWith(items: items));
    return copy.id;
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
  Future<void> fireCue(
    ServiceCueItem cue, {
    bool preview = false,
    bool rehearsal = false,
  }) async {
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
        final song = await songEngine.resolveForDisplay(
          songEngine.resolveSong(
            id: cue.songId,
            title: cue.title,
            fallbackArtist: cue.subtitle,
          ),
        );

        if (song.sections.isNotEmpty && song.sections.first.lines.isNotEmpty) {
          final firstSec = song.sections.first;
          displaySync.setLiveSongSlide(
            LiveSongSlidePayload.fromSection(
              song,
              firstSec,
              0,
              maxLinesPerSlide: displaySync.state.theme.slideLines,
            ),
          );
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
          targetEpoch =
              DateTime.now().millisecondsSinceEpoch +
              ((seconds > 0 ? seconds : 300) * 1000);
        }
        final countdown = CountdownItem(
          id: cue.countdownId ?? 'cue_countdown_${cue.id}',
          title: cue.title,
          subtitle: cue.subtitle.isNotEmpty
              ? cue.subtitle
              : 'Service Starting Soon',
          totalSeconds: seconds > 0 ? seconds : 300,
          isRunning: true,
          targetEpochMs: targetEpoch,
        );
        // `countdownOverlay: true` delivers the same cue as a corner timer
        // that leaves the current slide on screen, and
        // `countdownBindItem: true` scopes it to that slide.
        if (cue.payload['countdownOverlay'] == true) {
          displaySync.startOverlayTimer(
            countdown,
            bindToCurrentItem: cue.payload['countdownBindItem'] == true,
            // The item above already carries the preserved/new target, so this
            // re-fire must not restart the clock (same contract as the
            // full-screen path).
            autoStart: false,
          );
        } else {
          displaySync.setLiveCountdown(countdown);
        }
        break;

      case ServiceCueType.media:
        if (cue.mediaPath != null && cue.mediaPath!.isNotEmpty) {
          final path = cue.mediaPath!;
          final isVideo =
              path.endsWith('.mp4') ||
              path.endsWith('.mov') ||
              path.endsWith('.avi');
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

      case ServiceCueType.splash:
        final splashInfo = SplashTemplateStore.instance.resolveTemplate(
          cue.splashId?.isNotEmpty == true
              ? cue.splashId
              : cue.splashTemplateId,
          fallbackTitle: cue.title,
          fallbackSubtitle: cue.subtitle,
        );
        displaySync.updateChurchSplash(splashInfo);
        displaySync.showSplash();
        break;

      case ServiceCueType.header:
        final stageMedia = MediaItem(
          id: 'cue_stage_${cue.id}',
          title: cue.title,
          category: 'Stage Agenda',
          type: 'slide',
          titleText: cue.title,
          subtitleText: cue.subtitle.isNotEmpty
              ? cue.subtitle
              : (cue.notes.isNotEmpty
                    ? cue.notes
                    : (plan?.theme ?? 'Order of Service')),
        );
        displaySync.setLiveMedia(stageMedia);
        break;
    }
  }
}
