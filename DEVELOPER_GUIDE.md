# Rhema Architecture & Developer Guide

## 1. Core Principles
* **SSOT (Single Source of Truth)**: Never duplicate business logic, styling constants, or data mapping across files.
* **DRY (Don't Repeat Yourself)**: If a UI pattern or logic is used more than once, extract it into `lib/widgets/shared/` or `lib/widgets/glass/`.
* **Color Opacity Rule**: Always use `color.withAlpha(int 0-255)`. Avoid `withOpacity` or `withValues`.
* **Imports**: Import glass/shared UI components via the central barrel:
  ```dart
  import '../widgets/glass_widgets.dart';
  ```

---

## 2. Shared & Reusable Widgets Directory

| Widget | File Path | Use Case / When to Use |
| :--- | :--- | :--- |
| **`SectionLabel`** | `lib/widgets/shared/section_label.dart` | Header labels for deck panels, settings fields, & cards. Configurable `fontSize`, `fontWeight`, `letterSpacing`, and `isUppercase`. |
| **`LiveBadge` / `ArmedBadge`** | `lib/widgets/shared/live_badge.dart` | Status indicators for items currently on-air (`LiveBadge`) or cued/selected (`ArmedBadge`). |
| **`HoverBuilder`** | `lib/widgets/shared/hover_builder.dart` | Wrap interactive hover UI declaratively. Prevents boilerplate `StatefulWidget`s for simple hover states. |
| **`MediaEmptyState`** | `lib/widgets/shared/media_empty_state.dart` | Standardized empty placeholder when lists/grids (photos, videos, songs) have 0 items. |
| **`GlassSearchField`** | `lib/widgets/glass/glass_search_field.dart` | Reusable search input with built-in clear button and glass styling. |
| **`DebouncedSearchField`**| `lib/widgets/glass/glass_search_field.dart` | Search input with integrated timer debounce. Eliminates manual timer management in parent widgets. |
| **`GlassButton` / `GlassIconButton`** | `lib/widgets/glass/glass_button.dart` | Primary & secondary glassmorphic action buttons and icon buttons. |
| **`GlassMorphicCard`** | `lib/widgets/glass/glass_card.dart` | Premium frosted backdrop card container with preset styles (`standard`, `feature`, `compact`). |
| **`GlassSelect`** | `lib/widgets/glass/glass_select.dart` | Dropdown selector with glass popup styling. |
| **`GlassSegmentedControl`** | `lib/widgets/glass/glass_chip.dart` | Segmented tab pills for switching options (e.g. theme mode, view modes). |
| **`GlassChip`** | `lib/widgets/glass/glass_chip.dart` | Compact toggleable chip/badge buttons. |
| **`GlassModalShell`** | `lib/widgets/shared/glass_modal_shell.dart` | Standard modal dialog wrapper with frosted blur, ambient shadow, header pill, and footer action layout. |
| **`SongListTile`** | `lib/widgets/shared/song_list_tile.dart` | Song library item tile with active selection border, artist subtitle, and slide count pill. |
| **`PresetCardFooter`** | `lib/widgets/shared/preset_card_footer.dart` | Bottom action row for preset cards: broadcast status label + compact edit icon button. Use whenever a card needs a "Broadcasting Now / Click to Broadcast" footer with an edit trigger. |
| **`PresetCategoryTag`** | `lib/widgets/shared/preset_card_footer.dart` | Pill-shaped category/style tag for card headers. Accepts `color`, `label`, and optional `icon`. Used in `AlertPresetCard` and `CountdownPresetCard`. |
| **`InfoPill`** | `lib/widgets/shared/info_pill.dart` | Standard mini metadata badge for durations, loops, speeds, tags, and stats. Replaces raw `Container(padding, BoxDecoration)` pills. |
| **`DeckFab`** | `lib/widgets/shared/deck_fab.dart` | Floating action pill button for operator decks/views with hover glow and keyboard shortcut badge. |
| **`ScriptureSheetShell`** | `lib/widgets/shared/scripture_sheet_shell.dart` | Frosted-glass 60%-viewport bottom-sheet container with header row (icon + title + optional actions + close button). Use as the root widget inside `showModalBottomSheet` for scripture/transcript overlays. |
| **`HighlightedText`** | `lib/widgets/shared/highlighted_text.dart` | Renders text with query term matches highlighted via customizable `highlightStyle`. Used in search results across titles, artists, and lyrics. |

---

## 3. Model & Service Helpers (SSOT)

* **Icons & Colors for Alerts**:
  * Use `AlertItem.iconForName(alert.iconName)` (Material `IconData`).
  * Use `AlertItem.colorForStyle(alert.style)` (`Color`).
* **Duration Formatting**:
  * Use `formatDurationMs(ms)` from `models.dart` for all `HH:MM:SS` or `MM:SS` strings.
* **Display & Font Scaling**:
  * Use `DisplayThemeRenderer.getBaseFontSize()` & `getHeaderFontSize()`.
  * Use `DisplayThemeRenderer.getScriptureScale()` & `getSongScale()`.
  * Use `DisplayThemeRenderer.buildTransition()` for transitions.

---

## 4. Key Rules for New Code
1. **Do not redeclare raw `Text(...)` headers** in deck panels or settings modals — use `SectionLabel`.
2. **Do not create custom live/armed badge containers** — use `LiveBadge` or `ArmedBadge`.
3. **Do not create a `StatefulWidget` just for `onEnter`/`onExit` hover** — wrap with `HoverBuilder`.
4. **Do not duplicate font size calculation math** — route through `DisplayThemeRenderer`.
5. **Always use semantic theme tokens** (`context.colors.textPrimary`, `textSecondary`, `borderSubtle`, `divider`) instead of ad-hoc `isDark ? Colors.white : Colors.black`.
6. **Do not re-implement the preset card footer** — use `PresetCardFooter` (status label + edit button) and `PresetCategoryTag` (pill tag) for any new broadcast-preset cards.
7. **Do not create ad-hoc bottom-sheet shells** — use `ScriptureSheetShell` inside `showModalBottomSheet` for any scripture or transcript overlay.
8. **Do not redeclare floating action pill buttons** — use `DeckFab` for deck-level action buttons with shortcut badges.

---

## 5. Vendored Packages — DO NOT Blindly Upgrade

This project vendors third-party packages under `packages/` with local patches. They are wired in via `dependency_overrides` (or direct `path:` deps) in `pubspec.yaml` — **always read the comment block there before touching the dependency**.

| Package | Path | Why vendored |
| :--- | :--- | :--- |
| `desktop_multi_window` | `packages/desktop_multi_window` | Local additions: `window_set_bounds` / `window_set_fullscreen` for the TV projector sub-window (upstream can't run in sub-window engines). |
| `media_kit` 1.2.6 | `packages/media_kit` | Hot-restart crash fix, see below. |

### media_kit hot-restart crash fix (Flutter 3.38+)

* **Symptom**: on every **hot restart** in debug mode the app aborts with
  `runtime_entry.cc: error: Callback invoked after it has been deleted.` → "Lost connection to device".
* **Cause**: Flutter 3.38+ makes `NativeCallable` trampolines hard-crash when invoked after their isolate dies. media_kit's mpv event callback (`InitializerNativeCallable`) outlives the isolate during hot restart.
* **Fix applied**: upstream [media-kit PR #1352](https://github.com/media-kit/media-kit/pull/1352) patched into `packages/media_kit/lib/src/player/native/core/initializer.dart` — in debug mode (main isolate only) it falls back to the isolate-based initializer so callbacks can't outlive a restart. Release/profile builds keep the fast `NativeCallable` path.
* **Why vendored instead of upgrading**: the fix is merged upstream but **not yet published on pub.dev** (latest hosted release is still 1.2.6). A git `dependency_overrides` pin to the fix commit was tried first and abandoned because pub's full clone of the huge media-kit monorepo kept failing mid-transfer.
* **How to remove** once pub.dev ships a release > 1.2.6 containing PR #1352:
  1. Delete `packages/media_kit/`.
  2. Remove the `dependency_overrides:` block for `media_kit` from `pubspec.yaml`.
  3. Keep (or restore) the plain `media_kit: ^1.x` entry in `dependencies:`.
  4. `flutter pub get && flutter build windows --debug`, then hot restart (**R**) twice to confirm no crash.
* **Debug-mode caveat** (expected upstream behavior): debug builds can only hold ~7–8 concurrent players before freezing (isolate-based initializer limit). Irrelevant for our single projector player; release is unaffected.
* **Rule**: do not "helpfully" bump or replace this dependency without reading this section; also do not run `flutter pub upgrade --major-versions` blindly — it can silently drop the override resolution.

---

## 6. Codebase Analysis Tools

### Complexity with `scc`
```bash
# General LOC and complexity overview
scc lib/

# Sort files by lines of code to target large modules
scc --by-file --sort lines lib/
```

### Duplication Detection with `jscpd`
```bash
# Scan codebase for duplicate code blocks
npx jscpd ./lib --min-lines 15 --min-tokens 50 --ignore "**/*.g.dart,**/*.freezed.dart"
```
