#!/usr/bin/env python3
"""dedupe_worship_songs.py - find (and optionally merge) duplicate rows in the
shipped worship songs database.

This works on the SOURCE database that is uploaded to the `rhema-data-v1`
GitHub release, not on an install's own app-data copy. An app install can only
merge the rows the operator typed themselves; a duplicate baked into the
library has to be fixed here so every install gets it.

Usage:
  py scripts/dedupe_worship_songs.py                    # read-only report (default)
  py scripts/dedupe_worship_songs.py --table custom_songs
  py scripts/dedupe_worship_songs.py --include-title-only
  py scripts/dedupe_worship_songs.py --json report.json
  py scripts/dedupe_worship_songs.py --apply            # merge the reported groups

`--apply` rewrites the DB, so it also prints the release checklist that follows
(AGENTS.md section 3): VACUUM, MANIFEST hashes, app version stamp, upload.

Detection mirrors lib/services/song_duplicate_finder.dart, which is the single
source of truth for these rules and is what the in-app review screen uses. The
rules are duplicated here rather than shared because the app's finder is Dart
and this is the data-side tool; keep the two in step when either changes:

  * titles fold to lowercase alphanumerics with decorations ("(Live)"),
    punctuation, spaces and leading articles removed;
  * artists fold the same way, minus feature credits ("ft. ...");
  * lyrics fold line by line (lowercase alphanumerics), with "x3" multipliers
    expanded first, and a fingerprint shorter than 40 chars is ignored;
  * Title-only groups are NOT reported by default - the library legitimately
    shares common titles across artists (hundreds of "Glory"/"Holy" rows) -
    unless --include-title-only is passed.

Exit codes: 0 = no duplicates found, 1 = duplicates found (or applied),
2 = error.
"""

import argparse
import json
import os
import re
import sqlite3
import sys

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(SCRIPT_DIR)
DEFAULT_DB = os.path.join(PROJECT_ROOT, "assets", "data", "worship_songs.db")

MIN_LYRIC_FINGERPRINT = 40

DECORATIONS = re.compile(
    r"[\(\[]\s*(live|acoustic|remix|radio edit|studio|version|arrangement|"
    r"extended)[^\)\]]*[\)\]]",
    re.IGNORECASE,
)
NON_ALNUM = re.compile(r"[^a-z0-9 ]")
WHITESPACE = re.compile(r"\s+")
FEATURE_CREDIT = re.compile(r"\b(ft|feat|featuring)\.?\b.*$")
MULTIPLIER = re.compile(r"^(.*?)\s+x(\d+)\s*$")
LEADING_NOISE = ("the ", "a ", "an ")


def find_db(explicit):
    if explicit:
        if not os.path.isfile(explicit):
            raise SystemExit(f"error: db not found: {explicit}")
        return explicit
    if os.path.isfile(DEFAULT_DB):
        return DEFAULT_DB
    raise SystemExit(
        "error: worship_songs.db not found in assets/data/ "
        "(git-ignored by design). Fetch it first:\n"
        "  py scripts/fetch_data_assets.py"
    )


def normalize_title(title):
    s = DECORATIONS.sub(" ", (title or "").lower())
    s = s.replace("&", " and ")
    s = NON_ALNUM.sub(" ", s)
    s = WHITESPACE.sub(" ", s).strip()
    changed = True
    while changed:
        changed = False
        for noise in LEADING_NOISE:
            if s.startswith(noise) and len(s) > len(noise):
                s = s[len(noise):].strip()
                changed = True
    return s.replace(" ", "")


def normalize_artist(artist):
    s = FEATURE_CREDIT.sub("", (artist or "").lower())
    s = s.replace("&", " and ")
    s = NON_ALNUM.sub(" ", s)
    return WHITESPACE.sub(" ", s).strip()


def expand_lines(lines):
    out = []
    for line in lines:
        match = MULTIPLIER.match((line or "").strip())
        if match and int(match.group(2)) >= 2 and match.group(1).strip():
            out.extend([match.group(1).strip()] * int(match.group(2)))
        else:
            out.append(line)
    return out


