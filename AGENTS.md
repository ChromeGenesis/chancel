# AGENTS.md — Rhema Live Desktop

Flutter Windows desktop church-projection app: operator console + dual-window HDMI projector output, AI speech-to-text scripture detection (Deepgram), offline KJV Bible engine (SQLite FTS5 + vector search), songs/media/countdowns/alerts.

## Commands

```bash
flutter pub get
flutter run -d windows        # run the app
flutter analyze               # lint — keep this clean
flutter build windows --debug # verify a build after dependency changes
```

- **Do NOT run `dart format`** — the repo is intentionally not format-clean (untouched files fail the check). Match the surrounding hand style.
- No `test/` directory exists; the user prefers fixes verified by hand in the running app. Don't recreate widget tests unless asked.

## Read first

- **`DEVELOPER_GUIDE.md`** — SSOT/DRY rules, shared-widget catalogue (`lib/widgets/shared/`, `lib/widgets/glass/`), vendored-package rules. Import glass/shared UI via the barrel `import '../widgets/glass_widgets.dart';`.
- **`todo.md`** — feature backlog and fixed known issues; check before "inventing" features.
- **`pubspec.yaml`** dependency comments — before touching dependencies.

## Architecture boundaries

- **State sync (SSOT)**: `lib/services/display_sync.dart` — `DisplaySyncService.instance` holds the single `DisplayState`. Operator mutates it; the TV sub-window polls the cheap integer `stateGeneration` counter instead of re-serializing JSON. Rehearsal/preview mode writes to a separate `_previewState` so the projector is untouched.
- **Dual window**: TV projector is a second engine via **vendored** `desktop_multi_window` (local `window_set_bounds`/`window_set_fullscreen` additions). Never replace it with the hosted package.
- **TV renderers** (`lib/screens/tv/tv_*_render.dart`) render the actual projector output — treat their geometry as sacred. `tv_display_screen.dart` already wraps content in overflow-safe FittedBoxes.
- **Live Monitor preview** (`lib/screens/operator/monitor/monitor_screen_preview.dart` + `live_monitor_pane.dart`) mirrors the projector by rendering on a **720×405 stage (0.375× of 1920×1080)** inside nested FittedBoxes: dense content (scripture/song) uses `BoxFit.scaleDown` (shrink-only), sparse content (splash/countdown/media) uses `BoxFit.contain` with projector-scale metrics. Keep this model if editing; an inner FittedBox makes RenderFlex overflow structurally impossible.
- **Fonts**: all projector font sizing goes through `DisplayThemeRenderer` (`getBaseFontSize`, `getHeaderFontSize`, `getScriptureScale`, `getSongScale`, `buildTransition`). Never re-derive the math or call `GoogleFonts.*` directly — route through the caches in `lib/widgets/shared/text_style_cache.dart`.

## Hard rules

- Color opacity: **`color.withAlpha(0-255)` only** — never `withOpacity`/`withValues`.
- Semantic theme tokens (`context.colors.textPrimary` etc.), not `isDark ? ... : ...`.
- Reuse shared widgets (SectionLabel, LiveBadge, HoverBuilder, GlassModalShell, DeckFab, PresetCardFooter…) — see the catalogue in DEVELOPER_GUIDE.md before building any new panel/modal/badge/pill.

## Vendored packages — do not upgrade

`packages/media_kit` (hot-restart crash fix for Flutter 3.38+, upstream PR #1352 not yet published) and `packages/desktop_multi_window` are wired via `dependency_overrides:` / `path:` in pubspec.yaml. Don't bump, don't run `flutter pub upgrade --major-versions`. Removal steps are documented in DEVELOPER_GUIDE.md §5.

## Performance invariants (do not regress)

- Bible/semantic search runs in a **persistent background isolate** (`bible_engine_isolate.dart`) with a pre-warmed index; never run sync inference or FTS queries on the UI thread.
- TV sub-window detects state changes via the `stateGeneration` int poll, not payload diffs.
- Text styles are cached (`text_style_cache.dart`); don't construct styles inline in build methods of hot paths.
