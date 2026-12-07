#!/usr/bin/env python3
"""Add songs to Chancel extension CONTENT — designed for AI agents.

The app's authoring UI is deliberately thin. An agent can look up lyrics,
build a song JSON, and call this script with plain arguments:

    python3 scripts/extension_songs.py add chancel-lyrics \
        --song-json /tmp/new-song.json --both --repo ../chancel-extensions --sync

Song JSON shape (only title is required):
    {
      "title": "Song title",
      "artist": "Artist",
      "key": "G",
      "ccli": "",
      "category": "Hymn",
      "lyrics": "[Verse 1]\\nline one\\nline two\\n\\n[Chorus]\\n..."
    }
`sections` may be supplied instead of `lyrics`:
    "sections": [{"name": "Verse 1", "lines": ["line one", "line two"]}]

Destinations:
  --local        write into the running app's extension storage (private copy)
  --repo DIR     write into a repository working copy (content.json, extension.json,
                 registry.json with fresh checksums) — default when neither given
  --both         do both (recommended: repo is source of truth, local is usable now)
  --sync         touch a marker the running app watches to re-sync automatically

The script never modifies the bundled song library or an installed package's
manifest — only the extension's content pointer and checksums.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import sqlite3
import sys
import time
from pathlib import Path
from typing import Any

DEFAULT_APP_DIR = Path.home() / ".local/share/com.genesis.chancel/extensions"
SECTION_RE = re.compile(r"^\s*\[([^\]]+)\]\s*$")


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def load_json(path: Path) -> dict[str, Any]:
    with path.open("r", encoding="utf-8") as handle:
        return json.load(handle)


def write_json(path: Path, payload: Any) -> bytes:
    path.parent.mkdir(parents=True, exist_ok=True)
    data = json.dumps(payload, ensure_ascii=False, separators=(",", ":")).encode(
        "utf-8"
    )
    path.write_bytes(data)
    return data


def parse_lyrics(text: str) -> list[dict[str, Any]]:
    sections: list[dict[str, Any]] = []
    current: dict[str, Any] | None = None
    for raw in text.splitlines():
        match = SECTION_RE.match(raw)
        if match:
            current = {"name": match.group(1).strip(), "lines": []}
            sections.append(current)
        elif current is not None and raw.strip():
            current["lines"].append(raw.rstrip())
        elif raw.strip() and current is None:
            current = {"name": "Verse 1", "lines": []}
            sections.append(current)
            current["lines"].append(raw.rstrip())
    return sections


def lyric_text(sections: list[dict[str, Any]]) -> str:
    out: list[str] = []
    for section in sections:
        out.append(f"[{section['name']}]")
        out.extend(str(line) for line in section.get("lines", []))
        out.append("")
    return "\n".join(out).strip()


def normalize(value: str) -> str:
    return re.sub(r"[^\w]+", " ", value.lower(), flags=re.UNICODE).strip()


def extension_dir(app_dir: Path, ext_id: str) -> Path:
    return app_dir / "installed" / ext_id


def read_package(app_dir: Path, ext_id: str) -> dict[str, Any]:
    path = extension_dir(app_dir, ext_id) / "extension.json"
    if not path.exists():
        raise SystemExit(f"Extension {ext_id!r} is not installed at {path}")
    return load_json(path)


def read_state(app_dir: Path) -> dict[str, Any]:
    path = app_dir / "state.json"
    return load_json(path) if path.exists() else {"installed": [], "registries": []}


def content_from_cache(app_dir: Path, ext_id: str) -> dict[str, Any]:
    """Export the extension's current cache so additions never lose content."""
    db_path = app_dir / "cache" / f"{ext_id}.db"
    if not db_path.exists():
        raise SystemExit(f"No content cache for {ext_id!r} at {db_path}")
    connection = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
    try:
        songs = []
        for row in connection.execute(
            "SELECT id,title,artist,key,ccli,category,sections_json "
            "FROM songs ORDER BY id;"
        ):
            songs.append(
                {
                    "id": row[0],
                    "title": row[1],
                    "artist": row[2],
                    "key": row[3],
                    "ccli": row[4],
                    "category": row[5],
                    "sections": json.loads(row[6]),
                }
            )
        lyrics = [
            {"title": row[0], "artist": row[1], "text": row[2]}
            for row in connection.execute(
                "SELECT title_norm,artist_norm,text FROM lyrics "
                "ORDER BY title_norm,artist_norm;"
            )
        ]
        translations = []
        for row in connection.execute(
            "SELECT id,name,language,verses_json FROM translations ORDER BY id;"
        ):
            translations.append(
                {
                    "id": row[0],
                    "name": row[1],
                    "language": row[2],
                    "verses": json.loads(row[3]),
                }
            )
    finally:
        connection.close()
    return {"songs": songs, "lyrics": lyrics, "translations": translations}


def content_for(app_dir: Path, ext_id: str, local_dir: Path | None) -> dict[str, Any]:
    authored = (local_dir or app_dir / "authored" / ext_id) / "content.json"
    if authored.exists():
        return load_json(authored)
    return content_from_cache(app_dir, ext_id)