def lyric_lines(sections):
    lines = []
    for section in sections or []:
        for line in expand_lines(section.get("lines") or []):
            if line and line.strip():
                lines.append(NON_ALNUM.sub(" ", line.lower()).strip())
    return lines


def lyric_fingerprint(sections):
    return "|".join(lyric_lines(sections))


def load_rows(conn, table):
    """Rows as dicts with a normalized shape (key column differs per table)."""
    if table not in ("songs", "custom_songs"):
        raise SystemExit(f"error: unknown table {table}")
    cols = {r[1] for r in conn.execute(f"PRAGMA table_info({table})")}
    key_col = "key" if "key" in cols else "musical_key"
    rows = []
    for row in conn.execute(
        f"SELECT id, title, artist, {key_col} AS song_key, "
        f"coalesce(sections_json, '[]') AS sections_json FROM {table}"
    ):
        try:
            sections = json.loads(row["sections_json"])
        except (TypeError, ValueError):
            sections = []
        rows.append(
            {
                "id": row["id"],
                "title": row["title"] or "",
                "artist": row["artist"] or "",
                "sections": sections,
                "lines": sum(len(s.get("lines") or []) for s in sections),
            }
        )
    return rows


def group_rows(rows, include_title_only=False):
    """Returns (groups, strengths). A group is a list of rows."""
    by_title = {}
    by_lyrics = {}
    for row in rows:
        title_key = normalize_title(row["title"])
        if title_key:
            by_title.setdefault(title_key, []).append(row)
        fingerprint = lyric_fingerprint(row["sections"])
        if len(fingerprint) >= MIN_LYRIC_FINGERPRINT:
            by_lyrics.setdefault(fingerprint, []).append(row)

    groups = []
    claimed = set()

    for songs in by_lyrics.values():
        if len(songs) < 2:
            continue
        identities = {
            (normalize_title(s["title"]), normalize_artist(s["artist"]))
            for s in songs
        }
        strength = "identical_copy" if len(identities) == 1 else "same_lyrics"
        groups.append((songs, strength))
        claimed.update(s["id"] for s in songs)

    for songs in by_title.values():
        if len(songs) < 2 or all(s["id"] in claimed for s in songs):
            continue
        artists = {normalize_artist(s["artist"]) for s in songs}
        lyrics = {lyric_fingerprint(s["sections"]) for s in songs}
        if len(lyrics) == 1 and len(artists) == 1:
            strength = "identical_copy"
        elif len(artists) == 1:
            strength = "same_title_artist"
        elif len(lyrics) == 1:
            strength = "same_lyrics"
        else:
            strength = "same_title"
            if not include_title_only:
                continue
        groups.append((songs, strength))
        claimed.update(s["id"] for s in songs)

    order = {
        "identical_copy": 0,
        "same_lyrics": 1,
        "same_title_artist": 2,
        "same_title": 3,
    }
    groups.sort(key=lambda g: (order[g[1]], -len(g[0])))
    return groups


def pick_keeper(songs):
    """Longest lyric wins; ties break on the lowest id (stable across runs)."""
    return sorted(songs, key=lambda s: (-s["lines"], s["id"]))[0]


def apply_merge(conn, table, groups):
    removed = 0
    for songs, _strength in groups:
        keeper = pick_keeper(songs)
        losers = [s for s in songs if s["id"] != keeper["id"]]
        if not losers:
            continue
        loser_ids = [s["id"] for s in losers]
        placeholders = ",".join("?" for _ in loser_ids)

        # Firing history follows the surviving row.
        usage = conn.execute(
            "SELECT coalesce(sum(use_count), 0) AS total, "
            "coalesce(max(last_used_at), 0) AS last "
            f"FROM song_usage WHERE song_id IN ({placeholders})",
            loser_ids,
        ).fetchone()
        if usage and usage["total"]:
            conn.execute(
                "INSERT INTO song_usage (song_id, use_count, last_used_at) "
                "VALUES (?, ?, ?) "
                "ON CONFLICT(song_id) DO UPDATE SET "
                "use_count = use_count + excluded.use_count, "
                "last_used_at = max(last_used_at, excluded.last_used_at);",
                [keeper["id"], usage["total"], usage["last"]],
            )
        conn.execute(
            f"DELETE FROM song_usage WHERE song_id IN ({placeholders})", loser_ids
        )
        conn.execute(f"DELETE FROM {table} WHERE id IN ({placeholders})", loser_ids)
        removed += len(loser_ids)

        # The app repopulates the precomputed lower-case columns on launch, so
        # nulling them here is enough - no FTS rebuild needed (the search join
        # drops FTS rows whose song no longer exists).
        if table == "songs":
            conn.execute(
                "UPDATE songs SET title_lower = NULL, artist_lower = NULL, "
                "lyrics_text_lower = NULL WHERE id = ?",
                [keeper["id"]],
            )
    return removed


