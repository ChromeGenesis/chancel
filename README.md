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

- **Deepgram API key** (Settings → Microphone & Speech) for live scripture detection.
- Optional transcript-correction endpoint/key.
- Optional support/donation link (Settings → Extensions → Support).

## Extensions

Chancel ships a metadata-only song catalog (titles and artists, no lyrics) and
public-domain KJV/ASV. Everything else comes from extensions.

- Ready-made registry: `https://rhema-extensions.web.app`
- Author guide: [`docs/EXTENSIONS.md`](docs/EXTENSIONS.md)
- Example packages: [`examples/`](examples/)

Add the registry URL in Settings → Extensions, install the extensions you want,
and enable them. Content downloads once and is cached locally.

## Data assets

See [`assets/data/README.md`](assets/data/README.md) for the asset list,
checksums and the `rhema-data-v1` release flow.

## License

The source code is MIT-licensed — see [`LICENSE`](LICENSE). Downloadable data
assets, fonts, vendored packages, the embedding model and extension content
have their own terms; see [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).
