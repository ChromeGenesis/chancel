# Rhema Live Desktop (Flutter)

A high-performance Flutter desktop church presentation and sanctuary projection system with AI speech-to-text live citation detection, scripture lookup, worship lyrics presenter, and dual-window HDMI TV projection.

## Features
- **Operator Console**: Real-time control dashboard for scriptures, worship songs, lower thirds, and media.
- **TV/Projector Display**: Secondary fullscreen window for sanctuary projector / HDMI displays.
- **AI Live Scripture Detection**: Real-time microphone listening via Deepgram WebSocket API with Bible citation detection.
- **Offline Bible Search**: Fast offline Scripture engine with KJV translation database.
- **Dual Display Multi-Window Support**: Direct control of secondary window via `desktop_multi_window` and `window_manager`.
- **Extensions**: Install user-supplied song, lyrics and Bible-translation sources from a link, local file or registry. Rhema ships no bundled lyrics; content is cached locally on first use.

## Getting Started

### Prerequisites
- Flutter 3.44+ SDK
- Windows desktop development tools with C++ CMake

### Extensions

Rhema ships a metadata-only song catalog (titles and artists). Lyrics and additional songs come from extensions you install yourself.

- Ready-made registry: `https://raw.githubusercontent.com/ChromeGenesis/rhema-extensions/main/registry.json`
- Author guide: [`docs/EXTENSIONS.md`](docs/EXTENSIONS.md)
- Example packages and registry: [`examples/`](examples/)

### Running
```bash
# Install dependencies
flutter pub get

# Run on Windows desktop
flutter run -d windows
```

