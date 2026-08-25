/// Single Source of Truth (SSOT) for all static asset paths used throughout Rhema.
abstract final class AppAssets {
  // Data Assets Directory
  static const String _dataDir = 'assets/data';

  // Bible Datasets & Metadata
  static const String bibleRefsJson = '$_dataDir/bible_refs.json';
  static const String bibleVectorsBin = '$_dataDir/bible_vectors.bin';
  static const String onnxModel = '$_dataDir/model_quantized.onnx';
  static const String onnxVocab = '$_dataDir/vocab.txt';

  // SQLite Database Datasets & Backups
  static const String worshipSongsDb = '$_dataDir/worship_songs.db';
  static const String bibleTranslationsDb = '$_dataDir/bible_translations.db';
  static const String sqliteBackupsZip = '$_dataDir/sqlite_backups.zip';
  static const String bibleStrongsDb = '$_dataDir/bible_strongs.db';
}
