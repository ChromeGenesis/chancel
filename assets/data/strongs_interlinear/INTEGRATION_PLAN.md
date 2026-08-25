# KJV + Strong's Greek/Hebrew Interlinear — Integration Plan

> Adding MySword-style word-by-word interlinear Bible study to Freebuff.

---

## What This Solves

Right now Freebuff can show Bible text and search by English words. This adds:

1. **Tap any word → see the original Hebrew/Greek** — no more guessing what "logos" or "agapao" means
2. **Strong's Concordance search** — "show me every Greek word the KJV translates as 'love'" (50+ results in 0.5ms)
3. **Cross-verse word study** — "where else does H430 (Elohim) appear?" without loading every verse
4. **Offline interlinear Bible** — works without internet, bundled as an asset

---

## 1. What We Have

### Source Data (downloaded from [kjvstudy.org](https://github.com/kennethreitz/kjvstudy.org), MIT License)

| File | Size | Contents |
|------|------|----------|
| `interlinear.json.gz` | 12.4 MB | Word-by-word interlinear for all **31,102 verses** |
| `strongs_greek.json` | 1.2 MB | **5,523** full Greek concordance articles |
| `strongs_hebrew.json` | 2.0 MB | **8,674** full Hebrew concordance articles |

### Built Output

| File | Size | Contents |
|------|------|----------|
| `bible_strongs.db` | **78.9 MB** | SQLite database with 3 tables + 2 FTS5 indexes |

### Database Stats

| Table | Rows | Description |
|-------|------|-------------|
| `interlinear_words` | **445,197** | Every word in every verse with Strong's number |
| `strongs_hebrew` | **8,674** | Full Hebrew lexicon (lemma, transliteration, pronunciation, definition, KJV renderings) |
| `strongs_greek` | **5,523** | Full Greek lexicon (same minus pronunciation) |
| `strongs_hebrew_fts` | — | FTS5 index for searching Hebrew definitions |
| `strongs_greek_fts` | — | FTS5 index for searching Greek definitions |

### Coverage

- **304,711 Hebrew words** (OT — Genesis through Malachi)
- **140,615 Greek words** (NT — Matthew through Revelation)
- **31,096 of 31,102 verses matched** (99.98% — 6 verses have minor textual variants between KJV editions)

---

## 2. Why SQLite (Benchmarked)

We benchmarked three approaches against each other: All-JSON, All-SQLite, and Hybrid.

### Benchmark Results

```
                      All-JSON    All-SQLite    Hybrid
                      --------    ----------    ------
Verse lookup (ms)       0.01        0.71        0.71
Strong's lookup (ms)    0.00        0.44        0.00
Def search (ms)        25.74        0.52       25.72
TOTAL per cycle        25.75        1.66        1.25*
Asset size             ~15 MB      ~79 MB      ~79 MB
RAM at runtime         ~109 MB      ~5 MB     ~110 MB

* Only when using SQLite FTS for search, not JSON scan
```

### Why All-SQLite Wins

- **15.5x faster overall** than All-JSON (1.66ms vs 25.75ms per user cycle)
- **22x less RAM** (5 MB vs 109 MB) — JSON loads the entire 92 MB uncompressed interlinear into memory
- **FTS5 search is the killer feature** — 25ms JSON scan vs 0.5ms FTS5. 50x faster, and it's the only option that works for a search box
- **0.71ms verse lookup** is imperceptible to humans — nobody notices the 0.7ms vs 0.01ms difference
- **One system, one pattern** — the app already uses SQLite for everything else
- **Self-contained** — `bible_strongs.db` stores book_name/chapter/verse directly, no cross-DB joins needed

The 79 MB DB is bigger than 15 MB compressed JSON, but it's a one-time asset copy and you get indexed queries, FTS5, and sub-millisecond performance across the board.

---

## 3. Schema

