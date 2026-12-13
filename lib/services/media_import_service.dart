import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'logger.dart';
import 'media_engine.dart';

/// What one bulk import pass did.
typedef MediaImportResult = ({int imported, int duplicates, int failed});

/// Bulk media import: progress the operator can watch, and content de-dupe so
/// the same file dragged in twice (a USB stick copy and the one already in the
/// library) does not become two cards.
///
/// De-dupe is by content fingerprint, not by path: an identical file imported
/// from another folder has a different path but the same bytes, and that is
/// exactly the case an operator hits when they re-import a folder they already
/// added. The fingerprint is cheap on purpose (byte length plus a 32-bit hash
/// of the first and last 64 KiB), which is honest for "is this the same media
/// file" and needs no dependency. It is deliberately NOT a cryptographic
/// digest.
class MediaImportService extends ChangeNotifier {
  static final MediaImportService instance = MediaImportService._();

  /// Read window for the head/tail hash. 64 KiB is enough to catch a
  /// re-encoded or re-trimmed copy without walking a 4 GB service recording.
  static const int _fingerprintChunk = 64 * 1024;

  bool _isImporting = false;
  int _total = 0;
  int _processed = 0;
  int _imported = 0;
  int _duplicates = 0;
  int _failed = 0;
  String _currentName = '';

  bool get isImporting => _isImporting;
  int get total => _total;
  int get processed => _processed;
  int get imported => _imported;
  int get duplicates => _duplicates;
  int get failed => _failed;

  /// Filename being worked on right now, for the progress strip.
  String get currentName => _currentName;

  /// 0..1 for a progress bar; 0 while idle.
  double get progress => _total == 0 ? 0 : _processed / _total;

  /// Fingerprints of files already in the library, keyed by path, plus their
  /// byte lengths (the cheap pre-filter). Session-scoped: the values only
  /// change when the library changes, and a stale entry can only ever cause a
  /// duplicate to be re-imported, never a file to be skipped wrongly.
  final Map<String, int> _knownLengths = {};
  final Map<String, String> _knownFingerprints = {};

  MediaImportService._();

  MediaEngine get _engine => MediaEngine.instance;

  /// Imports [paths] into the library as [mediaType] (`video` or `photo`),
  /// reporting progress as it goes. Paths already in the library and files
  /// whose content is already there are counted as duplicates.
  Future<MediaImportResult> importPaths(
    Iterable<String> paths, {
    required String mediaType,
  }) async {
    final targets = paths.where((p) => p.isNotEmpty).toList();
    if (targets.isEmpty) return (imported: 0, duplicates: 0, failed: 0);
    if (_isImporting) {
      // One pass at a time: two overlapping strips would fight over the same
      // progress fields.
      return (imported: 0, duplicates: 0, failed: 0);
    }

    _isImporting = true;
    _total = targets.length;
    _processed = 0;
    _imported = 0;
    _duplicates = 0;
    _failed = 0;
    _currentName = '';
    notifyListeners();

    try {
      final existing = mediaType == 'photo'
          ? _engine.photoList
          : _engine.videoList;
      // Seed lengths for files already in the library. Without this the
      // length filter in _isContentDuplicate skipped every existing file on
      // the first import of a session, so re-importing a folder created
      // duplicate cards instead of counting duplicates.
      await _seedKnownLengths(existing);
      for (final path in targets) {
        _currentName = path.split(Platform.pathSeparator).last;
        notifyListeners();
        try {
          // The engine list grows as this import adds files, so read it fresh
          // for the membership check; content dedupe scans it per candidate.
          final liveExisting = mediaType == 'photo'
              ? _engine.photoList
              : _engine.videoList;
          if (liveExisting.contains(path)) {
            _duplicates++;
          } else if (await _isContentDuplicate(path, liveExisting)) {
            _duplicates++;
          } else {
            if (mediaType == 'photo') {
              _engine.addPhoto(path);
            } else {
              _engine.addVideo(path);
            }
            _imported++;
          }
        } catch (e) {
          Logger.error('Media import failed for $path: $e');
          _failed++;
        }
        _processed++;
        // Yield between files so the grid paints the new card and the strip
        // moves instead of the import blocking the UI isolate.
        await Future<void>.delayed(Duration.zero);
      }
    } finally {
      _isImporting = false;
      _currentName = '';
      notifyListeners();
      // New files can be missing already (a network share that dropped), and
      // the library banner should say so before the operator fires one.
      unawaited(_engine.verifyFiles());
    }

    return (imported: _imported, duplicates: _duplicates, failed: _failed);
  }

