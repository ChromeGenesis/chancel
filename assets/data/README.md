# Chancel data assets — NOT in git (large binaries)

These files are downloaded from the GitHub Release **`rhema-data-v1`**,
not stored in git (same pattern as `mt5_publisher`'s `template.zip`):

| File | Size | Source |
|------|------|--------|
| `assets/data/bible_translations.db` | ~49 MB | Release `rhema-data-v1` |
| `assets/data/bible_strongs.db` | ~83 MB | Release `rhema-data-v1` |
| `assets/data/worship_songs.db` | ~34 MB | Release `rhema-data-v1` |
| `assets/data/model_quantized.onnx` | ~34 MB | Release `rhema-data-v1` |
| `assets/data/bible_vectors.bin` | ~24 MB | Release `rhema-data-v1` |
| `assets/data/strongs_interlinear/interlinear.json.gz` | ~12 MB | Release `rhema-data-v1` |

Small files (`bible_refs.json`, `vocab.txt`, `strongs_greek.json`,
`strongs_hebrew.json`, fonts) stay in git.

## Before every build (Linux / macOS / Windows)

```bash
python3 scripts/fetch_data_assets.py
# Windows PowerShell alternative:
#   .\scripts\fetch_data_assets.ps1
```

Verify only:

```bash
python3 scripts/fetch_data_assets.py --check
```

The Dart code is unchanged — files land in `assets/data/` before
`flutter build`, so `rootBundle.load(AppAssets.*)` keeps working.
`MANIFEST.json` pins exact sha256 hashes; the fetch script verifies them.

## Rebuilding the source DBs

* `bible_strongs.db` ← `scripts/import_strongs.py` (reads the
  `strongs_interlinear/*.json` sources + `bible_translations.db`)
* After regenerating any DB: update `MANIFEST.json` hashes, upload the new
  file to the `rhema-data-v1` release (or cut a `rhema-data-v2` and bump
  `MANIFEST.json`'s `release` field), and bump the corresponding
  `_k*DbVersion` stamp constant in `lib/services/`.