def find_existing(
    content: dict[str, Any], title: str, artist: str
) -> str | None:
    """Check EVERY place a song could already be available in this extension.

    Extension content has two stores: `songs` (library rows) and `lyrics`
    (text keyed by title/artist, including generic artist='' entries). An
    agent must not go scraping the web for lyrics the extension already has.
    """
    title_key, artist_key = normalize(title), normalize(artist)
    if not title_key:
        return None
    for row in content.get("songs", []):
        if (
            normalize(str(row.get("title", ""))) == title_key
            and normalize(str(row.get("artist", ""))) == artist_key
        ):
            return f"song:{row.get('id', '')}"
    for row in content.get("lyrics", []):
        if normalize(str(row.get("title", ""))) != title_key:
            continue
        row_artist = normalize(str(row.get("artist", "")))
        if row_artist == artist_key:
            return "lyrics:exact"
        if not row_artist:
            return "lyrics:generic"
    return None


def add_song(
    content: dict[str, Any], song: dict[str, Any], force: bool = False
) -> bool:
    title = str(song.get("title", "")).strip()
    if not title:
        raise SystemExit("Song needs a title")
    artist = str(song.get("artist", "")).strip()
    sections = song.get("sections")
    if not sections:
        sections = parse_lyrics(str(song.get("lyrics", "")))
    if not sections:
        raise SystemExit("Song needs lyrics (or sections)")

    existing = find_existing(content, title, artist)
    if existing and not force:
        print(f"ALREADY AVAILABLE ({existing}) — nothing changed.")
        return False
    if existing and force:
        print(f"Replacing existing entry ({existing}).")
        title_key, artist_key = normalize(title), normalize(artist)
        content["songs"] = [
            row
            for row in content.get("songs", [])
            if not (
                normalize(str(row.get("title", ""))) == title_key
                and normalize(str(row.get("artist", ""))) == artist_key
            )
        ]
        content["lyrics"] = [
            row
            for row in content.get("lyrics", [])
            if not (
                normalize(str(row.get("title", ""))) == title_key
                and normalize(str(row.get("artist", ""))) in {artist_key, ""}
            )
        ]

    songs = content.setdefault("songs", [])
    lyrics = content.setdefault("lyrics", [])
    title_key, artist_key = normalize(title), normalize(artist)

    song_id = str(song.get("id") or f"local_{title_key}_{artist_key}").replace(
        ":", "_"
    )
    songs.append(
        {
            "id": song_id,
            "title": title,
            "artist": artist,
            "key": str(song.get("key", "C")),
            "ccli": str(song.get("ccli", "")),
            "category": str(song.get("category", "Hymn")),
            "sections": sections,
        }
    )
    if not any(
        row.get("title") == title_key and row.get("artist") == artist_key
        for row in lyrics
    ):
        lyrics.append(
            {
                "title": title_key,
                "artist": artist_key,
                "text": lyric_text(sections),
            }
        )
    return True


def write_local(
    app_dir: Path,
    ext_id: str,
    package: dict[str, Any],
    content_data: bytes,
    checksum: str,
) -> Path:
    """Install a local file-source package and update state.json in place."""
    working = app_dir / "authored" / ext_id
    working.mkdir(parents=True, exist_ok=True)
    content_path = working / "content.json"
    content_path.write_bytes(content_data)

    source = dict(package.get("source", {}))
    source.update(
        {
            "kind": "file",
            "path": str(content_path),
            "url": str(content_path),
            "version": f"{source.get('version', '1')}-local-{int(time.time())}",
            "checksum": checksum,
        }
    )
    local_package = {"manifest": package["manifest"], "source": source}
    package_bytes = json.dumps(
        local_package, ensure_ascii=False, separators=(",", ":")
    ).encode("utf-8")
    package_path = working / "extension.json"
    package_path.write_bytes(package_bytes)

    installed_path = extension_dir(app_dir, ext_id) / "extension.json"
    installed_path.parent.mkdir(parents=True, exist_ok=True)
    installed_path.write_bytes(package_bytes)

    state = read_state(app_dir)
    for item in state.get("installed", []):
        if item.get("manifest", {}).get("id") == ext_id:
            item["source"] = source
            item["sha256"] = sha256_bytes(package_bytes)
            break
    write_json(app_dir / "state.json", state)
    return content_path


def write_repo(repo: Path, ext_id: str, package: dict[str, Any], content_data: bytes, checksum: str) -> Path:
    repo.mkdir(parents=True, exist_ok=True)
    content_path = repo / "content.json"
    content_path.write_bytes(content_data)

    source = dict(package.get("source", {}))
    source["checksum"] = checksum
    package_path = repo / "extension.json"
    updated = dict(package)
    updated["source"] = source
    write_json(package_path, updated)

    registry_path = repo / "registry.json"
    if registry_path.exists():
        registry = load_json(registry_path)
        for entry in registry.get("entries", []):
            manifest = entry.get("manifest", entry)
            if manifest.get("id") == ext_id:
                entry["sha256"] = checksum
        write_json(registry_path, registry)
    return content_path


