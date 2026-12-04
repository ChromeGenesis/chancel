"""
Chancel Worship Song Database Manager & Synchronization Utility.
Maintains single-source-of-truth (SSOT) SQLite databases, dual-stream FTS5 indexes,
and diacritic-agnostic search across all targets:
  1. assets/data/worship_songs.db (Primary codebase SSOT)
  2. build/flutter_assets/assets/data/worship_songs.db (Local Flutter asset build)
  3. %APPDATA%/com.genesis.chancel/chancel/worship_songs.db (Windows AppData cache)
  4. ~/Documents/chancel_app.db (User documents database)
"""

import sqlite3
import json
import unicodedata
import sys
import os
import argparse

if sys.stdout.encoding != 'utf-8':
    try:
        sys.stdout.reconfigure(encoding='utf-8')
    except Exception:
        pass

# Universal tone-mark and diacritic conversion table for African & International languages
CHAR_MAP = {
    'ọ': 'o', 'Ọ': 'O', 'ọ́': 'o', 'Ọ́': 'O', 'ọ̀': 'o', 'Ọ̀': 'O',
    'ẹ': 'e', 'Ẹ': 'E', 'ẹ́': 'e', 'Ẹ́': 'E', 'ẹ̀': 'e', 'Ẹ̀': 'E',
    'ṣ': 's', 'Ṣ': 'S', 'ń': 'n', 'Ń': 'N', 'ǹ': 'n', 'Ǹ': 'N',
    'ŋ': 'ng', 'Ŋ': 'Ng', 'ñ': 'ng', 'Ñ': 'Ng',
    'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a',
    'Á': 'A', 'À': 'A', 'Â': 'A', 'Ã': 'A', 'Ä': 'A', 'Å': 'A',
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e',
    'É': 'E', 'È': 'E', 'Ê': 'E', 'Ë': 'E',
    'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i', 'ị': 'i', 'Ị': 'I',
    'Í': 'I', 'Ì': 'I', 'Î': 'I', 'Ï': 'I',
    'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ō': 'o',
    'Ó': 'O', 'Ò': 'O', 'Ô': 'O', 'Õ': 'O', 'Ö': 'O',
    'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ū': 'u', 'ụ': 'u', 'Ụ': 'U',
    'Ú': 'U', 'Ù': 'U', 'Û': 'U', 'Ü': 'U'
}

def normalize_diacritics(text: str) -> str:
    """Strip tone marks, combining accents, and diacritics into base Latin characters.

    Kept for query-side normalization; no longer used to duplicate index text
    (FTS5's unicode61 tokenizer already folds diacritics at match time).
    """
    if not text:
        return ""
    res = [CHAR_MAP.get(ch, ch) for ch in text]
    s = "".join(res)
    nfd = unicodedata.normalize('NFD', s)
    return ''.join(c for c in nfd if unicodedata.category(c) != 'Mn')

def normalize_diacritics_n(text: str) -> str:
    """Alternative normalization mapping 'ŋ' and 'ñ' to 'n' instead of 'ng'.

    Unused since FTS indexing moved to raw text only; kept in case the
    search_songs diagnostic path needs it again.
    """
    if not text:
        return ""
    m = dict(CHAR_MAP)
    m['ŋ'] = 'n'
    m['Ŋ'] = 'N'
    m['ñ'] = 'n'
    m['Ñ'] = 'N'
    res = [m.get(ch, ch) for ch in text]
    s = "".join(res)
    nfd = unicodedata.normalize('NFD', s)
    return ''.join(c for c in nfd if unicodedata.category(c) != 'Mn')

def get_db_targets():
    """Resolve all active database paths across project and machine locations."""
    base_dir = os.path.dirname(os.path.abspath(__file__))
    app_data = os.getenv('APPDATA', '')
    user_home = os.path.expanduser('~')
    
    targets = [
        os.path.join(base_dir, 'assets', 'data', 'worship_songs.db'),
        os.path.join(base_dir, 'build', 'flutter_assets', 'assets', 'data', 'worship_songs.db'),
        os.path.join(app_data, 'com.genesis.chancel', 'chancel', 'worship_songs.db') if app_data else '',
    ]
    return [t for t in targets if t and (os.path.exists(t) or os.path.exists(os.path.dirname(t)))]

