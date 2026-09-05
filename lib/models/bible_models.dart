/// Bible-related data models, references, and metadata.
library;

enum BibleTestamentFilter {
  all,
  ot,
  nt;

  String get label {
    switch (this) {
      case BibleTestamentFilter.all:
        return 'All';
      case BibleTestamentFilter.ot:
        return 'OT';
      case BibleTestamentFilter.nt:
        return 'NT';
    }
  }

  bool matchesBookIndex(int bookIndex) {
    switch (this) {
      case BibleTestamentFilter.all:
        return true;
      case BibleTestamentFilter.ot:
        return bookIndex < 39;
      case BibleTestamentFilter.nt:
        return bookIndex >= 39;
    }
  }
}

class BibleBookMeta {
  final String name;
  final List<String> aliases;
  final int chapters;
  final String abbrev;
  final int index;

  const BibleBookMeta({
    required this.name,
    required this.aliases,
    required this.chapters,
    required this.abbrev,
    required this.index,
  });

  bool get isOldTestament => index < 39;
  bool get isNewTestament => index >= 39;
}

class ParsedReference {
  final String book;
  final BibleBookMeta bookMeta;
  final int chapter;
  final int verseStart;
  final int? verseEnd;
  final bool hasExplicitVerse;
  final String reference;

  ParsedReference({
    required this.book,
    required this.bookMeta,
    required this.chapter,
    required this.verseStart,
    this.verseEnd,
    required this.hasExplicitVerse,
    required this.reference,
  });
}

class IndexedVerse {
  final String reference;
  final String book;
  final int bookIndex;
  final int chapter;
  final int verse;
  final String text;
  final String lowerText;

  IndexedVerse({
    required this.reference,
    required this.book,
    required this.bookIndex,
    required this.chapter,
    required this.verse,
    required this.text,
    required this.lowerText,
  });

  /// Tokenizes [lowerText] into its word set. Used only while building the
  /// inverted index — the set is consumed into posting lists there and then
  /// dropped, instead of being retained per verse (~40–60 MB per indexed
  /// translation).
  static Set<String> tokenize(String s) {
    final set = <String>{};
    final len = s.length;
    int start = 0;
    while (start < len) {
      while (start < len) {
        final c = s.codeUnitAt(start);
        if ((c >= 97 && c <= 122) || (c >= 48 && c <= 57)) break;
        start++;
      }
      if (start >= len) break;
      int end = start + 1;
      while (end < len) {
        final c = s.codeUnitAt(end);
        if (!((c >= 97 && c <= 122) || (c >= 48 && c <= 57))) break;
        end++;
      }
      if (end - start > 1) {
        set.add(s.substring(start, end));
      }
      start = end;
    }
    return set;
  }
}