def command_add(args: argparse.Namespace) -> None:
    app_dir = Path(args.app_dir).expanduser()
    package = read_package(app_dir, args.ext_id)
    target = Path(args.repo).expanduser() if args.repo else None
    content = content_for(app_dir, args.ext_id, target if args.repo else None)

    song: dict[str, Any] = {}
    if args.song_json:
        song.update(load_json(Path(args.song_json).expanduser()))
    if args.title:
        song["title"] = args.title
    if args.artist:
        song["artist"] = args.artist
    if args.key:
        song["key"] = args.key
    if args.lyrics_file:
        song["lyrics"] = Path(args.lyrics_file).expanduser().read_text("utf-8")
    if args.lyrics:
        song["lyrics"] = args.lyrics

    added = add_song(content, song, force=args.force)
    if not added:
        return

    content_data = json.dumps(
        content, ensure_ascii=False, separators=(",", ":")
    ).encode("utf-8")
    checksum = sha256_bytes(content_data)

    use_local = args.local or args.both
    use_repo = args.repo or args.both
    if not use_local and not use_repo:
        use_repo = True

    if use_local:
        path = write_local(app_dir, args.ext_id, package, content_data, checksum)
        print(f"LOCAL  {path}")
    if use_repo:
        if not target:
            raise SystemExit("--repo DIR is required for repository mode")
        path = write_repo(target, args.ext_id, package, content_data, checksum)
        print(f"REPO   {path}")
    print(f"CHECK  sha256={checksum}")
    if args.sync:
        marker = app_dir / f"resync.{args.ext_id}"
        marker.write_text(str(int(time.time())), encoding="utf-8")
        print(f"SYNC   marker written: {marker}")


def command_find(args: argparse.Namespace) -> None:
    """Check availability without writing anything (agent pre-flight)."""
    app_dir = Path(args.app_dir).expanduser()
    target = Path(args.repo).expanduser() if args.repo else None
    content = content_for(app_dir, args.ext_id, target if args.repo else None)
    found = find_existing(content, args.title, args.artist or "")
    if found:
        print(f"AVAILABLE {found}")
        return
    print("NOT FOUND")
    raise SystemExit(2)


def command_list(args: argparse.Namespace) -> None:
    app_dir = Path(args.app_dir).expanduser()
    target = Path(args.repo).expanduser() if args.repo else None
    content = content_for(app_dir, args.ext_id, target if args.repo else None)
    for row in content.get("songs", []):
        print(f"{row['id']}\t{row['title']}\t{row.get('artist', '')}")
    print(f"# {len(content.get('songs', []))} songs", file=sys.stderr)


def command_check(args: argparse.Namespace) -> None:
    app_dir = Path(args.app_dir).expanduser()
    target = Path(args.repo).expanduser() if args.repo else None
    package_path = (
        target / "extension.json" if target else extension_dir(app_dir, args.ext_id) / "extension.json"
    )
    package = load_json(package_path)
    expected = package.get("source", {}).get("checksum", "")
    authored = (target or app_dir / "authored" / args.ext_id) / "content.json"
    if not authored.exists():
        raise SystemExit(f"No content file at {authored}")
    actual = sha256_bytes(authored.read_bytes())
    print(f"expected={expected}\nactual={actual}")
    raise SystemExit(0 if expected == actual else 1)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app-dir", default=str(DEFAULT_APP_DIR))
    sub = parser.add_subparsers(dest="command", required=True)

    add = sub.add_parser("add", help="add one song to extension content")
    add.add_argument("ext_id", help="installed extension id")
    add.add_argument("--song-json", help="path to a song JSON file")
    add.add_argument("--title")
    add.add_argument("--artist")
    add.add_argument("--key")
    add.add_argument("--lyrics-file")
    add.add_argument("--lyrics", help="lyrics text inline (use \\n for newlines)")
    add.add_argument("--local", action="store_true")
    add.add_argument("--repo", help="repository working copy directory")
    add.add_argument("--both", action="store_true")
    add.add_argument("--sync", action="store_true", help="trigger a live app re-sync")
    add.add_argument(
        "--force", action="store_true", help="replace an already available entry"
    )
    add.set_defaults(func=command_add)

    find = sub.add_parser("find", help="check whether a song is already available")
    find.add_argument("ext_id")
    find.add_argument("--title", required=True)
    find.add_argument("--artist", default="")
    find.add_argument("--repo")
    find.set_defaults(func=command_find)

    listing = sub.add_parser("list", help="list songs in extension content")
    listing.add_argument("ext_id")
    listing.add_argument("--repo")
    listing.set_defaults(func=command_list)

    check = sub.add_parser("check", help="verify content checksum")
    check.add_argument("ext_id")
    check.add_argument("--repo")
    check.set_defaults(func=command_check)

    args = parser.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
