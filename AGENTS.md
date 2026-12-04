# AGENTS.md — instructions for AI agents (and future chats) working on Chancel

## 1. Commit attribution — STRICTLY FORBIDDEN

**Never add AI attribution to commit messages, branches, tags, or any other
git metadata. This is non-negotiable.**

Forbidden in every form, including but not limited to:

- `Co-Authored-By: ...` trailers (yours or anyone else's)
- `Generated with <tool>` footer lines
- Robot/AI emoji (🤖 or similar) anywhere in a commit message
- `Assisted by ...`, `Made with ...`, tool sign-off blocks, or any equivalent
  phrasing — if a line exists to say an AI was involved, it does not belong

Commits are authored by the repository owner alone. The commit message
contains **only** the change description: subject line and explanatory body.
Nothing after the body. Ever.

If your tooling injects these lines automatically (templates, hooks,
post-commit rewrites), you must strip them before the commit is final —
either write the message with `-m` yourself or amend them out afterward.
Do not push and "clean it up later."

Follow the project's commit style: Conventional Commits (`feat:`, `fix:`, etc.).
Write messages as a readable title followed by an optional explanatory body,
separated by a blank line. Keep the title concise and reason-focused; use the
body to explain context or impact. Use bullets when the body covers multiple
distinct details.

```text
fix(songs): stop lyrics cache leaking on reload

Keep cache lifecycle local to the database instance.

- Clear in-memory cache before reloading from disk.
- Prevent stale lyric records surviving a database migration.
```

## 2. Large data assets — NEVER commit binaries to git

`assets/data/*.db`, `*.onnx`, `*.bin`, `strongs_interlinear/*.gz` (~306MB)
are git-ignored by design and live in the GitHub Release **`rhema-data-v1`**
(same pattern as mt5_publisher's `template.zip`). History was purged in
Sep 2026 to drop 400MB of blobs — do NOT reintroduce them (`git add -f` on
these files undoes that work).

- Before any build: `python3 scripts/fetch_data_assets.py` (Windows: `.\scripts\fetch_data_assets.ps1`)
- Verify only: `python3 scripts/fetch_data_assets.py --check`
- Hashes/sizes pinned in `assets/data/MANIFEST.json`; full flow in `assets/data/README.md`
- Small files (`bible_refs.json`, `vocab.txt`, `strongs_*.json`, fonts) stay in git
- **Never open an `assets/data/*.db` read-write** (tests, scripts, probes). Use
  `sqlite3.open(path, mode: OpenMode.readOnly)`. Read-write lets SQLite rewrite
  the file, silently changing its sha256 and failing `--check` for everyone.
  A read-only open still *creates* a 0-byte file if the path is wrong, so
  never point one at a non-existent path.

## 3. After regenerating any .db (checklist, in order)

1. `VACUUM` the sqlite file; confirm app still opens it (spot-check row counts)
2. Update `sha256` + `bytes` for that file in `assets/data/MANIFEST.json`
3. Bump the matching `_k*DbVersion` stamp in `lib/services/` (`song_engine.dart`,
   `bible_engine_dataset.dart`, `bible_engine_interlinear.dart`) so installs re-copy
4. `flutter analyze` must be clean
5. Commit + push, then `gh release upload rhema-data-v1 --clobber <file>`
   (or cut `rhema-data-v2` + bump MANIFEST's `release` field for breaking changes)
6. Re-run `fetch_data_assets.py --check` to confirm

## 4. Custom song lyrics standard

Every `custom_songs` row must match the song's **published** lyrics (verified
Sep 2026 audit: 167 ok / 110 corrected / 119 obscure kept as-is). When adding
or editing a song: search the web for `"<title>" "<artist>" lyrics`, compare
section by section, and never invent verses/bridges. If no reliable source
exists, leave the entry untouched and note it. Section JSON shape:
`[{name: "Verse 1"|"Chorus"|"Bridge"|..., lines: [...]}]`.

## 5. Linux desktop build (Ubuntu 24.04, Flutter stable)

System deps (one-time): `libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev
libsecret-1-dev libmpv-dev`. Then `flutter pub get && flutter build linux --release`.
If CMake fails with an install-to-`/usr/local` error, delete the stale
`build/linux` dir and rebuild. Install via `./scripts/install_linux.sh`
(user `~/.local` or `--system`); it handles bundle, hicolor icons, `.desktop`.

## 5b. Linux projection — why DisplayService does what it does (X11/GNOME)

All Linux-specific projection behavior lives in `lib/services/display_service.dart`,
is gated on `Platform.isLinux`, and exists to compensate for X11/GNOME (Mutter)
races that Windows simply does not have. Do not delete any of it because it
"looks redundant" — each piece maps to a real failure mode:

1. **Stable-topology rescans** (`_waitForStableDisplays`). On X11 the X server
   re-probes a newly plugged monitor asynchronously; `screen_retriever` can
   scan BEFORE xrandr finishes, so a single `getAllDisplays()` often misses the
   monitor. On Linux, `refreshDisplays()` scans up to 3× (400 ms apart) until
   two consecutive scans agree on the display set (ids + geometry, order- and
   shift-insensitive via `_sameTopology`). Bounded ~1 s worst case — the
   projector toggle never hangs. Windows takes the single-scan path untouched.
2. **Debounced post-event re-scan** (`onScreenEvent`). GNOME fires hot-plug
   events before geometry settles (often twice: connect + mode-set). After the
   immediate refresh, a 600 ms debounced re-scan reconciles the UI to the
   final state. Debounce collapses the connect+mode-set pair into one scan.
3. **Fullscreen placement re-assert** (`_positionSubWindow`). Known Mutter
   race: `set_bounds` → wait → `set_fullscreen` can still commit out of order
   under load, so fullscreen lands on the PRIMARY (or at stale coordinates
   when a mode-set changes the target's position mid-launch). On Linux, after
   fullscreen we re-resolve `_targetBounds`; if the target's geometry drifted
   more than 1 px we re-place and re-fullscreen once with fresh numbers
   (self-healing, single retry).
4. **No xrandr shelling — deliberate.** We never spawn `xrandr` or touch the
   user's display configuration: it fights the compositor (GNOME Settings
   reverts unknown changes), it's a no-op under Wayland, and "extend vs
   mirror" is the user's OS-level choice (GNOME calls extend "Join"; most
   distros default to extend with two monitors). Chancel places a borderless
   fullscreen window on the target display — compositor-correct on both X11
   and Wayland.

**Windows needs none of this** — hot-plug events and fullscreen placement are
coordinated by the OS window manager. All added work is behind
`Platform.isLinux` guards; don't let anyone "simplify" it away.

Related vendored surface: `packages/desktop_multi_window` provides
`window_set_bounds`/`window_set_fullscreen` (GTK move/resize + fullscreen) —
see §8 before touching it. The 400 ms move-before-fullscreen waits exist
because of the same Mutter race (comment: "Same Mutter race as TV init").

### 5c. Projector window uses the software renderer on Linux — on purpose

Each Flutter window gets its own `FlEngine` and therefore its own
`FlOpenGLManager`. On Linux the second engine's **platform** GL context often
cannot be made current (Mesa `driBindContext` fails because the share context is
already bound by that engine's raster thread → `EGL_BAD_ACCESS`; upstream
flutter#191775 / #194399). The embedder logs `Failed to setup compositor
shaders, unable to make OpenGL context current`, the compositor shader program
stays 0, and the projector window is **black while the operator window renders
fine**. This is not a Chancel layout/state bug.

Fix: the projector window's engine is created on the software renderer
(`FLUTTER_LINUX_RENDERER=software` + `enable_impeller = FALSE` for that engine
only), set from `display_service.dart` via
`WindowConfiguration(renderer: 'software')` and implemented in
`packages/desktop_multi_window/linux/multi_window_manager.cc`. The operator
window keeps the GPU renderer. Do not "optimise" the projector back to GL
without a machine where the second engine's GL context actually binds; users can
force either mode with `CHANCEL_PROJECTOR_RENDERER=opengl|software`.

## 6. Do not touch without reading the in-code comments first

- `pubspec.yaml` header: `media_kit` is vendored (`packages/media_kit`, hot-restart
  fix) + `media_kit_libs_linux` is REQUIRED (system libmpv segfaults at startup)
- App ID is `com.genesis.chancel` (Android, iOS/macOS, Linux, desktop files)
- Linux window icon lives in `linux/runner/my_application.cc`

## 7. Code rules — SSOT / DRY (was DEVELOPER_GUIDE.md, now merged)

- Never duplicate business logic, styling constants, or data mapping across
  files. UI/logic used more than once goes in `lib/widgets/shared/` or
  `lib/widgets/glass/` and is imported via the barrel:
  `import '../widgets/glass_widgets.dart';`
- Colors: always `color.withAlpha(0-255)` — never `withOpacity`/`withValues`.
- Theme: always semantic tokens (`context.colors.textPrimary`,
  `textSecondary`, `borderSubtle`, `divider`) — never ad-hoc
  `isDark ? Colors.white : Colors.black`.
- Do NOT redeclare: deck/settings headers → `SectionLabel`; live/armed
  badges → `LiveBadge`/`ArmedBadge`; hover state → `HoverBuilder` (never a
  `StatefulWidget` just for hover); font-size math → `DisplayThemeRenderer`
  (`getBaseFontSize`, `getHeaderFontSize`, `getScriptureScale`,
  `getSongScale`, `buildTransition`); preset card footers/tags →
  `PresetCardFooter`/`PresetCategoryTag`; bottom sheets →
  `ScriptureSheetShell`; deck action pills → `DeckFab`; durations →
  `formatDurationMs` from `models.dart`; alert icons/colors →
  `AlertItem.iconForName`/`colorForStyle`; empty lists → `MediaEmptyState`;
  search fields → `GlassSearchField`/`DebouncedSearchField`; dropdowns →
  `GlassSelect`; segmented pills/chips → `GlassSegmentedControl`/`GlassChip`;
  modals → `GlassModalShell`; query highlighting → `HighlightedText`.

## 8. Vendored packages — DO NOT blindly upgrade

`packages/` holds locally patched deps wired via `dependency_overrides`/path
deps (`desktop_multi_window`: projector `window_set_bounds`/`window_set_fullscreen`;
`media_kit` 1.2.6: hot-restart crash fix). Never bump/replace them or run
`flutter pub upgrade --major-versions` without reading the `pubspec.yaml`
comment block first.

- Symptom fixed: debug hot restart aborted with
  `runtime_entry.cc: error: Callback invoked after it has been deleted`
  (Flutter 3.38+ `NativeCallable` outliving the isolate; fix = upstream
  media-kit PR #1352 patched into
  `packages/media_kit/lib/src/player/native/core/initializer.dart`,
  debug-only isolate fallback).
- Un-vendor once pub.dev ships > 1.2.6 containing PR #1352: delete
  `packages/media_kit/`, drop the override, keep `media_kit: ^1.x`,
  `flutter pub get && flutter build windows --debug`, hot-restart twice.
  (Debug builds cap at ~7–8 concurrent players; release unaffected.)

## 9. Report format — short by default

End every task with exactly this, and nothing else:

- **Issue** — one sentence.
- **Fix** — one sentence; name the files.
- **Before → After** — one line each.
- **Notes** — only real caveats or limits, one line each.

No tables, no check-by-check narration, no re-explaining the request, no
restating the diff. Mention a check only when it failed or could not run.
Offer follow-ups as short prompt cards, never as paragraphs. If detail is
genuinely needed, write it to a file and link it.