const List<BibleBookMeta> kBibleBooks = [
  BibleBookMeta(
    name: 'Genesis',
    aliases: ['gen', 'genesis', 'ge', 'gn'],
    chapters: 50,
    abbrev: 'gn',
    index: 0,
  ),
  BibleBookMeta(
    name: 'Exodus',
    aliases: ['ex', 'exod', 'exodus', 'exo'],
    chapters: 40,
    abbrev: 'ex',
    index: 1,
  ),
  BibleBookMeta(
    name: 'Leviticus',
    aliases: ['lev', 'levit', 'leviticus', 'lv'],
    chapters: 27,
    abbrev: 'lv',
    index: 2,
  ),
  BibleBookMeta(
    name: 'Numbers',
    aliases: ['num', 'numb', 'numbers', 'nm'],
    chapters: 36,
    abbrev: 'nm',
    index: 3,
  ),
  BibleBookMeta(
    name: 'Deuteronomy',
    aliases: ['deut', 'deuteronomy', 'dt'],
    chapters: 34,
    abbrev: 'dt',
    index: 4,
  ),
  BibleBookMeta(
    name: 'Joshua',
    aliases: ['josh', 'joshua', 'jos'],
    chapters: 24,
    abbrev: 'js',
    index: 5,
  ),
  BibleBookMeta(
    name: 'Judges',
    aliases: ['judg', 'judges', 'jdg'],
    chapters: 21,
    abbrev: 'jud',
    index: 6,
  ),
  BibleBookMeta(
    name: 'Ruth',
    aliases: ['ruth', 'rth', 'ru'],
    chapters: 4,
    abbrev: 'rt',
    index: 7,
  ),
  BibleBookMeta(
    name: '1 Samuel',
    aliases: [
      '1 sam',
      '1 samuel',
      '1sam',
      '1samuel',
      'first samuel',
      '1st samuel',
    ],
    chapters: 31,
    abbrev: '1sm',
    index: 8,
  ),
  BibleBookMeta(
    name: '2 Samuel',
    aliases: [
      '2 sam',
      '2 samuel',
      '2sam',
      '2samuel',
      'second samuel',
      '2nd samuel',
    ],
    chapters: 24,
    abbrev: '2sm',
    index: 9,
  ),
  BibleBookMeta(
    name: '1 Kings',
    aliases: ['1 kings', '1 kgs', '1kings', '1kgs', 'first kings', '1st kings'],
    chapters: 22,
    abbrev: '1kg',
    index: 10,
  ),
  BibleBookMeta(
    name: '2 Kings',
    aliases: [
      '2 kings',
      '2 kgs',
      '2kings',
      '2kgs',
      'second kings',
      '2nd kings',
    ],
    chapters: 25,
    abbrev: '2kg',
    index: 11,
  ),
  BibleBookMeta(
    name: '1 Chronicles',
    aliases: ['1 chron', '1 chronicles', '1chr', '1chron', 'first chronicles'],
    chapters: 29,
    abbrev: '1ch',
    index: 12,
  ),
  BibleBookMeta(
    name: '2 Chronicles',
    aliases: ['2 chron', '2 chronicles', '2chr', '2chron', 'second chronicles'],
    chapters: 36,
    abbrev: '2ch',
    index: 13,
  ),
  BibleBookMeta(
    name: 'Ezra',
    aliases: ['ezra', 'ezr'],
    chapters: 10,
    abbrev: 'ezr',
    index: 14,
  ),
  BibleBookMeta(
    name: 'Nehemiah',
    aliases: ['neh', 'nehemiah', 'ne'],
    chapters: 13,
    abbrev: 'ne',
    index: 15,
  ),
  BibleBookMeta(
    name: 'Esther',
    aliases: ['est', 'esther', 'esth'],
    chapters: 10,
    abbrev: 'et',
    index: 16,
  ),
  BibleBookMeta(
    name: 'Job',
    aliases: ['job', 'jb'],
    chapters: 42,
    abbrev: 'job',
    index: 17,
  ),
  BibleBookMeta(
    name: 'Psalms',
    aliases: ['psalm', 'psalms', 'ps', 'psa', 'pss', 'pslm'],
    chapters: 150,
    abbrev: 'ps',
    index: 18,
  ),
  BibleBookMeta(
    name: 'Proverbs',
    aliases: ['prov', 'proverbs', 'prv', 'pr'],
    chapters: 31,
    abbrev: 'prv',
    index: 19,
  ),
  BibleBookMeta(
    name: 'Ecclesiastes',
    aliases: ['eccl', 'ecclesiastes', 'ecc', 'eccles'],
    chapters: 12,
    abbrev: 'ec',
    index: 20,
  ),
  BibleBookMeta(
    name: 'Song of Solomon',
    aliases: ['song of solomon', 'song of songs', 'songs', 'sos', 'canticles'],
    chapters: 8,
    abbrev: 'so',
    index: 21,
  ),
  BibleBookMeta(
    name: 'Isaiah',
    aliases: ['isa', 'isaiah', 'is'],
    chapters: 66,
    abbrev: 'is',
    index: 22,
  ),
  BibleBookMeta(
    name: 'Jeremiah',
    aliases: ['jer', 'jeremiah', 'jr'],
    chapters: 52,
    abbrev: 'jr',
    index: 23,
  ),
  BibleBookMeta(
    name: 'Lamentations',
    aliases: ['lam', 'lamentations', 'la'],
    chapters: 5,
    abbrev: 'lm',
    index: 24,
  ),
  BibleBookMeta(
    name: 'Ezekiel',
    aliases: ['ezek', 'ezekiel', 'eze'],
    chapters: 48,
    abbrev: 'ez',
    index: 25,
  ),
  BibleBookMeta(
    name: 'Daniel',
    aliases: ['dan', 'daniel', 'dn'],
    chapters: 12,
    abbrev: 'dn',
    index: 26,
  ),
  BibleBookMeta(
    name: 'Hosea',
    aliases: ['hos', 'hosea', 'ho'],
    chapters: 14,
    abbrev: 'ho',
    index: 27,
  ),
  BibleBookMeta(
    name: 'Joel',
    aliases: ['joel', 'jl', 'joe'],
    chapters: 3,
    abbrev: 'jl',
    index: 28,
  ),
  BibleBookMeta(
    name: 'Amos',
    aliases: ['amos', 'am'],
    chapters: 9,
    abbrev: 'am',
    index: 29,
  ),
  BibleBookMeta(
    name: 'Obadiah',
    aliases: ['obad', 'obadiah', 'ob'],
    chapters: 1,
    abbrev: 'ob',
    index: 30,
  ),
  BibleBookMeta(
    name: 'Jonah',
    aliases: ['jonah', 'jon', 'jnh'],
    chapters: 4,
    abbrev: 'jn',
    index: 31,
  ),
  BibleBookMeta(
    name: 'Micah',
    aliases: ['mic', 'micah', 'mc'],
    chapters: 7,
    abbrev: 'mi',
    index: 32,
  ),
  BibleBookMeta(
    name: 'Nahum',
    aliases: ['nah', 'nahum', 'na'],
    chapters: 3,
    abbrev: 'na',
    index: 33,
  ),
  BibleBookMeta(
    name: 'Habakkuk',
    aliases: ['hab', 'habakkuk', 'hbk'],
    chapters: 3,
    abbrev: 'hk',
    index: 34,
  ),
  BibleBookMeta(
    name: 'Zephaniah',
    aliases: ['zeph', 'zephaniah', 'zep'],
    chapters: 3,
    abbrev: 'zp',
    index: 35,
  ),
  BibleBookMeta(
    name: 'Haggai',
    aliases: ['hag', 'haggai', 'hg'],
    chapters: 2,
    abbrev: 'hg',
    index: 36,
  ),
  BibleBookMeta(
    name: 'Zechariah',
    aliases: ['zech', 'zechariah', 'zec'],
    chapters: 14,
    abbrev: 'zc',
    index: 37,
  ),
  BibleBookMeta(
    name: 'Malachi',
    aliases: ['mal', 'malachi', 'ml', 'malachy'],
    chapters: 4,
    abbrev: 'ml',
    index: 38,
  ),
  BibleBookMeta(
    name: 'Matthew',
    aliases: ['matt', 'matthew', 'mt'],
    chapters: 28,
    abbrev: 'mt',
    index: 39,
  ),
  BibleBookMeta(
    name: 'Mark',
    aliases: ['mark', 'mrk', 'mk'],
    chapters: 16,
    abbrev: 'mk',
    index: 40,
  ),
  BibleBookMeta(
    name: 'Luke',
    aliases: ['luke', 'luk', 'lk'],
    chapters: 24,
    abbrev: 'lk',
    index: 41,
  ),
  BibleBookMeta(
    name: 'John',
    aliases: ['john', 'jhn', 'jn'],
    chapters: 21,
    abbrev: 'jo',
    index: 42,
  ),
  BibleBookMeta(
    name: 'Acts',
    aliases: ['acts', 'act', 'ac'],
    chapters: 28,
    abbrev: 'act',
    index: 43,
  ),
  BibleBookMeta(
    name: 'Romans',
    aliases: ['rom', 'romans', 'ro', 'rm'],
    chapters: 16,
    abbrev: 'rm',
    index: 44,
  ),
  BibleBookMeta(
    name: '1 Corinthians',
    aliases: [
      '1 cor',
      '1 corinthians',
      '1cor',
      '1corinthians',
      'first corinthians',
      '1st corinthians',
    ],
    chapters: 16,
    abbrev: '1co',
    index: 45,
  ),
  BibleBookMeta(
    name: '2 Corinthians',
    aliases: [
      '2 cor',
      '2 corinthians',
      '2cor',
      '2corinthians',
      'second corinthians',
      '2nd corinthians',
    ],
    chapters: 13,
    abbrev: '2co',
    index: 46,
  ),
  BibleBookMeta(
    name: 'Galatians',
    aliases: ['gal', 'galatians', 'ga'],
    chapters: 6,
    abbrev: 'gl',
    index: 47,
  ),
  BibleBookMeta(
    name: 'Ephesians',
    aliases: ['eph', 'ephesians', 'ep'],
    chapters: 6,
    abbrev: 'ep',
    index: 48,
  ),
  BibleBookMeta(
    name: 'Philippians',
    aliases: ['phil', 'philippians', 'php'],
    chapters: 4,
    abbrev: 'ph',
    index: 49,
  ),
  BibleBookMeta(
    name: 'Colossians',
    aliases: ['col', 'colossians', 'cl'],
    chapters: 4,
    abbrev: 'cl',
    index: 50,
  ),
  BibleBookMeta(
    name: '1 Thessalonians',
    aliases: [
      '1 thess',
      '1 thessalonians',
      '1th',
      '1thess',
      'first thessalonians',
    ],
    chapters: 5,
    abbrev: '1th',
    index: 51,
  ),
  BibleBookMeta(
    name: '2 Thessalonians',
    aliases: [
      '2 thess',
      '2 thessalonians',
      '2th',
      '2thess',
      'second thessalonians',
    ],
    chapters: 3,
    abbrev: '2th',
    index: 52,
  ),
  BibleBookMeta(
    name: '1 Timothy',
    aliases: ['1 tim', '1 timothy', '1ti', '1tim', 'first timothy'],
    chapters: 6,
    abbrev: '1ti',
    index: 53,
  ),
  BibleBookMeta(
    name: '2 Timothy',
    aliases: ['2 tim', '2 timothy', '2ti', '2tim', 'second timothy'],
    chapters: 4,
    abbrev: '2ti',
    index: 54,
  ),
  BibleBookMeta(
    name: 'Titus',
    aliases: ['tit', 'titus', 'ti'],
    chapters: 3,
    abbrev: 'tit',
    index: 55,
  ),
  BibleBookMeta(
    name: 'Philemon',
    aliases: ['philem', 'philemon', 'phm'],
    chapters: 1,
    abbrev: 'phm',
    index: 56,
  ),
  BibleBookMeta(
    name: 'Hebrews',
    aliases: ['heb', 'hebrews', 'hb'],
    chapters: 13,
    abbrev: 'hb',
    index: 57,
  ),
  BibleBookMeta(
    name: 'James',
    aliases: ['james', 'jas', 'jm'],
    chapters: 5,
    abbrev: 'jm',
    index: 58,
  ),
  BibleBookMeta(
    name: '1 Peter',
    aliases: ['1 pet', '1 peter', '1pe', '1pet', 'first peter'],
    chapters: 5,
    abbrev: '1pe',
    index: 59,
  ),
  BibleBookMeta(
    name: '2 Peter',
    aliases: ['2 pet', '2 peter', '2pe', '2pet', 'second peter'],
    chapters: 3,
    abbrev: '2pe',
    index: 60,
  ),
  BibleBookMeta(
    name: '1 John',
    aliases: ['1 john', '1 jhn', '1jn', '1john', 'first john'],
    chapters: 5,
    abbrev: '1jo',
    index: 61,
  ),
  BibleBookMeta(
    name: '2 John',
    aliases: ['2 john', '2 jhn', '2jn', '2john', 'second john'],
    chapters: 1,
    abbrev: '2jo',
    index: 62,
  ),
  BibleBookMeta(
    name: '3 John',
    aliases: ['3 john', '3 jhn', '3jn', '3john', 'third john'],
    chapters: 1,
    abbrev: '3jo',
    index: 63,
  ),
  BibleBookMeta(
    name: 'Jude',
    aliases: ['jude', 'jud', 'jd'],
    chapters: 1,
    abbrev: 'jd',
    index: 64,
  ),
  BibleBookMeta(
    name: 'Revelation',
    aliases: ['rev', 'revelation', 'revelations', 'rv', 're', 'apocalypse'],
    chapters: 22,
    abbrev: 're',
    index: 65,
  ),
];

