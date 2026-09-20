#!/usr/bin/env python3
"""search_songs.py - search the worship songs DB without launching the app.

Usage:
  py scripts/search_songs.py "out of my belly"              # title/artist match in custom_songs
  py scripts/search_songs.py "prospa" --artist              # artist only
  py scripts/search_songs.py "rivers of living water" --lyrics
  py scripts/search_songs.py "amazing grace" --table all    # custom_songs + songs
  py scripts/search_songs.py "amazing grace" --show         # also print sections/lyrics
  py scripts/search_songs.py "" --count                     # how many rows per table

 matching is case-insensitive; multi-word queries match when ALL words appear
 (in any order) across title+artist, or in lyrics with --lyrics.

Exit code 0 = at least one match, 1 = no match, 2 = error (so you can use it
in scripts: `py scripts/search_songs.py "x" --quiet && echo PRESENT`).
"""

import argparse
import json
import os
import sqlite3
import sys

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(SCRIPT_DIR)
DEFAULT_DB = os.path.join(PROJECT_ROOT, "assets", "data", "worship_songs.db")

TABLES = ("custom_songs", "songs")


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


def table_exists(con, table):
    row = con.execute(
        "SELECT 1 FROM sqlite_master WHERE type='table' AND name=?", (table,)
    ).fetchone()
    return row is not None


def build_clauses(words, artist_only, lyrics):
    """Returns (where_sql, params) matching ALL words (AND of LIKEs)."""
    parts, params = [], []
    for w in words:
        like = f"%{w}%"
        if artist_only:
            parts.append("(lower(artist) LIKE ? ESCAPE '\\')")
            params.append(like)
        elif lyrics:
            parts.append(
                "(lower(title) LIKE ? ESCAPE '\\' OR lower(artist) LIKE ? "
                "ESCAPE '\\' OR lower(sections_json) LIKE ? ESCAPE '\\')"
            )
            params.extend([like, like, like])
        else:
            parts.append(
                "(lower(title) LIKE ? ESCAPE '\\' OR lower(artist) LIKE ? "
                "ESCAPE '\\')"
            )
            params.extend([like, like])
    return " AND ".join(parts), params


def search_table(con, table, words, artist_only, lyrics, limit):
    if not words:
        return []  # handled by --count path
    where, params = build_clauses(words, artist_only, lyrics)
    sql = (
        f"SELECT id, title, artist, sections_json FROM {table} "
        f"WHERE {where} ORDER BY title LIMIT ?"
    )
    return con.execute(sql, (*params, limit)).fetchall()


def count_rows(con, table):
    return con.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0]


def print_sections(sections_json):
    try:
        sections = json.loads(sections_json)
    except (json.JSONDecodeError, TypeError):
        print("    <unparseable sections_json>")
        return
    if isinstance(sections, dict):
        sections = [{"name": k, "lines": v} for k, v in sections.items()]
    for sec in sections:
        name = sec.get("name", "?") if isinstance(sec, dict) else "?"
        lines = sec.get("lines", []) if isinstance(sec, dict) else []
        print(f"    [{name}]")
        for line in lines:
            print(f"      {line}")


EXAMPLES = """examples:
  py scripts/search_songs.py "out of my belly"
      title/artist search in custom_songs (the default table)
  py scripts/search_songs.py "prospa" --artist
      artist field only
  py scripts/search_songs.py "rivers of living water" --lyrics
      also match inside the lyrics (slower)
  py scripts/search_songs.py "amazing grace" --table all
      search custom_songs AND the built-in songs table
  py scripts/search_songs.py "ekwueme" --show
      print the sections/verses of each match
  py scripts/search_songs.py "" --count
      how many rows each table holds
  py scripts/search_songs.py "x" --quiet && echo PRESENT
      exit 0 = match, 1 = no match, 2 = error (scriptable)

notes:
  matching is case-insensitive; every word must appear (any order).
  the db opens read-only. run `py scripts/search_songs.py --help`
  anytime to see this again."""


def main():
    ap = argparse.ArgumentParser(
        description="Search worship_songs.db without launching the app.",
        epilog=EXAMPLES,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    ap.add_argument("query", nargs="?", default="",
                    help="search text (empty + --count to just count rows)")
    ap.add_argument("--db", default=None, help="path to a .db file")
    ap.add_argument("--table", choices=("custom", "songs", "all"),
                    default="custom",
                    help="custom = custom_songs (default), songs = built-in, all = both")
    ap.add_argument("--artist", action="store_true",
                    help="match artist field only")
    ap.add_argument("--lyrics", action="store_true",
                    help="also match inside lyrics (slower)")
    ap.add_argument("--show", action="store_true",
                    help="print sections/lyrics for each match")
    ap.add_argument("--limit", type=int, default=20,
                    help="max matches per table (default 20)")
    ap.add_argument("--count", action="store_true",
                    help="print row counts and exit")
    ap.add_argument("--quiet", action="store_true",
                    help="print nothing; exit code signals match/no-match")
    args = ap.parse_args()

    db = find_db(args.db)
    tables = TABLES if args.table == "all" else (
        ("custom_songs",) if args.table == "custom" else ("songs",))

    con = sqlite3.connect(f"file:{db}?mode=ro", uri=True)
    try:
        if args.count:
            for t in tables:
                if table_exists(con, t):
                    print(f"{t}: {count_rows(con, t)}")
                else:
                    print(f"{t}: <no such table>")
            return 0

        words = [w.lower() for w in args.query.split() if w.strip()]
        if not words:
            ap.error("give a search query (or use --count)")

        total = 0
        for t in tables:
            if not table_exists(con, t):
                if not args.quiet:
                    print(f"({t}: no such table, skipped)")
                continue
            rows = search_table(con, t, words, args.artist, args.lyrics,
                                args.limit)
            total += len(rows)
            if args.quiet:
                continue
            if args.table == "all":
                print(f"--- {t} ({len(rows)}) ---")
            for rid, title, artist, sections_json in rows:
                print(f"* {title} | {artist}  [{rid}]")
                if args.show:
                    print_sections(sections_json)
        if not args.quiet:
            print(f"\n{total} match(es) in {db}")
        return 0 if total else 1
    finally:
        con.close()


if __name__ == "__main__":
    sys.exit(main())
