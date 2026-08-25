#!/usr/bin/env python3
"""
import_strongs.py - Creates bible_strongs.db from JSON source data.

Reads:
  - ../assets/data/strongs_interlinear/interlinear.json.gz
  - ../assets/data/strongs_interlinear/strongs_greek.json
  - ../assets/data/strongs_interlinear/strongs_hebrew.json
  - ../assets/data/bible_translations.db (for verse_id mapping during import)

Writes:
  - ../assets/data/bible_strongs.db (fully self-contained)
"""

import gzip
import json
import os
import sqlite3
import time

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(SCRIPT_DIR)

INTERLINEAR_GZ = os.path.join(PROJECT_ROOT, "assets", "data", "strongs_interlinear", "interlinear.json.gz")
GREEK_JSON = os.path.join(PROJECT_ROOT, "assets", "data", "strongs_interlinear", "strongs_greek.json")
HEBREW_JSON = os.path.join(PROJECT_ROOT, "assets", "data", "strongs_interlinear", "strongs_hebrew.json")
EXISTING_DB = os.path.join(PROJECT_ROOT, "assets", "data", "bible_translations.db")
OUTPUT_DB = os.path.join(PROJECT_ROOT, "assets", "data", "bible_strongs.db")

BOOK_NAME_MAP = {
    "Solomon's Song": "Song of Solomon",
}


def load_verse_id_map(existing_db_path):
    conn = sqlite3.connect(existing_db_path)
    rows = conn.execute("SELECT id, book_name, chapter, verse FROM verses").fetchall()
    conn.close()
    return {(row[1], row[2], row[3]): row[0] for row in rows}


def create_output_db(output_path):
    if os.path.exists(output_path):
        os.remove(output_path)

    conn = sqlite3.connect(output_path)
    c = conn.cursor()

    c.execute("""
        CREATE TABLE strongs_hebrew (
            strongs_id TEXT PRIMARY KEY,
            lemma TEXT NOT NULL,
            transliteration TEXT,
            pronunciation TEXT,
            strongs_def TEXT,
            kjv_def TEXT,
            derivation TEXT
        )
    """)

    c.execute("""
        CREATE TABLE strongs_greek (
            strongs_id TEXT PRIMARY KEY,
            lemma TEXT NOT NULL,
            transliteration TEXT,
            strongs_def TEXT,
            kjv_def TEXT,
            derivation TEXT
        )
    """)

    c.execute("""
        CREATE TABLE interlinear_words (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            book_name TEXT NOT NULL,
            chapter INTEGER NOT NULL,
            verse INTEGER NOT NULL,
            position INTEGER NOT NULL,
            original TEXT NOT NULL,
            strongs TEXT NOT NULL,
            english TEXT NOT NULL,
            definition TEXT NOT NULL,
            parsing TEXT DEFAULT ''
        )
    """)
    c.execute("CREATE INDEX idx_interlinear_ref ON interlinear_words(book_name, chapter, verse)")
    c.execute("CREATE INDEX idx_interlinear_strongs ON interlinear_words(strongs)")

    c.execute("""
        CREATE VIRTUAL TABLE strongs_hebrew_fts USING fts5(
            strongs_id UNINDEXED,
            lemma,
            strongs_def,
            kjv_def,
            tokenize='unicode61'
        )
    """)
    c.execute("""
        CREATE VIRTUAL TABLE strongs_greek_fts USING fts5(
            strongs_id UNINDEXED,
            lemma,
            strongs_def,
            kjv_def,
            tokenize='unicode61'
        )
    """)

    conn.commit()
    return conn


def import_strongs(conn, json_path, table_name, fts_table_name, has_pronunciation=False):
    with open(json_path, "r", encoding="utf-8") as f:
        data = json.load(f)

    c = conn.cursor()
    count = 0
    for strongs_id, entry in data.items():
        if has_pronunciation:
            c.execute(
                f"""INSERT INTO {table_name}
                    (strongs_id, lemma, transliteration, pronunciation, strongs_def, kjv_def, derivation)
                    VALUES (?, ?, ?, ?, ?, ?, ?)""",
                (
                    strongs_id,
                    entry.get("lemma", ""),
                    entry.get("xlit", entry.get("translit", "")),
                    entry.get("pron", ""),
                    entry.get("strongs_def", ""),
                    entry.get("kjv_def", ""),
                    entry.get("derivation", ""),
                ),
            )
        else:
            c.execute(
                f"""INSERT INTO {table_name}
                    (strongs_id, lemma, transliteration, strongs_def, kjv_def, derivation)
                    VALUES (?, ?, ?, ?, ?, ?)""",
                (
                    strongs_id,
                    entry.get("lemma", ""),
                    entry.get("translit", ""),
                    entry.get("strongs_def", ""),
                    entry.get("kjv_def", ""),
                    entry.get("derivation", ""),
                ),
            )

        c.execute(
            f"""INSERT INTO {fts_table_name} (strongs_id, lemma, strongs_def, kjv_def)
                VALUES (?, ?, ?, ?)""",
            (
                strongs_id,
                entry.get("lemma", ""),
                entry.get("strongs_def", ""),
                entry.get("kjv_def", ""),
            ),
        )
        count += 1

    conn.commit()
    return count