// ─── Strong's Interlinear Models ──────────────────────────────────────────────

/// A single word in the interlinear breakdown of a verse.
class InterlinearWord {
  final int position;
  final String original; // Hebrew/Greek text
  final String strongs; // e.g. "H430", "G2316"
  final String english; // English gloss
  final String definition; // Short Strong's definition
  final String parsing;

  const InterlinearWord({
    required this.position,
    required this.original,
    required this.strongs,
    required this.english,
    this.definition = '',
    this.parsing = '',
  });

  bool get isHebrew => strongs.startsWith('H');
  bool get isGreek => strongs.startsWith('G');
}

/// A full Strong's concordance lexicon entry.
class StrongsEntry {
  final String id; // e.g. "G2316", "H430"
  final String lemma; // Original language text
  final String transliteration;
  final String? pronunciation; // Hebrew only
  final String strongsDef;
  final String kjvDef; // Every KJV rendering
  final String derivation;

  const StrongsEntry({
    required this.id,
    required this.lemma,
    this.transliteration = '',
    this.pronunciation,
    this.strongsDef = '',
    this.kjvDef = '',
    this.derivation = '',
  });

  bool get isHebrew => id.startsWith('H');
  bool get isGreek => id.startsWith('G');
  String get language => isHebrew ? 'Hebrew' : 'Greek';
}

class VerseItem {
  final String reference;
  final String book;
  final int chapter;
  final int verse;
  final String text;
  final String translation;

  VerseItem({
    required this.reference,
    required this.book,
    required this.chapter,
    required this.verse,
    required this.text,
    this.translation = 'KJV',
  });

  Map<String, dynamic> toJson() => {
    'reference': reference,
    'book': book,
    'chapter': chapter,
    'verse': verse,
    'text': text,
    'translation': translation,
  };

  factory VerseItem.fromJson(Map<String, dynamic> json) => VerseItem(
    reference: json['reference'] ?? '',
    book: json['book'] ?? '',
    chapter: json['chapter'] ?? 1,
    verse: json['verse'] ?? 1,
    text: json['text'] ?? '',
    translation: json['translation'] ?? 'KJV',
  );
}

class DetectedCitation {
  final String id;
  final String reference;
  final String text;
  final String time;
  final String matchedText;
  final String translation;

  DetectedCitation({
    required this.id,
    required this.reference,
    required this.text,
    required this.time,
    required this.matchedText,
    this.translation = 'KJV',
  });
}

