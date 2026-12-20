import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:onnxruntime/onnxruntime.dart';
// Deliberate implementation import: the plugin has no public flat-tensor
// accessor — its `value` getter boxes every element into List<num>, which is
// exactly what #41 removes. We call GetTensorMutableData directly instead.
// ignore: implementation_imports
import 'package:onnxruntime/src/bindings/onnxruntime_bindings_generated.dart'
    as bg;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';
import 'app_assets.dart';
import 'asset_db_bootstrap.dart';
import '../models/models.dart';
import 'aho_corasick_spotter.dart';
import 'bible_speech_parser.dart';
import 'extension_service.dart';
import 'isolate_worker.dart';
import 'logger.dart';

export '../models/models.dart';
export 'bible_speech_parser.dart';

part 'bible_engine_dataset.dart';
part 'bible_engine_isolate.dart';
part 'bible_engine_search.dart';
part 'bible_engine_topics.dart';
part 'bible_engine_vectors.dart';

/// Words too common to meaningfully narrow a verse search.
const _kStopWords = {
  'a',
  'an',
  'the',
  'and',
  'or',
  'but',
  'of',
  'in',
  'on',
  'at',
  'to',
  'for',
  'with',
  'is',
  'it',
  'he',
  'she',
  'his',
  'her',
  'its',
  'be',
  'was',
  'are',
  'were',
  'have',
  'has',
  'had',
  'not',
  'that',
  'this',
  'as',
  'by',
  'from',
  'so',
  'do',
  'did',
  'you',
  'me',
  'my',
  'we',
  'our',
  'us',
  'they',
  'them',
  'their',
  'i',
  'am',
  'up',
  'out',
  'all',
  'will',
  'shall',
  'may',
  'can',
  'no',
  'if',
  'then',
  'who',
  'what',
  'which',
  'how',
  'when',
  'there',
  'said',
  'unto',
  'ye',
  'thy',
  'thee',
  'thou',
  'upon',
};

// Pre-compiled regexes used by BibleEngine.cleanVerseText — declared at
// top-level so they are compiled once rather than on every verse render.
final _reEditorialBraced = RegExp(
  r'\{\s*(?:Heb|Gr|that is|or|i\.e\.|meaning)\b[^{}]*\}',
  caseSensitive: false,
);
final _reBracedExpansion = RegExp(r'\{([^{}]+)\}');
final _reLooseBraces = RegExp(r'[{}]');
final _rePunctuationSpace = RegExp(r'\s+([.,;:!?])');
final _reMultiSpace = RegExp(r'\s+');

/// Central entry point for the offline Bible engine: dataset loading,
/// verse retrieval, reference parsing, full-text and semantic search, and
/// spoken-content citation detection.
///
/// The implementation is split into library-private classes in this folder
/// (`bible_engine_dataset.dart`, `bible_engine_search.dart`,
/// `bible_engine_topics.dart`, `bible_engine_vectors.dart`); this class
/// remains the single public API so callers only ever import this file.
class BibleEngine {
  static List<BibleBookMeta> get books => kBibleBooks;

  /// Only public-domain translations ship in the app. The others are supplied
  /// by installed scripture extensions.
  static const List<String> offlineTranslations = ['KJV', 'KJV S', 'ASV'];

  /// Display names for built-in codes. This is the single source for labels;
  /// extension translations supply their own name in the manifest.
  static const Map<String, String> translationNames = {
    'KJV': 'King James Version',
    'KJV S': "KJV w/ Strong's Numbers",
    'ASV': 'American Standard Version',
  };

  /// Built-in codes plus translations supplied by installed extensions.
  static Future<List<String>> availableTranslations() async {
    final codes = <String>{
      ...offlineTranslations,
      ...await ExtensionService.instance.translationCodes(),
    };
    return codes.toList()..sort();
  }

  /// Label for a code, from an extension when present, built-in map otherwise.
  static String translationLabel(String code) =>
      ExtensionService.instance.translationLabel(code) ??
      translationNames[code.toUpperCase()] ??
      displayTranslationCode(code);

