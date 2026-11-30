#!/usr/bin/env python3
"""Regenerate lib/models/bible_verse_counts.dart from the bundled KJV DB.

Use this whenever assets/data/bible_translations.db is replaced, so typed
reference validation stays in sync with the shipped canon.
"""

import sqlite3
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DB = ROOT / "assets" / "data" / "bible_translations.db"
OUT = ROOT / "lib" / "models" / "bible_verse_counts.dart"


def main() -> None:
    con = sqlite3.connect(f"file:{DB}?mode=ro", uri=True)
    rows = con.execute(
        "SELECT v.book_index, v.chapter, MAX(v.verse) "
        "FROM verses v WHERE v.book_index BETWEEN 1 AND 66 "
        "GROUP BY v.book_index, v.chapter"
    ).fetchall()
    con.close()

    lines = [
        "/// Generated from the bundled KJV dataset by scripts/generate_verse_counts.py.",
        "/// Maximum verse number for each book:chapter; used to reject phantom refs.",
        "const Map<String, int> kVerseCounts = <String, int>{",
    ]
    lines += [f"  '{b}:{ch}': {mx}," for b, ch, mx in rows]
    lines += ["};", ""]
    OUT.write_text("\n".join(lines))
    print(f"wrote {len(rows)} chapters to {OUT}")


if __name__ == "__main__":
    main()