def import_interlinear(conn, gz_path, verse_map):
    with gzip.open(gz_path, "rt", encoding="utf-8") as f:
        data = json.load(f)

    c = conn.cursor()
    total_words = 0
    matched_verses = 0
    missed_verses = 0
    missed_samples = []

    for key, words in data.items():
        parts = key.rsplit(":", 2)
        if len(parts) != 3:
            continue
        book_name, chapter_str, verse_str = parts
        try:
            chapter = int(chapter_str)
            verse = int(verse_str)
        except ValueError:
            continue

        db_book = BOOK_NAME_MAP.get(book_name, book_name)

        # We still use verse_map for ordering consistency, but store book/chapter/verse directly
        verse_id = verse_map.get((db_book, chapter, verse))
        if verse_id is None:
            missed_verses += 1
            if len(missed_samples) < 5:
                missed_samples.append(f"  {book_name} {chapter}:{verse}")
            continue

        matched_verses += 1
        for word in words:
            c.execute(
                """INSERT INTO interlinear_words
                    (book_name, chapter, verse, position, original, strongs, english, definition, parsing)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                (
                    db_book,
                    chapter,
                    verse,
                    word.get("position", 0),
                    word.get("original", ""),
                    word.get("strongs", ""),
                    word.get("english", ""),
                    word.get("definition", ""),
                    word.get("parsing", ""),
                ),
            )
            total_words += 1

    conn.commit()
    return total_words, matched_verses, missed_verses, missed_samples


def main():
    print("=" * 60)
    print("  Strong's Interlinear Import Script")
    print("=" * 60)
    print()

    print("[1/5] Loading verse IDs from", os.path.basename(EXISTING_DB), "...")
    t0 = time.time()
    verse_map = load_verse_id_map(EXISTING_DB)
    print(f"       {len(verse_map):,} verse mappings loaded ({time.time()-t0:.1f}s)")
    print()

    print("[2/5] Creating", os.path.basename(OUTPUT_DB), "...")
    if os.path.exists(OUTPUT_DB):
        os.remove(OUTPUT_DB)
    conn = create_output_db(OUTPUT_DB)
    print("       Schema created (3 tables + 2 FTS5 indexes)")
    print()

    print("[3/5] Importing Hebrew Strong's...")
    t0 = time.time()
    hebrew_count = import_strongs(conn, HEBREW_JSON, "strongs_hebrew", "strongs_hebrew_fts", has_pronunciation=True)
    print(f"       {hebrew_count:,} entries imported ({time.time()-t0:.1f}s)")
    print()

    print("[4/5] Importing Greek Strong's...")
    t0 = time.time()
    greek_count = import_strongs(conn, GREEK_JSON, "strongs_greek", "strongs_greek_fts", has_pronunciation=False)
    print(f"       {greek_count:,} entries imported ({time.time()-t0:.1f}s)")
    print()

    print("[5/5] Importing interlinear words...")
    t0 = time.time()
    word_count, matched, missed, missed_samples = import_interlinear(conn, INTERLINEAR_GZ, verse_map)
    elapsed = time.time() - t0
    print(f"       {word_count:,} words imported from {matched:,} verses ({elapsed:.1f}s)")
    if missed > 0:
        print(f"       WARNING: {missed} verses not found in existing DB:")
        for s in missed_samples:
            print(s)
    print()

    # Verify
    print("=" * 60)
    print("  Verification")
    print("=" * 60)
    c = conn.cursor()
    for table in ["strongs_hebrew", "strongs_greek", "interlinear_words"]:
        count = c.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0]
        print(f"  {table:25s}  {count:>10,} rows")

    print()
    print("  -- John 3:16 interlinear --")
    rows = c.execute("""
        SELECT position, original, strongs, english
        FROM interlinear_words
        WHERE book_name = 'John' AND chapter = 3 AND verse = 16
        ORDER BY position
    """).fetchall()
    for row in rows[:8]:
        print(f"    {row[0]:>2}. {row[1]:15s}  {row[2]:6s}  {row[3]}")
    if len(rows) > 8:
        print(f"    ... and {len(rows)-8} more words")

    print()
    print("  -- Genesis 1:1 interlinear --")
    rows = c.execute("""
        SELECT position, original, strongs, english
        FROM interlinear_words
        WHERE book_name = 'Genesis' AND chapter = 1 AND verse = 1
        ORDER BY position
    """).fetchall()
    for row in rows:
        print(f"    {row[0]:>2}. {row[1]:15s}  {row[2]:6s}  {row[3]}")

    print()
    print("  -- FTS search: 'love' in Greek definitions --")
    rows = c.execute("""
        SELECT fts.strongs_id, g.lemma, g.transliteration, g.kjv_def
        FROM strongs_greek_fts fts
        JOIN strongs_greek g ON g.strongs_id = fts.strongs_id
        WHERE strongs_greek_fts MATCH 'love'
        LIMIT 5
    """).fetchall()
    for row in rows:
        print(f"    {row[0]:6s} {row[1]:12s} {row[2]:12s} {row[3][:50]}")

    conn.close()

    db_size = os.path.getsize(OUTPUT_DB)
    print()
    print(f"  Output: {OUTPUT_DB}")
    print(f"  Size:   {db_size / 1024 / 1024:.1f} MB")
    print()
    print("  Done!")


if __name__ == "__main__":
    main()
