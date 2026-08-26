/// Bible-related data models (VerseItem, DetectedCitation).
library;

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
