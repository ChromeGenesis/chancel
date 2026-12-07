# Chancel Live Desktop (Flutter)

Church presentation and sanctuary projection software: scripture lookup,
worship lyrics, media decks, service order, AI speech-to-scripture detection,
and dual-window projector output.

## Features

- **Operator Console** — scriptures, songs, lower thirds, media and service order.
- **Projector / TV Display** — borderless fullscreen second window.
- **Offline Bible Search** — KJV and ASV ship in the app; other translations come from extensions.
- **Extensions** — add songs, lyrics and translations from a link, local file or registry. Content is cached locally on first use, then works offline.
- **AI Live Scripture Detection** — optional Deepgram key required.
- **Church Giving Slide** — optional bank transfer details (Nigerian NUBAN, US ACH or international IBAN), a QR code for your giving page, or a crypto wallet. This is congregation-facing, not a developer donation feature.

## Prerequisites

- Flutter stable (3.44+ recommended)
- Desktop build tools:
  - Linux: `libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev libsecret-1-dev libmpv-dev`, `python3-pil`
  - Windows: C++ CMake build tools
  - macOS: Xcode command line tools

## First build

The large databases are **not in git** and must be downloaded before the first build:

```bash
python3 scripts/fetch_data_assets.py   # Windows: .\scripts\fetch_data_assets.ps1
flutter pub get
flutter run -d linux                   # or windows / macos
```

Verify the assets at any time with `python3 scripts/fetch_data_assets.py --check`.

## Install (Linux)

```bash
flutter build linux --release
./scripts/install_linux.sh             # user install to ~/.local/lib/chancel
# or: ./scripts/install_linux.sh --system   (needs sudo)
```

The installer creates a launcher (`Chancel`) and hicolor icons. It installs the
bundle to its own prefix and does **not** touch the app's data directory.

Every platform icon is rendered from `scripts/app_icon.svg` and
`scripts/app_glyph.svg`. After changing either source, run
`python3 scripts/generate_app_icons.py` (needs cairosvg and Pillow).

## Settings you must provide

- **Deepgram API key** (Settings → Speech & AI Correction → Microphone & Speech) for live scripture detection.
- Optional transcript-correction endpoint/key.
- Optional **church giving details** (Settings → Church Giving) for your
  congregation's tithes and offerings: a Nigerian NUBAN, US ACH or
  international IBAN bank transfer (the default), a giving-page QR code, or
  a crypto wallet with its network.

The giving details belong to the church and are shown only on the giving
slide. They are not a way to donate to Chancel or its developer; Chancel does
not collect payments or developer donations in the app.

## Extensions

Chancel ships a metadata-only song catalog (titles and artists, no lyrics) and
public-domain KJV/ASV. Everything else comes from extensions.

- Ready-made registry: `https://chancel-extensions.web.app`
- Author guide: [`docs/EXTENSIONS.md`](docs/EXTENSIONS.md)
- Example packages: [`examples/`](examples/)

Add the registry URL in Settings → Extensions, install the extensions you want,
and enable them. Content downloads once and is cached locally.

### Adding songs to an extension (agent-friendly CLI)

`scripts/extension_songs.py` writes songs into an extension's *content* (not
the bundled library). It checks for an already-available title/artist in both
the `songs` and `lyrics` stores before writing:

```bash
# Pre-flight: does the extension already have it?
python3 scripts/extension_songs.py find chancel-lyrics --title "Song" --artist "Artist"

# Add from a JSON file (lyrics text with [Verse]/[Chorus] markers), then publish:
python3 scripts/extension_songs.py add chancel-lyrics --song-json /tmp/song.json \
  --repo ../chancel-extensions --both --sync
```

`--local` writes a private copy into the app's extension storage, `--repo DIR`
updates a repository working copy (content.json, extension.json and
registry.json checksums; this is the default), `--both` does both, and `--sync`
drops a marker the running app polls every 4 seconds to reload content.
Use `--force` only when deliberately replacing an existing entry.

## Data assets

See [`assets/data/README.md`](assets/data/README.md) for the asset list,
checksums and the `rhema-data-v1` release flow.

## License

The source code is MIT-licensed — see [`LICENSE`](LICENSE). Downloadable data
assets, fonts, vendored packages, the embedding model and extension content
have their own terms; see [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).