def sync_song(song_dict: dict, timestamp_ms: int = None) -> bool:
    """
    Insert or update a song across all database targets, indexing in FTS5 and custom_songs.
    """
    if timestamp_ms is None:
        timestamp_ms = 1725023000000

    sections_json = json.dumps(song_dict["sections"], ensure_ascii=False)
    raw_lines = []
    for sec in song_dict["sections"]:
        raw_lines.extend(sec.get("lines", []))
    raw_lyrics = "\n".join(raw_lines)

    # FTS5's unicode61 tokenizer already folds diacritics (ọ→o, ṣ→s, ...), so
    # indexing the raw text alone matches both accented and plain queries.
    # Duplicating normalized copies into the index doubled term frequencies
    # and skewed BM25 ranking without adding any matchable tokens.
    fts_title = song_dict["title"]
    fts_artist = song_dict["artist"]
    phonetics = song_dict.get("phonetics", "")
    fts_lyrics = f"{raw_lyrics}\n{phonetics}" if phonetics else raw_lyrics

    success = True
    for target in get_db_targets():
        try:
            os.makedirs(os.path.dirname(target), exist_ok=True)
            conn = sqlite3.connect(target)
            cur = conn.cursor()

            cur.execute("""
                INSERT OR REPLACE INTO songs (id, title, artist, key, ccli, category, sections_json)
                VALUES (?, ?, ?, ?, ?, ?, ?)
            """, (
                song_dict["id"],
                song_dict["title"],
                song_dict["artist"],
                song_dict.get("key", "C"),
                song_dict.get("ccli", ""),
                song_dict.get("category", "Worship"),
                sections_json
            ))

            cur.execute("DELETE FROM songs_fts WHERE id = ?", (song_dict["id"],))
            cur.execute("""
                INSERT INTO songs_fts (id, title, artist, lyrics_text)
                VALUES (?, ?, ?, ?)
            """, (song_dict["id"], fts_title, fts_artist, fts_lyrics))

            cur.execute("""
                INSERT OR REPLACE INTO custom_songs (id, title, artist, musical_key, ccli, category, sections_json, created_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, (
                song_dict["id"],
                song_dict["title"],
                song_dict["artist"],
                song_dict.get("key", "C"),
                song_dict.get("ccli", ""),
                "Custom",
                sections_json,
                timestamp_ms,
                timestamp_ms
            ))

            conn.commit()
            conn.close()
            print(f"  ✓ Synced '{song_dict['title']}' in {target}")
        except Exception as e:
            print(f"  ✗ Error syncing {target}: {e}")
            success = False

    # Also sync Documents/chancel_app.db if it exists
    app_path = os.path.expanduser('~/Documents/chancel_app.db')
    if os.path.exists(app_path):
        try:
            app_conn = sqlite3.connect(app_path)
            app_cur = app_conn.cursor()
            app_cur.execute("""
                INSERT OR REPLACE INTO custom_songs (id, title, artist, musical_key, ccli, category, sections_json, created_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, (
                song_dict["id"],
                song_dict["title"],
                song_dict["artist"],
                song_dict.get("key", "C"),
                song_dict.get("ccli", ""),
                "Custom",
                sections_json,
                timestamp_ms,
                timestamp_ms
            ))
            app_conn.commit()
            app_conn.close()
            print(f"  ✓ Synced in {app_path}")
        except Exception as e:
            print(f"  ✗ Error syncing Documents DB: {e}")

    return success

def inspect_db_stats():
    """Print overall database stats and integrity verification."""
    primary_db = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'assets', 'data', 'worship_songs.db')
    if not os.path.exists(primary_db):
        print(f"Primary DB not found at {primary_db}")
        return

    conn = sqlite3.connect(primary_db)
    cur = conn.cursor()
    
    integrity = cur.execute("PRAGMA integrity_check;").fetchall()
    fts_check = cur.execute("INSERT INTO songs_fts(songs_fts) VALUES('integrity-check');").fetchall()
    total_songs = cur.execute("SELECT count(*) FROM songs;").fetchone()[0]
    total_custom = cur.execute("SELECT count(*) FROM custom_songs;").fetchone()[0]
    
    print("=" * 60)
    print("CHANCEL SONG DATABASE STATUS")
    print("=" * 60)
    print(f"Database Path:  {primary_db}")
    print(f"Integrity:      {integrity[0][0] if integrity else 'unknown'}")
    print(f"FTS5 Index:     {'ok' if not fts_check else 'issues'}")
    print(f"Total Songs:    {total_songs}")
    print(f"Custom Songs:   {total_custom}")
    print("=" * 60)
    conn.close()

def search_songs(query: str, limit: int = 5):
    """Run a test search query against FTS5 with BM25 ranking."""
    primary_db = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'assets', 'data', 'worship_songs.db')
    conn = sqlite3.connect(primary_db)
    cur = conn.cursor()

    tokens = ' '.join([f'"{w}"*' for w in query.strip().split() if len(w) > 0])
    print(f"\nSearching for '{query}' (FTS match tokens: {tokens}):")

    try:
        res = cur.execute("""
            SELECT s.title, s.artist, bm25(songs_fts, 20.0, 10.0, 1.0) as rank
            FROM songs_fts f
            JOIN songs s ON f.id = s.id
            WHERE songs_fts MATCH ?
            ORDER BY rank ASC
            LIMIT ?
        """, (tokens, limit)).fetchall()

        if not res:
            print("  (No matches found)")
        for idx, (title, artist, rank) in enumerate(res, 1):
            print(f"  {idx}. {title} — {artist} (BM25: {rank:.2f})")
    except Exception as e:
        print(f"Search error: {e}")
    finally:
        conn.close()

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description="Chancel Song Database Manager")
    parser.add_argument('--stats', action='store_true', help="Print DB stats and integrity check")
    parser.add_argument('--search', type=str, help="Test search query against FTS5")
    args = parser.parse_args()

    if args.stats:
        inspect_db_stats()
    elif args.search:
        search_songs(args.search)
    else:
        inspect_db_stats()
