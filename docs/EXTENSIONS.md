# Chancel extensions

An extension is a small JSON file that points to content hosted elsewhere. It
never ships the content itself and never executes code. Chancel downloads the
content once into a private SQLite cache with an FTS index; only the rows a
query needs are loaded into memory.

## Package

```json
{
  "manifest": {
    "id": "my-songs",
    "name": "My Song Pack",
    "version": "1.0.0",
    "author": "Your name",
    "description": "What this extension supplies",
    "capabilities": ["song_provider"],
    "permissions": { "network": ["example.com"] },
    "minAppVersion": "1.0.0"
  },
  "source": {
    "kind": "url",
    "url": "https://example.com/chancel/songs.json",
    "version": "1",
    "checksum": ""
  }
}
```

- `id`: lowercase letters, digits, `-` or `_`; must start with a letter or digit; max 64 characters.
- `capabilities`: one or more of `song_provider`, `lyrics_provider`, `scripture_provider`.
- `permissions.network`: hosts the content URL is allowed to use. Empty means unrestricted; `*.example.com` is allowed.
- `source.kind`: `url` (http/https) or `asset` (a bundled asset path).
- `source.version`: bump it to force a re-download after content changes.
- `source.checksum`: optional sha256 of the content file; when set, it is enforced.
- Package file: **max 256 KB**. Anything larger will be rejected.

## Content file

One JSON object with any of these arrays:

```json
{
  "songs": [
    {
      "id": "unique-within-extension",
      "title": "Song title",
      "artist": "Artist or author",
      "key": "C",
      "ccli": "",
      "category": "Hymn",
      "sections": [
        { "name": "Verse 1", "lines": ["Line one", "Line two"] }
      ]
    }
  ],
  "lyrics": [
    { "title": "Song title", "artist": "Artist", "text": "[Verse 1]\nLine one" }
  ],
  "translations": [
    {
      "id": "MYVERSION",
      "name": "My Version",
      "language": "en",
      "verses": [
        { "book": 1, "chapter": 1, "verse": 1, "text": "Verse text." }
      ]
    }
  ]
}
```

Limits (keep an extension focused — split large collections into several):

| Item | Limit |
| --- | --- |
| Content file | 64 MB (enforced) |
| Songs per extension | 20,000 |
| Lyrics entries | 20,000 |
| Translations | 10 |
| Verses per translation | 100,000 |
| Song/lyrics id | 128 characters |
| Title / artist | 200 characters |
| Sections per song | 200 |
| Lines per section | 500 |
| Characters per line | 500 |
| Lyrics text per entry | 200 KB |

`book` is the 1-based Bible book index, `chapter` and `verse` are numbers.

## How installs work

1. User pastes a package URL, chooses a local file, or installs from a registry.
2. Chancel verifies the package checksum (when the registry supplies one), reads the manifest, and saves only the package file.
3. Content is fetched in the background on install and on app start. Search never waits on a download.
4. Changing `source.version` or `source.checksum` invalidates the cache and triggers one update.
5. Disable, reorder or uninstall from Settings → Extensions. Uninstall deletes the package and its cache.

## Updates

Chancel compares each installed package with its registry entry. A different
package `sha256` means the publisher shipped new content. Checks run at launch,
every six hours while the app stays open, and when Settings → Extensions opens
(throttled). Detection only reads the small registry file; no content downloads
until an update is applied.

- `Automatic updates` (on by default) downloads new content in the background.
  The settings gear shows a small ring while content is downloading and a dot
  when an update is waiting.
- Turning it off leaves the update available on the package card and under
  Installed, with an Update button.
- Applying an update writes only added, changed and removed rows into the
  existing cache. Unchanged songs, lyrics and verses are not re-indexed, so an
  additions-only release costs the new rows rather than the whole library.
- The library reloads when the update finishes; the app does not restart.
- If an update fails, the previous cache stays usable and the card offers
  Retry.

## Lyric-only songs

A `lyrics` entry does not have to belong to a bundled song. When its
title/artist pair matches no song in the library, Chancel treats the entry as a
whole song that the extension supplies:

- It is not added silently. The Songs screen shows an offer ("Chancel Lyrics
  has 534 new songs not in your library") with **Add all** / **Not now**, and
  the extension card in Settings keeps the same offer.
- Accepting writes the choice to `extensions/library.json`, so it survives
  restarts and content updates. Declining silences that content revision; the
  next released revision is offered again.
- Accepted entries behave like any other song: they are searchable, selectable
  and their text loads on demand.

This means an author can add a song with only a `lyrics` entry (title, artist,
sectioned text) and the operator still gets it, without the app flooding a
library with a whole lyrics pack unasked.

## Search

Every song search surface — the Songs screen, service-order song picker, and
companion app — calls `SongEngine.searchSongsAsync`. Do not query the worker,
the extension cache, or the bundled database directly; doing so bypasses one or
more of these sources and is how a lyric phrase can work in one place and
return nothing in another.

- Bundled catalog rows are metadata-only. Their lyrics live in the extension
  cache, which keeps a `lyrics_fts` index updated by SQLite triggers on every
  insert, update and delete.
- A lyric-text hit is mapped back to a bundled or custom song by normalized
  title + artist, then hydrated with the extension text before ranking. This is
  what makes a phrase search return the song that owns it.
- An extension song row with empty `sections` falls back to its matching
  lyrics entry when opened, so a metadata-only row never shows a blank lyric
  view.
- Lyric-only entries remain gated by the offer flow; search does not bypass it.
- The cache schema check requires the lyrics FTS table and its triggers. A
  cache from an older build is rebuilt once rather than searched half-indexed.

## Registry

A registry is a JSON file with an `entries` array. Each entry includes the
package URL, its sha256, and the manifest:

```json
{
  "entries": [
    {
      "url": "https://example.com/chancel/my-songs.json",
      "sha256": "<sha256 of the package file>",
      "manifest": {
        "id": "my-songs",
        "name": "My Song Pack",
        "version": "1.0.0",
        "capabilities": ["song_provider"]
      }
    }
  ]
}
```

Users add a GitHub repo URL or a hosting root URL in Settings → Extensions —
Chancel resolves `registry.json` automatically. The ready-made registry is:

`https://chancel-extensions.web.app`

These all work:
- `https://github.com/owner/repo` (resolves `main/registry.json`)
- `https://github.com/owner/repo/tree/dev` (resolves `dev/registry.json`)
- `https://my-project.web.app` (resolves `/registry.json`)
- `https://example.com/registry.json` (used as-is)

## Examples and testing

Working examples are in `examples/extensions/` and `examples/registry.json`.

```bash
flutter test test/extension_service_test.dart
```

That test serves a real package and content file over a local HTTP server and
covers install, checksum verification, background caching, search, lyrics,
translations, enable/disable and uninstall.