  /// One async stat per library file at the start of a pass, so the content
  /// dedupe below can compare lengths instead of fingerprinting every file.
  Future<void> _seedKnownLengths(Iterable<String> existing) async {
    for (final path in existing) {
      // Refresh every pass: a file can be replaced on disk since the last
      // import, and a stale length would hide or invent a duplicate.
      try {
        _knownLengths[path] = await File(path).length();
      } catch (_) {
        // Missing/unreadable files stay unknown; the length filter skips them.
      }
    }
  }

  /// True when [path]'s content already exists among [existing].
  Future<bool> _isContentDuplicate(String path, List<String> existing) async {
    final file = File(path);
    final length = await file.length();
    if (length <= 0) return false;

    final incoming = await _fingerprint(file, length);
    if (incoming == null) return false;

    for (final other in existing) {
      if (_knownLengths[other] != length) continue;
      final known =
          _knownFingerprints[other] ??
          await _fingerprint(File(other), length) ??
          '';
      if (known.isEmpty) continue;
      if (known == incoming) return true;
    }

    // Remember this file's identity for the rest of the pass, so a second
    // copy inside the same selection is caught too.
    _knownLengths[path] = length;
    _knownFingerprints[path] = incoming;
    return false;
  }

  /// Length + head/tail hash, or null when the file cannot be read.
  ///
  /// Memoized per path: a bulk import compares each incoming file against the
  /// whole existing library, so the same existing file would otherwise be
  /// re-read once per candidate.
  Future<String?> _fingerprint(File file, int length) async {
    if (_knownFingerprints.containsKey(file.path) &&
        _knownLengths[file.path] == length) {
      return _knownFingerprints[file.path];
    }
    final fingerprint = await fingerprintOf(file);
    if (fingerprint != null) {
      _knownLengths[file.path] = length;
      _knownFingerprints[file.path] = fingerprint;
    }
    return fingerprint;
  }

  /// Length plus a 32-bit FNV-1a hash of the first and last 64 KiB, or null
  /// when the file cannot be read.
  ///
  /// Named and pure so the de-dupe rule can be tested without a library or a
  /// database: two copies of the same media file must agree, and two different
  /// files must not.
  @visibleForTesting
  static Future<String?> fingerprintOf(File file) async {
    RandomAccessFile? handle;
    try {
      final length = await file.length();
      handle = await file.open();
      final headLength = length < _fingerprintChunk
          ? length
          : _fingerprintChunk;
      final head = await handle.read(headLength);

      var tail = const <int>[];
      if (length > _fingerprintChunk) {
        await handle.setPosition(length - _fingerprintChunk);
        tail = await handle.read(_fingerprintChunk);
      }

      return '$length:${_fnv1a(head).toRadixString(16)}:'
          '${_fnv1a(tail).toRadixString(16)}';
    } catch (e) {
      Logger.warning('Media fingerprint failed for ${file.path}: $e');
      return null;
    } finally {
      await handle?.close();
    }
  }

  /// 32-bit FNV-1a. Masked to 32 bits so the value is identical on every
  /// platform the app ships on.
  static int _fnv1a(List<int> bytes) {
    var hash = 0x811c9dc5;
    for (final byte in bytes) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash;
  }
}