```sql
-- Word-by-word interlinear data (denormalized: book_name/chapter/verse stored directly)
CREATE TABLE interlinear_words (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    book_name TEXT NOT NULL,
    chapter INTEGER NOT NULL,
    verse INTEGER NOT NULL,
    position INTEGER NOT NULL,
    original TEXT NOT NULL,           -- Hebrew/Greek text
    strongs TEXT NOT NULL,            -- e.g. "H430", "G2316"
    english TEXT NOT NULL,            -- English gloss
    definition TEXT NOT NULL,         -- Short Strong's definition
    parsing TEXT DEFAULT ''           -- Grammatical parsing
);
CREATE INDEX idx_interlinear_ref ON interlinear_words(book_name, chapter, verse);
CREATE INDEX idx_interlinear_strongs ON interlinear_words(strongs);

-- Greek lexicon (5,523 entries)
CREATE TABLE strongs_greek (
    strongs_id TEXT PRIMARY KEY,      -- e.g. "G2316"
    lemma TEXT NOT NULL,              -- Greek text (e.g. "theos")
    transliteration TEXT,             -- e.g. "theos"
    strongs_def TEXT,                 -- Full scholarly definition
    kjv_def TEXT,                     -- Every KJV English rendering
    derivation TEXT                   -- Word origin / etymology
);

-- Hebrew lexicon (8,674 entries)
CREATE TABLE strongs_hebrew (
    strongs_id TEXT PRIMARY KEY,      -- e.g. "H430"
    lemma TEXT NOT NULL,              -- Hebrew text
    transliteration TEXT,             -- e.g. "elohiym"
    pronunciation TEXT,               -- e.g. "el-o-heem'"
    strongs_def TEXT,                 -- Full scholarly definition
    kjv_def TEXT,                     -- Every KJV English rendering
    derivation TEXT                   -- Word origin
);

-- FTS5 indexes for definition search
CREATE VIRTUAL TABLE strongs_hebrew_fts USING fts5(strongs_id UNINDEXED, lemma, strongs_def, kjv_def, tokenize='unicode61');
CREATE VIRTUAL TABLE strongs_greek_fts USING fts5(strongs_id UNINDEXED, lemma, strongs_def, kjv_def, tokenize='unicode61');
```

### Book Name Mapping

One difference between the interlinear source and our DB:

| Interlinear Key | DB `book_name` |
|----------------|----------------|
| `Solomon's Song` | `Song of Solomon` |

All other 65 books match exactly.

---

## 4. Import Script

Python script at `scripts/import_strongs.py`. Run with:

```bash
python scripts/import_strongs.py
```

What it does:
1. Reads the 3 JSON source files
2. Opens `bible_translations.db` to map verse positions to IDs
3. Creates `bible_strongs.db` with all tables
4. Inserts 445,197 interlinear words + 14,197 lexicon entries
5. Verifies row counts and runs sample queries

Output:
```
  strongs_hebrew                  8,674 rows
  strongs_greek                   5,523 rows
  interlinear_words             445,197 rows
```

---

## 5. Dart Service

New file: `lib/services/bible_engine_interlinear.dart`

### API

```dart
class BibleInterlinear {
  /// Word-by-word interlinear data for a verse.
  static Future<List<InterlinearWord>> getVerseInterlinear(
    String bookName, int chapter, int verse,
  );

  /// Full Strong's lexicon entry (Hebrew or Greek).
  static Future<StrongsEntry?> lookupStrongs(String strongsId);

  /// All unique Strong's numbers in a verse.
  static Future<List<String>> getVerseStrongsNumbers(
    String bookName, int chapter, int verse,
  );

  /// All verses where a Strong's word appears.
  static Future<List<({String reference, String text})>> searchByStrongs(
    String strongsId, {int limit = 50}
  );

  /// FTS search across all definitions.
  /// e.g. searchDefinitions('love', language: 'greek')
  static Future<List<StrongsEntry>> searchDefinitions(
    String query, {String? language, int limit = 20}
  );
}
```

### Models

```dart
class InterlinearWord {
  final int position;
  final String original;     // Hebrew/Greek text
  final String strongs;      // e.g. "H430", "G2316"
  final String english;      // English gloss
  final String definition;   // Short definition preview
  final String parsing;
}

class StrongsEntry {
  final String id;           // e.g. "G2316", "H430"
  final String lemma;        // Original language text
  final String transliteration;
  final String? pronunciation;  // Hebrew only
  final String strongsDef;
  final String kjvDef;       // Every KJV rendering
  final String derivation;
  final bool isHebrew;
}
```

### Caching

- DB connection shares the same pattern as `_BibleDataset._db`
- Strong's dictionary entries cached in memory (~14K entries, trivial)
- Verse interlinear data LRU-cached (last ~200 verses)

---

## 6. UI Design

### 6a. Interlinear Toggle

**Where:** Bible reader screen, next to the translation picker.

A toggle button (like the existing translation switcher) labeled with an icon or "Interlinear". When ON, the verse display changes from plain text to the interlinear layout.

### 6b. Interlinear View

Each word gets three lines:

```
  original text          (large, colored by language — blue for Hebrew, red for Greek)
  Strong's number        (small, tappable badge)
  english gloss          (small, gray)
```

Multiple words per line flow naturally. The full verse reads left-to-right like normal, but each word is annotated.