def print_checklist(db_path):
    rel = os.path.relpath(db_path, PROJECT_ROOT).replace(os.sep, "/")
    print("\nNext steps (AGENTS.md section 3):")
    print("  1. VACUUM ran above; spot-check row counts with the app.")
    print(f"  2. Update sha256 + bytes for {rel} in assets/data/MANIFEST.json")
    print("  3. Bump the matching _k SongsDbVersion stamp in "
          "lib/services/song_engine.dart")
    print("  4. flutter analyze must be clean")
    print("  5. Commit + push, then:")
    print(f"     gh release upload rhema-data-v1 --clobber {rel}")
    print("  6. py scripts/fetch_data_assets.py --check")


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Find (and optionally merge) duplicate songs in "
        "assets/data/worship_songs.db."
    )
    parser.add_argument("--db", help="path to worship_songs.db")
    parser.add_argument(
        "--table",
        choices=("songs", "custom_songs", "all"),
        default="all",
        help="which table to scan (default: all)",
    )
    parser.add_argument(
        "--include-title-only",
        action="store_true",
        help="also report groups that only share a title (noisy)",
    )
    parser.add_argument(
        "--apply",
        action="store_true",
        help="merge the reported groups in place (destructive; run on the "
        "source DB before the release upload)",
    )
    parser.add_argument("--json", help="also write the report as JSON")
    args = parser.parse_args(argv)

    db_path = find_db(args.db)
    tables = ("songs", "custom_songs") if args.table == "all" else (args.table,)

    # Read-only unless we are actually applying: never let a report rewrite the
    # shipped asset's hash (AGENTS.md section 2).
    if args.apply:
        conn = sqlite3.connect(db_path)
    else:
        conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
    conn.row_factory = sqlite3.Row

    report = {}
    found = False
    try:
        for table in tables:
            rows = load_rows(conn, table)
            groups = group_rows(rows, include_title_only=args.include_title_only)
            report[table] = {
                "rows": len(rows),
                "groups": [
                    {
                        "strength": strength,
                        "keep": pick_keeper(songs)["id"],
                        "songs": [
                            {"id": s["id"], "title": s["title"], "artist": s["artist"]}
                            for s in songs
                        ],
                    }
                    for songs, strength in groups
                ],
            }
            print(f"\n{table}: {len(rows)} rows, {len(groups)} duplicate group(s)")
            for songs, strength in groups:
                found = True
                keeper = pick_keeper(songs)
                print(f"  [{strength}] keep: {keeper['title']} - {keeper['artist']}")
                for song in songs:
                    marker = "    keep " if song["id"] == keeper["id"] else "    drop "
                    print(
                        f"{marker}{song['title']} - {song['artist']} "
                        f"({song['lines']} lines, id={song['id']})"
                    )

        if args.apply and found:
            removed = 0
            for table in tables:
                groups = group_rows(
                    load_rows(conn, table),
                    include_title_only=args.include_title_only,
                )
                removed += apply_merge(conn, table, groups)
            conn.commit()
            conn.execute("VACUUM;")
            conn.commit()
            print(f"\nMerged: {removed} row(s) removed.")
            print_checklist(db_path)
    finally:
        conn.close()

    if args.json:
        with open(args.json, "w", encoding="utf-8") as handle:
            json.dump(report, handle, indent=2, ensure_ascii=False)
        print(f"\nJSON report written to {args.json}")

    if not found:
        print("\nNo duplicates found.")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