  /// Public short code shown to operators and congregations. Extension
  /// storage IDs keep their internal `X` suffix; display never shows it.
  static String displayTranslationCode(String code) =>
      ExtensionService.instance.displayTranslationCode(code);

  static String translationKind(String code) {
    if (ExtensionService.instance.hasTranslation(code)) return 'Extension';
    final normalized = displayTranslationCode(code);
    if (offlineTranslations.contains(normalized)) return 'Offline';
    return 'Online';
  }

  /// Called when installed translations change so stale projected text cannot
  /// survive an uninstall or replacement.
  static void clearTranslationCaches() =>
      _BibleDataset.clearTranslationCaches();

  // ── Speech & reference parsing (delegated to BibleSpeechParser) ────────

  static BibleBookMeta? findBook(String? nameOrAlias) =>
      BibleSpeechParser.findBook(nameOrAlias);
  static ParsedReference? parseReferenceString(String? refStr) =>
      BibleSpeechParser.parseReferenceString(refStr);
  static List<DetectedCitation> detectBibleReferences(
    String? rawText, {
    BibleTestamentFilter testament = BibleTestamentFilter.all,
  }) => BibleSpeechParser.detectBibleReferences(rawText, testament: testament);
  static List<DetectedCitation> detectBibleReferencesFromWindow(
    List<String> recentSegments, {
    BibleTestamentFilter testament = BibleTestamentFilter.all,
  }) => BibleSpeechParser.detectBibleReferencesFromWindow(
    recentSegments,
    testament: testament,
  );
  static String normalizeSpokenWords(String text) =>
      BibleSpeechParser.normalizeSpokenWords(text);

  /// Resolves a reference string (e.g. "John 3:16" or "Hebrews 11:1-6") to a [VerseItem].
  ///
  /// Parses the reference, queries SQLite for the matching chapter/verse,
  /// and falls back gracefully to a synthetic [VerseItem] if parsing succeeds.
  static Future<VerseItem?> resolveVerse(
    String reference, {
    String translation = 'KJV',
    String? fallbackText,
  }) async {
    final parsed = parseReferenceString(reference);
    if (parsed == null) return null;
    try {
      final verses = await getChapterVerses(
        parsed.book,
        parsed.chapter,
        translation: translation,
      );
      if (verses.isNotEmpty) {
        return verses.firstWhere(
          (v) => v.verse == parsed.verseStart,
          orElse: () => verses.first,
        );
      }
    } catch (e) {
      Logger.error('Error resolving verse reference "$reference": $e');
    }
    return VerseItem(
      reference: reference,
      book: parsed.book,
      chapter: parsed.chapter,
      verse: parsed.verseStart,
      text: fallbackText != null && fallbackText.isNotEmpty
          ? fallbackText
          : 'Scripture reading: $reference',
      translation: translation,
    );
  }

  /// Strips editorial annotations (e.g. `{Heb ...}`, `{that is ...}`) and
  /// collapses whitespace in raw verse text.
  static String cleanVerseText(String? raw) {
    if (raw == null) return '';
    return raw
        .replaceAll(_reEditorialBraced, '')
        .replaceAllMapped(_reBracedExpansion, (m) => m.group(1) ?? '')
        .replaceAll(_reLooseBraces, '')
        // BUGFIX: was replaceAll(_rePunctuationSpace, r'\1') — replaceAll
        // does NOT expand group references, so every matched
        // "<space><punct>" was being replaced by the LITERAL two characters
        // backslash-1, corrupting verse text ("word ." → "word\1.") before
        // it ever reached the search index or the projector.
        .replaceAllMapped(_rePunctuationSpace, (m) => m.group(1)!)
        .replaceAll(_reMultiSpace, ' ')
        .trim();
  }

