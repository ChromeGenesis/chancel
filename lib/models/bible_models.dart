/// Bible-related data models, references, and metadata.
///
/// The canonical 66-book [kBibleBooks] table lives in `bible_books.dart`.
library;

import 'bible_books.dart';

export 'bible_books.dart';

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

// --- Strong's Interlinear Models ----------------------------------------------

/// A single word in the interlinear breakdown of a verse.
class InterlinearWord {
  final int position;
  final String original; // Hebrew/Greek text
  final String transliteration; // Romanized form — readable on a projector
  final String strongs; // e.g. "H430", "G2316"
  final String english; // English gloss
  final String definition; // Short Strong's definition
  final String parsing;

  const InterlinearWord({
    required this.position,
    required this.original,
    required this.strongs,
    required this.english,
    this.transliteration = '',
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