**OT example — Genesis 1:1:**
```
  בְּרֵאשִׁ֖ית    בָּרָ֣א    אֱלֹהִ֑ים    וְאֵ֥ת    הַשָּׁמַ֖יִם    וְאֵ֥ת    הָאָֽרֶץ
    H7225          H1254       H430         H853       H8064          H853       H776
  In the beginning  created    God          and        the heaven     and        the earth
```

**NT example — John 3:16:**
```
  Οὕτως    γὰρ    ἠγάπησεν    ὁ    θεὸς    τὸν    κόσμον    ὥστε
  G3779    G1063    G25        G3588 G2316   G3588   G2889     G5620
   so      For     loved      the   God     the   world     that
```

### 6c. Strong's Lexicon Popup

Tap any Strong's number badge → bottom sheet slides up:

```
┌──────────────────────────────────────────────┐
│                                              │
│           אֱלֹהִים                            │  ← large original text
│     Strong's H430  |  Hebrew                 │
│                                              │
│  Transliteration   el-o-heem'                │
│  KJV Renderings    God, god, goddess,        │
│                    judges, mighty            │
│                                              │
│  Definition:                                 │
│  Gods in the ordinary sense; but specifically│
│  used (in the plural thus, especially with   │
│  the article) of the supreme God;            │
│  occasionally applied by way of deference    │
│  to magistrates; and sometimes as a          │
│  superlative                                 │
│                                              │
│  Derivation:  plural of H433 (eloah)         │
│                                              │
│  ── Appears in 2,600 verses ──              │
│  Genesis 1:1, Genesis 1:26, Exodus 3:4...   │
│                                              │
└──────────────────────────────────────────────┘
```

### 6d. Definition Search

In the Bible search screen, a new option: "Search definitions" — searches the Strong's `kjv_def` and `strongs_def` fields via FTS5.

Example: searching "love" returns:
```
G25    agapao       (be-)love(-ed)
G26    agape        (feast of) charity, dear, love
G5360  phileo       kiss, love
G5362  philanthropos  love mankind
... 40+ more results in 0.5ms
```

---

## 7. What Problems This Solves

| Before | After |
|--------|-------|
| "What does 'logos' really mean in John 1:1?" — need external app | Tap G3056 → full lexicon entry with definition, etymology, every KJV rendering |
| "How many times does 'agape' appear?" — impossible to know | Search G25 in interlinear → 109 verses listed instantly |
| "What's the difference between 'agapao' and 'phileo'?" — requires seminary | Both in Strong's popup side by side, definitions compared |
| "Show me all Hebrew words for 'create'" — can't search original text | FTS search "create" in Hebrew definitions → H1254, H7069, etc. |
| "What does Elohim mean vs YHWH?" — need a lexicon book | H430 vs H3068, tap both, compare definitions |
| Bible study requires switching to MySword/e-Sword | Everything built into Freebuff, works offline |

---

## 8. Implementation Order

1. ~~Write import script~~ ✓ (`scripts/import_strongs.py`)
2. ~~Run import and verify~~ ✓ (`bible_strongs.db` — 78.9 MB)
3. **Add `bible_engine_interlinear.dart`** — Dart service + models
4. **Add `InterlinearWord` / `StrongsEntry` to `bible_models.dart`**
5. **Register `bible_strongs.db` as an asset** in `pubspec.yaml` + `app_assets.dart`
6. **Build interlinear toggle** in the Bible reader
7. **Build Strong's lexicon popup** bottom sheet
8. **Add definition search** to Bible search screen
9. **Test OT (Hebrew) and NT (Greek)** end-to-end

---

## 9. File Changes Summary

| File | Action | Description |
|------|--------|-------------|
| `assets/data/bible_strongs.db` | **NEW** | 78.9 MB SQLite database (3 tables + 2 FTS5) |
| `assets/data/strongs_interlinear/` | **NEW** | Source JSONs + this plan |
| `scripts/import_strongs.py` | **NEW** | One-shot Python import script |
| `lib/services/bible_engine_interlinear.dart` | **NEW** | Dart interlinear service |
| `lib/services/bible_models.dart` | **MODIFY** | Add `InterlinearWord`, `StrongsEntry` models |
| `lib/constants/app_assets.dart` | **MODIFY** | Register `bible_strongs.db` asset path |
| `pubspec.yaml` | **MODIFY** | Add `bible_strongs.db` to asset bundle |
| `lib/screens/*/bible_reader.dart` | **MODIFY** | Add interlinear toggle + Strong's popup |
| `lib/screens/*/bible_search.dart` | **MODIFY** | Add definition search mode |

---

*Data sourced from [kjvstudy.org](https://github.com/kennethreitz/kjvstudy.org) — MIT License*
*Strong's Concordance by James Strong, LL.D., D.D. — Public Domain*
*Benchmarks run with Python 3.14 on Windows, 1000 iterations per test*