  /// Pre-warms only the active [priority] translation and KJV (for speech matching).
  /// Other translations are loaded on-demand in <15ms with zero CPU spike.
  ///
  /// The full-text index is built off the typing path so the first search
  /// never blocks the UI thread. The ONNX vector engine (model + ~50MB of
  /// verse vectors + worker isolate) is deliberately NOT loaded here — it's
  /// the biggest chunk of idle RAM, so it loads lazily on the first semantic
  /// search and is pre-warmed when the AI mic starts.
  static Future<void> preWarmTranslations({String priority = 'KJV'}) async {
    final code = priority.toUpperCase();
    await _BibleDataset.loadBibleDataset(code);
    if (code != 'KJV') {
      await _BibleDataset.loadBibleDataset('KJV');
    }
    // Pre-build the inverted index for the active translation only.
    //
    // KJV used to be indexed here as well "for speech", which meant every
    // install retained two ~31k-verse indexes (text + ~620k postings) even
    // when the AI mic was never used. Speech now builds its index on first
    // use through _ensureIndexed; the eviction policy keeps it alongside the
    // active one afterwards.
    //
    // Not awaited: the build is 1–2.5 s of isolate CPU plus a tens-of-MB
    // result copy, and nothing on the first screen needs it.
    unawaited(_BibleDataset.preWarmIndex(code));
    unawaited(_BibleTopics._ensureTopicsLoaded());
    // Build the Aho-Corasick fast-path automaton once. Idempotent — safe to
    // call repeatedly; subsequent calls are no-ops.
    AhoCorasickSpotter.build(kBibleBooks, kHighSignalKeyPhrases);
  }

  // ── Dataset & retrieval ────────────────────────────────────────────────

  static Future<void> loadBibleDataset([String translation = 'KJV']) =>
      _BibleDataset.loadBibleDataset(translation);

  static Future<String> getVerseText(
    String reference, {
    String translation = 'KJV',
  }) => _BibleDataset.getVerseText(reference, translation: translation);

  /// True when [getVerseText] found no real text for [reference] in the
  /// requested translation and fell back to echoing the reference back.
  ///
  /// The dataset is only shipped offline for a handful of translations; the
  /// rest resolve through the network API. With no connection — exactly the
  /// situation mid-service — the lookup "succeeds" and hands back "John 3:16".
  /// Projecting that as a verse body blanks the screen, so callers must keep
  /// whatever verse text they already had instead of pushing the echo.
  static bool isUnresolvedVerseText(String text, String reference) =>
      text.trim() == reference.trim();

  static Future<List<VerseItem>> getChapterVerses(
    String bookName,
    int chapterNum, {
    String translation = 'KJV',
  }) => _BibleDataset.getChapterVerses(
    bookName,
    chapterNum,
    translation: translation,
  );

  static Future<VerseItem?> getNextVerse(
    String currentRef, {
    String translation = 'KJV',
  }) => _BibleDataset.getNextVerse(currentRef, translation: translation);

  static Future<VerseItem?> getPrevVerse(
    String currentRef, {
    String translation = 'KJV',
  }) => _BibleDataset.getPrevVerse(currentRef, translation: translation);

  // ── Semantic vector search (ONNX) ──────────────────────────────────────

  static Future<void> ensureVectorEngineLoaded() =>
      _BibleVectorSearch.ensureVectorEngineLoaded();

  static Future<List<({String reference, double score})>> searchSemanticVectors(
    String query, {
    int topK = 5,
    double minScore = 0.45,
  }) => _BibleVectorSearch.searchSemanticVectors(
    query,
    topK: topK,
    minScore: minScore,
  );

  // ── Search & spoken-content citations ──────────────────────────────────

  static Future<List<DetectedCitation>> detectBibleReferencesFromContent(
    List<String> recentSegments, {
    String translation = 'KJV',
    BibleTestamentFilter testament = BibleTestamentFilter.all,
    int minKeywords = 2,
    int minPhraseLength = 8,
  }) => _BibleSearch.detectBibleReferencesFromContent(
    recentSegments,
    translation: translation,
    testament: testament,
    minKeywords: minKeywords,
    minPhraseLength: minPhraseLength,
  );

  static Future<List<VerseItem>> searchBible(
    String query, {
    String translation = 'KJV',
    String? targetTranslation,
    BibleTestamentFilter testament = BibleTestamentFilter.all,
    int limit = 50,
  }) => _BibleSearch.searchBible(
    query,
    translation: translation,
    targetTranslation: targetTranslation,
    testament: testament,
    limit: limit,
  );
}
