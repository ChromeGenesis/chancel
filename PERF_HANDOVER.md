# Performance Optimization — Handover

## Location
- **Worktree:** `../rhema-perf-optimization`
- **Branch:** `perf/optimization`
- **Base commit:** `1c99700` (HEAD of main)
- **Status:** `flutter analyze` passes clean, 10 files modified + 1 new file

## What Was Done

### 1. State Generation Counter (IPC sync optimization)
**Files:** `lib/services/display_sync.dart`, `lib/main.dart`, `lib/screens/tv_display_screen.dart`

Added a monotonically increasing `_stateGeneration` counter to `DisplaySyncService` that bumps on every live-state mutation (`_commit`, `updateFromBroadcast`, `reloadFromStorage`, `updateVideoProgress`).

The main window IPC handler now returns `{state: {...}, generation: N}` instead of bare state JSON. The TV display poll stores `_lastKnownGeneration` and **skips deserialization entirely** when the counter hasn't changed. The push broadcast path (real-time sync) is untouched — zero latency regression.

### 2. Root-Prefix Index Map (Bible search optimization)
**File:** `lib/services/bible_engine_dataset.dart`

Added `_rootPrefixMaps` — a precomputed `Map<String, Map<String, List<String>>>` mapping `translation_code` → `stripped_root` → `list_of_index_word_keys`. Built once during `_ensureIndexed` via new `_buildRootPrefixMap()` helper.

`_postingsFor()` root-prefix fallback now does O(1) map lookup instead of scanning all inverted index keys (~tens of thousands of words). Falls back to old scan if prefix map isn't built yet.

### 3. TextStyle Cache SSOT (widget rebuild optimization)
**New file:** `lib/widgets/shared/text_style_cache.dart`
**Modified:** `lib/services/display_theme_renderer.dart`, `lib/widgets/shared/section_label.dart`, `lib/widgets/glass_widgets.dart`

Created `OutfitStyle.get()` and `MerriweatherStyle.get()` — cached `TextStyle` factories keyed by `(fontSize, fontWeight, color, height, letterSpacing)`. Eliminates repeated `GoogleFonts.outfit()` construction overhead.

Wired into `DisplayThemeRenderer.getTextStyle` (projector path) and `SectionLabel` (most reused widget). Exported via `glass_widgets.dart` barrel.

### 4. OperatorScreen Rebuild Scope Reduction
**Files:** `lib/screens/operator/operator_header.dart`, `lib/screens/operator/live_monitor_pane.dart`, `lib/screens/operator_screen.dart`

Converted `OperatorHeader` and `LiveMonitorPane` from `StatelessWidget` to `StatefulWidget` with their own `DisplaySyncService` listeners. Removed the parent `_onDisplaySyncUpdate` listener from `_OperatorScreenState`.

**Before:** Every `DisplaySyncService` change (video progress 250ms, volume, zoom) rebuilt the entire 3-panel operator screen (header + sidebar + center workspace + monitor).

**After:** Only header and monitor rebuild on display changes. Sidebar and center workspace (scriptures/songs/media) rebuild only on their own state changes.

## What's Left (Future Work)

### High Priority
- **Migrate remaining 190 `GoogleFonts.outfit()` calls to `OutfitStyle.get()`** — The cache infrastructure is in place. Each migration is a one-line swap:
  ```dart
  // Before:
  style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w500, color: colors.textPrimary)
  // After:
  style: OutfitStyle.get(fontSize: 12, fontWeight: FontWeight.w500, color: colors.textPrimary)
  ```
  Start with high-traffic files: `operator_header.dart`, `monitor_active_deck.dart`, `scriptures_view.dart`, `songs_view.dart`, `glass_select.dart`, `glass_button.dart`.

### Medium Priority
- **Throttle VU meter** — `DeepgramLiveService` calculates PCM amplitude on every audio chunk (~100ms). Throttle to 250ms intervals.
- **CSS gradient caching** — `CssGradientParser.parse()` could cache `BoxDecoration` results keyed by CSS input string.

### Low Priority
- **TV display poll interval** — Could increase from 1s to 5s now that the generation counter makes each poll essentially free. Not urgent.

## Key Architecture Notes
- No new dependencies added — all within existing `ChangeNotifier` + `setState` patterns
- The push broadcast path (`_broadcastToSubWindows`) is the real-time sync path and was not modified
- The poll path is a safety net for missed pushes — the generation counter optimization only affects this path
- `OperatorHeader` now owns its DisplaySync subscription; mic state (`isListening`, `audioLevel`) still comes from the parent `OperatorScreen`
- `LiveMonitorPane` now owns its DisplaySync subscription; `onPrevVerse`/`onNextVerse` still come from the parent
