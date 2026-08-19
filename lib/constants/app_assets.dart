/// Single Source of Truth (SSOT) for all static asset paths used throughout Rhema.
abstract final class AppAssets {
  // Data Assets Directory
  static const String _dataDir = 'assets/data';

  // Bible Datasets & Metadata
  static const String bibleTopicsJson = '$_dataDir/bible_topics.json';
  static const String bibleRefsJson = '$_dataDir/bible_refs.json';
  static const String bibleVectorsBin = '$_dataDir/bible_vectors.bin';
  static const String onnxModel = '$_dataDir/model_quantized.onnx';
  static const String onnxVocab = '$_dataDir/vocab.txt';

  // Songs & Hymns Dataset
  static const String worshipSongsJson = '$_dataDir/worship_songs.json';
  static const String worshipSongsDb = '$_dataDir/worship_songs.db';

  // SQLite Database Datasets
  static const String bibleTranslationsDb = '$_dataDir/bible_translations.db';

  /// Returns the asset path for a specific Bible translation JSON (e.g. `assets/bible-kjv.json`).
  static String bibleTranslationJson(String translationCode) {
    return 'assets/bible-${translationCode.toLowerCase()}.json';
  }
}
