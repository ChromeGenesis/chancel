# AGENTS.md — instructions for AI agents (and future chats) working on Rhema

## 1. Large data assets — NEVER commit binaries to git

`assets/data/*.db`, `*.onnx`, `*.bin`, `strongs_interlinear/*.gz` (~306MB)
are git-ignored by design and live in the GitHub Release **`rhema-data-v1`**
(same pattern as mt5_publisher's `template.zip`). History was purged in
Sep 2026 to drop 400MB of blobs — do NOT reintroduce them (`git add -f` on
these files undoes that work).

- Before any build: `python3 scripts/fetch_data_assets.py` (Windows: `.\scripts\fetch_data_assets.ps1`)
- Verify only: `python3 scripts/fetch_data_assets.py --check`
- Hashes/sizes pinned in `assets/data/MANIFEST.json`; full flow in `assets/data/README.md`
- Small files (`bible_refs.json`, `vocab.txt`, `strongs_*.json`, fonts) stay in git

## 2. After regenerating any .db (checklist, in order)

1. `VACUUM` the sqlite file; confirm app still opens it (spot-check row counts)
2. Update `sha256` + `bytes` for that file in `assets/data/MANIFEST.json`
3. Bump the matching `_k*DbVersion` stamp in `lib/services/` (`song_engine.dart`,
   `bible_engine_dataset.dart`, `bible_engine_interlinear.dart`) so installs re-copy
4. `flutter analyze` must be clean
5. Commit + push, then `gh release upload rhema-data-v1 --clobber <file>`
   (or cut `rhema-data-v2` + bump MANIFEST's `release` field for breaking changes)
6. Re-run `fetch_data_assets.py --check` to confirm

## 3. Custom song lyrics standard

Every `custom_songs` row must match the song's **published** lyrics (verified
Sep 2026 audit: 167 ok / 110 corrected / 119 obscure kept as-is). When adding
or editing a song: search the web for `"<title>" "<artist>" lyrics`, compare
section by section, and never invent verses/bridges. If no reliable source
exists, leave the entry untouched and note it. Section JSON shape:
`[{name: "Verse 1"|"Chorus"|"Bridge"|..., lines: [...]}]`.

## 4. Linux desktop build (Ubuntu 24.04, Flutter stable)

System deps (one-time): `libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev
libsecret-1-dev libmpv-dev`. Then `flutter pub get && flutter build linux --release`.
If CMake fails with an install-to-`/usr/local` error, delete the stale
`build/linux` dir and rebuild. Install via `./scripts/install_linux.sh`
(user `~/.local` or `--system`); it handles bundle, hicolor icons, `.desktop`.

## 5. Do not touch without reading the in-code comments first

- `pubspec.yaml` header: `media_kit` is vendored (`packages/media_kit`, hot-restart
  fix) + `media_kit_libs_linux` is REQUIRED (system libmpv segfaults at startup)
- `DEVELOPER_GUIDE.md`: SSOT/DRY rules, shared-widget barrel, vendored packages
- App ID is `com.genesis.rhema` (Android, iOS/macOS, Linux, desktop files)
- Linux window icon lives in `linux/runner/my_application.cc`
