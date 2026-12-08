import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:archive/archive_io.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_storage.dart';
import 'database/app_database.dart';
import 'logger.dart';
import 'song_engine.dart';

class BackupInfo {
  final String path;
  final DateTime createdAt;
  final int sizeBytes;
  final bool includesMedia;
  final List<String> entries;

  const BackupInfo({
    required this.path,
    required this.createdAt,
    required this.sizeBytes,
    required this.includesMedia,
    required this.entries,
  });
}

/// Local backup, restore and plan portability.
///
/// A backup is a zip of transaction-consistent database snapshots, settings,
/// installed extensions and splash photos. Media files are deliberately not
/// copied: the library stores their original paths, and copying gigabytes of
/// video into every backup is not the right default.
class BackupService extends ChangeNotifier {
  static final BackupService instance = BackupService._();
  BackupService._();

  static const String _format = 'chancel-backup';
  static const int _formatVersion = 1;
  static const int _maxBackupBytes = 250 * 1024 * 1024;

  static const String _lastBackupAtKey = 'chancel_last_backup_at';
  static const String _lastBackupPathKey = 'chancel_last_backup_path';
  static const String _autoBackupKey = 'chancel_auto_backup';
  static const String _lastAutoBackupAtKey = 'chancel_last_auto_backup_at';
  static const String _lastRestoreAtKey = 'chancel_last_restore_at';
  static const String _preRestorePathKey = 'chancel_pre_restore_path';

  static const String _pendingDirName = 'pending_restore';
  static const String _pendingMarkerName = 'pending_restore.json';

  bool _loaded = false;
  bool _busy = false;
  String? _error;
  DateTime? _lastBackupAt;
  String? _lastBackupPath;
  bool _autoBackup = false;
  DateTime? _lastAutoBackupAt;
  String? _preRestorePath;

  bool get isLoaded => _loaded;
  bool get isBusy => _busy;
  String? get error => _error;
  DateTime? get lastBackupAt => _lastBackupAt;
  String? get lastBackupPath => _lastBackupPath;
  bool get autoBackupEnabled => _autoBackup;
  String? get preRestorePath => _preRestorePath;

  Future<void> init() async {
    if (_loaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _lastBackupAt = _parseDate(prefs.getString(_lastBackupAtKey));
      _lastBackupPath = prefs.getString(_lastBackupPathKey);
      _autoBackup = prefs.getBool(_autoBackupKey) ?? false;
      _lastAutoBackupAt = _parseDate(prefs.getString(_lastAutoBackupAtKey));
      _preRestorePath = prefs.getString(_preRestorePathKey);
    } catch (e) {
      Logger.warning('Backup settings load failed: $e');
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> setAutoBackupEnabled(bool value) async {
    _autoBackup = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_autoBackupKey, value);
    } catch (e) {
      Logger.warning('Auto-backup preference save failed: $e');
    }
    notifyListeners();
  }

  Future<Directory> _documentsDirectory() => getApplicationDocumentsDirectory();

  Future<Directory> _supportDirectory() => AppStorage.getSupportDirectory();

  File _appDbFile(Directory docs) =>
      File('${docs.path}${Platform.pathSeparator}chancel_app.db');

  File _songsDbFile(Directory support) =>
      File('${support.path}${Platform.pathSeparator}worship_songs.db');

  File _songsStampFile(Directory support) =>
      File('${support.path}${Platform.pathSeparator}worship_songs.db.stamp');

  File _prefsFile(Directory support) =>
      File('${support.path}${Platform.pathSeparator}shared_preferences.json');

  Directory _extensionsDir(Directory support) =>
      Directory('${support.path}${Platform.pathSeparator}extensions');

  Directory _splashDir(Directory support) =>
      Directory('${support.path}${Platform.pathSeparator}splash');

  Directory _pendingDir(Directory support) =>
      Directory('${support.path}${Platform.pathSeparator}$_pendingDirName');

  File _pendingMarker(Directory support) =>
      File('${support.path}${Platform.pathSeparator}$_pendingMarkerName');

  Directory _backupsDir(Directory support) =>
      Directory('${support.path}${Platform.pathSeparator}backups');

  Future<String> get backupFolderPath async {
    final support = await _supportDirectory();
    return _backupsDir(support).path;
  }

  Future<bool> hasPendingRestore() async {
    final support = await _supportDirectory();
    return _pendingMarker(support).existsSync() &&
        _pendingDir(support).existsSync();
  }

  Future<BackupInfo?> createBackup() async {
    await init();
    if (_busy) return null;
    try {
      final location = await getSaveLocation(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Chancel backup', extensions: ['chancelbackup']),
        ],
        suggestedName:
            'chancel-backup-${_fileStamp(DateTime.now())}.chancelbackup',
      );
      if (location == null) return null;
      return await _createBackupAt(
        location.path,
        docs: await _documentsDirectory(),
        support: await _supportDirectory(),
      );
    } catch (e) {
      Logger.error('Backup file picker failed: $e');
      _error = 'Could not open the save dialog.';
      notifyListeners();
      return null;
    }
  }

  Future<BackupInfo?> pickBackup() async {
    await init();
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Chancel backup',
            extensions: ['chancelbackup', 'zip'],
          ),
        ],
      );
      if (file == null) return null;
      return await inspectBackup(File(file.path));
    } catch (e) {
      Logger.error('Backup file picker failed: $e');
      _error = 'Could not open that backup.';
      notifyListeners();
      return null;
    }
  }

  Future<BackupInfo?> inspectBackup(File file) async {
    try {
      final size = await file.length();
      if (size > _maxBackupBytes) {
        _error = 'That backup is too large to open here.';
        notifyListeners();
        return null;
      }
      final archive = ZipDecoder().decodeBytes(await file.readAsBytes());
      ArchiveFile? manifestFile;
      for (final entry in archive.files) {
        if (entry.name == 'manifest.json') {
          manifestFile = entry;
          break;
        }
      }
      if (manifestFile == null) {
        _error = 'That file is not a Chancel backup.';
        notifyListeners();
        return null;
      }
      final bytes = manifestFile.readBytes();
      if (bytes == null) {
        _error = 'That backup has no readable manifest.';
        notifyListeners();
        return null;
      }
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic> ||
          decoded['format'] != _format ||
          decoded['version'] is! int ||
          (decoded['version'] as int) > _formatVersion) {
        _error = 'That backup is from an unsupported version.';
        notifyListeners();
        return null;
      }
      final entries = (decoded['entries'] as List<dynamic>? ?? const [])
          .map((entry) => entry.toString())
          .toList();
      if (!entries.contains('chancel_app.db') ||
          !entries.contains('worship_songs.db')) {
        _error = 'That backup is missing the library databases.';
        notifyListeners();
        return null;
      }
      final createdAt =
          DateTime.tryParse(decoded['createdAt']?.toString() ?? '') ??
          await file.lastModified();
      return BackupInfo(
        path: file.path,
        createdAt: createdAt,
        sizeBytes: size,
        includesMedia: decoded['includesMedia'] == true,
        entries: entries,
      );
    } catch (e) {
      Logger.error('Backup inspection failed: $e');
      _error = 'That file could not be read as a Chancel backup.';
      notifyListeners();
      return null;
    }
  }

  Future<bool> stageRestore(BackupInfo info) async {
    if (_busy) return false;
    _busy = true;
    _error = null;
    notifyListeners();
    final support = await _supportDirectory();
    final pending = _pendingDir(support);
    final marker = _pendingMarker(support);
    try {
      if (pending.existsSync()) await pending.delete(recursive: true);
      await pending.create(recursive: true);
      final archive = ZipDecoder().decodeBytes(
        await File(info.path).readAsBytes(),
      );
      for (final entry in archive.files) {
        if (!entry.isFile) continue;
        if (!_safeEntryName(entry.name)) {
          throw const FormatException('Unsafe path in backup');
        }
        final target = File(
          '${pending.path}${Platform.pathSeparator}'
          '${entry.name.replaceAll('/', Platform.pathSeparator)}',
        );
        await target.parent.create(recursive: true);
        await target.writeAsBytes(entry.readBytes() ?? const []);
      }
      if (!File('${pending.path}/chancel_app.db').existsSync() ||
          !File('${pending.path}/worship_songs.db').existsSync()) {
        throw const FormatException('Backup is missing its databases');
      }
      await marker.writeAsString(
        jsonEncode({
          'source': info.path,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
          'backupCreatedAt': info.createdAt.toUtc().toIso8601String(),
        }),
      );
      return true;
    } catch (e) {
      Logger.error('Backup staging failed: $e');
      _error = 'That backup could not be prepared for restore.';
      try {
        if (pending.existsSync()) await pending.delete(recursive: true);
      } catch (_) {}
      try {
        if (marker.existsSync()) await marker.delete();
      } catch (_) {}
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> cancelPendingRestore() async {
    final support = await _supportDirectory();
    try {
      final pending = _pendingDir(support);
      if (pending.existsSync()) await pending.delete(recursive: true);
    } catch (_) {}
    try {
      final marker = _pendingMarker(support);
      if (marker.existsSync()) await marker.delete();
    } catch (_) {}
    notifyListeners();
  }

  /// Runs before the databases and settings open on the next launch.
  Future<void> applyPendingRestore() async {
    final support = await _supportDirectory();
    final marker = _pendingMarker(support);
    if (!marker.existsSync()) return;
    final pending = _pendingDir(support);
    if (!pending.existsSync()) {
      try {
        await marker.delete();
      } catch (_) {}
      return;
    }

    final docs = await _documentsDirectory();
    final safety = Directory(
      '${support.path}${Platform.pathSeparator}pre_restore_'
      '${DateTime.now().millisecondsSinceEpoch}',
    );
    Map<String, dynamic> markerData = const {};
    try {
      final decoded = jsonDecode(await marker.readAsString());
      if (decoded is Map<String, dynamic>) markerData = decoded;
    } catch (_) {}

    try {
      await safety.create(recursive: true);
      await _copyCurrentData(docs: docs, support: support, target: safety);

      // WAL/SHM belong to the old database. They must be gone before the
      // restored file is opened, or SQLite can replay old pages into it.
      await _deleteIfExists(File('${_appDbFile(docs).path}-wal'));
      await _deleteIfExists(File('${_appDbFile(docs).path}-shm'));
      await _deleteIfExists(File('${_songsDbFile(support).path}-wal'));
      await _deleteIfExists(File('${_songsDbFile(support).path}-shm'));

      await _replaceFile(
        _appDbFile(docs),
        File('${pending.path}/chancel_app.db'),
      );
      await _replaceFile(
        _songsDbFile(support),
        File('${pending.path}/worship_songs.db'),
      );
      await _replaceFileIfExists(
        _songsStampFile(support),
        File('${pending.path}/worship_songs.db.stamp'),
      );
      await _replaceFileIfExists(
        _prefsFile(support),
        File('${pending.path}/shared_preferences.json'),
      );

      final pendingExtensions = Directory('${pending.path}/extensions');
      if (pendingExtensions.existsSync()) {
        final current = _extensionsDir(support);
        if (current.existsSync()) await current.delete(recursive: true);
        await _copyDirectory(pendingExtensions, current);
      }
      final pendingSplash = Directory('${pending.path}/splash');
      if (pendingSplash.existsSync()) {
        final current = _splashDir(support);
        if (current.existsSync()) await current.delete(recursive: true);
        await _copyDirectory(pendingSplash, current);
      }

      await pending.delete(recursive: true);
      await marker.delete();

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _lastRestoreAtKey,
        DateTime.now().toUtc().toIso8601String(),
      );
      await prefs.setString(_preRestorePathKey, safety.path);
      final backupCreatedAt = markerData['backupCreatedAt']?.toString();
      final backupSource = markerData['source']?.toString();
      if (backupCreatedAt != null && backupCreatedAt.isNotEmpty) {
        await prefs.setString(_lastBackupAtKey, backupCreatedAt);
      }
      if (backupSource != null && backupSource.isNotEmpty) {
        await prefs.setString(_lastBackupPathKey, backupSource);
      }
      _preRestorePath = safety.path;
      notifyListeners();
      Logger.info('Backup restored. Safety copy: ${safety.path}');
    } catch (e) {
      Logger.error('Backup restore failed: $e');
      try {
        await _restoreFromSafety(safety, docs: docs, support: support);
        Logger.info('Restored the pre-restore safety copy.');
      } catch (rollbackError) {
        Logger.error('Backup restore rollback failed: $rollbackError');
      }
    }
  }

  /// Once-a-day automatic backup, called after the engines open.
  Future<void> maybeAutoBackup() async {
    await init();
    if (!_autoBackup || _busy) return;
    final now = DateTime.now();
    final last = _lastAutoBackupAt;
    if (last != null && now.difference(last) < const Duration(hours: 20)) {
      return;
    }
    try {
      final support = await _supportDirectory();
      final dir = _backupsDir(support);
      await dir.create(recursive: true);
      final info = await _createBackupAt(
        '${dir.path}${Platform.pathSeparator}'
        'chancel-auto-${_fileStamp(now)}.chancelbackup',
        docs: await _documentsDirectory(),
        support: support,
      );
      if (info == null) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _lastAutoBackupAtKey,
        info.createdAt.toIso8601String(),
      );
      _lastAutoBackupAt = info.createdAt;
      await _pruneAutoBackups(dir);
      notifyListeners();
    } catch (e) {
      Logger.warning('Automatic backup failed: $e');
    }
  }

  Future<void> openBackupsFolder() async {
    try {
      final support = await _supportDirectory();
      final dir = _backupsDir(support);
      await dir.create(recursive: true);
      if (Platform.isLinux) {
        await Process.run('xdg-open', [dir.path]);
      } else if (Platform.isMacOS) {
        await Process.run('open', [dir.path]);
      } else if (Platform.isWindows) {
        await Process.run('explorer', [dir.path]);
      }
    } catch (e) {
      Logger.warning('Could not open backups folder: $e');
    }
  }

  Future<BackupInfo?> _createBackupAt(
    String targetPath, {
    required Directory docs,
    required Directory support,
  }) async {
    if (_busy) return null;
    _busy = true;
    _error = null;
    notifyListeners();
    final staging = Directory(
      '${support.path}${Platform.pathSeparator}backup_staging_'
      '${DateTime.now().microsecondsSinceEpoch}',
    );
    final target = File(targetPath);
    try {
      await staging.create(recursive: true);
      final appSnapshot = File('${staging.path}/chancel_app.db');
      await AppDatabase.instance.backupTo(appSnapshot.path);
      final songsSnapshot = File('${staging.path}/worship_songs.db');
      await SongEngine.instance.backupTo(songsSnapshot.path);

      final stamp = _songsStampFile(support);
      if (stamp.existsSync()) {
        await stamp.copy('${staging.path}/worship_songs.db.stamp');
      }
      final prefs = _prefsFile(support);
      if (prefs.existsSync()) {
        await prefs.copy('${staging.path}/shared_preferences.json');
      }
      final extensions = _extensionsDir(support);
      if (extensions.existsSync()) {
        final staged = Directory('${staging.path}/extensions');
        await _copyDirectory(extensions, staged, skipTopLevel: const {'cache'});
        // An empty directory is not represented in a zip; the marker keeps
        // "restore an empty extension set" faithful.
        await File('${staged.path}/.keep').writeAsString('');
      }
      final splash = _splashDir(support);
      if (splash.existsSync()) {
        final staged = Directory('${staging.path}/splash');
        await _copyDirectory(splash, staged);
        await File('${staged.path}/.keep').writeAsString('');
      }

      final entries = <String>[
        'chancel_app.db',
        'worship_songs.db',
        if (stamp.existsSync()) 'worship_songs.db.stamp',
        if (prefs.existsSync()) 'shared_preferences.json',
        if (extensions.existsSync()) 'extensions',
        if (splash.existsSync()) 'splash',
      ];
      final createdAt = DateTime.now().toUtc();
      final manifest = File('${staging.path}/manifest.json');
      await manifest.writeAsString(
        const JsonEncoder.withIndent('  ').convert({
          'format': _format,
          'version': _formatVersion,
          'createdAt': createdAt.toIso8601String(),
          'includesMedia': false,
          'entries': entries,
        }),
      );

      if (target.existsSync()) await target.delete();
      final encoder = ZipFileEncoder();
      encoder.create(targetPath, level: ZipFileEncoder.gzip);
      try {
        await encoder.addFile(manifest, 'manifest.json');
        await encoder.addFile(appSnapshot, 'chancel_app.db');
        await encoder.addFile(songsSnapshot, 'worship_songs.db');
        if (stamp.existsSync()) {
          await encoder.addFile(
            File('${staging.path}/worship_songs.db.stamp'),
            'worship_songs.db.stamp',
          );
        }
        if (prefs.existsSync()) {
          await encoder.addFile(
            File('${staging.path}/shared_preferences.json'),
            'shared_preferences.json',
          );
        }
        if (extensions.existsSync()) {
          await encoder.addDirectory(
            Directory('${staging.path}/extensions'),
            includeDirName: true,
          );
        }
        if (splash.existsSync()) {
          await encoder.addDirectory(
            Directory('${staging.path}/splash'),
            includeDirName: true,
          );
        }
      } finally {
        await encoder.close();
      }

      final info = BackupInfo(
        path: targetPath,
        createdAt: createdAt,
        sizeBytes: await target.length(),
        includesMedia: false,
        entries: entries,
      );
      final prefsInstance = await SharedPreferences.getInstance();
      await prefsInstance.setString(
        _lastBackupAtKey,
        createdAt.toIso8601String(),
      );
      await prefsInstance.setString(_lastBackupPathKey, targetPath);
      _lastBackupAt = createdAt;
      _lastBackupPath = targetPath;
      return info;
    } catch (e) {
      Logger.error('Backup creation failed: $e');
      _error = 'Backup failed. Check the file location and try again.';
      try {
        if (target.existsSync()) await target.delete();
      } catch (_) {}
      return null;
    } finally {
      _busy = false;
      notifyListeners();
      try {
        if (staging.existsSync()) await staging.delete(recursive: true);
      } catch (_) {}
    }
  }

  Future<void> _copyCurrentData({
    required Directory docs,
    required Directory support,
    required Directory target,
  }) async {
    await target.create(recursive: true);
    await _copyFileIfExists(
      _appDbFile(docs),
      File('${target.path}/chancel_app.db'),
    );
    await _copyFileIfExists(
      File('${_appDbFile(docs).path}-wal'),
      File('${target.path}/chancel_app.db-wal'),
    );
    await _copyFileIfExists(
      File('${_appDbFile(docs).path}-shm'),
      File('${target.path}/chancel_app.db-shm'),
    );
    await _copyFileIfExists(
      _songsDbFile(support),
      File('${target.path}/worship_songs.db'),
    );
    await _copyFileIfExists(
      File('${_songsDbFile(support).path}-wal'),
      File('${target.path}/worship_songs.db-wal'),
    );
    await _copyFileIfExists(
      File('${_songsDbFile(support).path}-shm'),
      File('${target.path}/worship_songs.db-shm'),
    );
    await _copyFileIfExists(
      _songsStampFile(support),
      File('${target.path}/worship_songs.db.stamp'),
    );
    await _copyFileIfExists(
      _prefsFile(support),
      File('${target.path}/shared_preferences.json'),
    );
    if (_extensionsDir(support).existsSync()) {
      await _copyDirectory(
        _extensionsDir(support),
        Directory('${target.path}/extensions'),
      );
    }
    if (_splashDir(support).existsSync()) {
      await _copyDirectory(
        _splashDir(support),
        Directory('${target.path}/splash'),
      );
    }
  }

  Future<void> _restoreFromSafety(
    Directory safety, {
    required Directory docs,
    required Directory support,
  }) async {
    await _deleteIfExists(File('${_appDbFile(docs).path}-wal'));
    await _deleteIfExists(File('${_appDbFile(docs).path}-shm'));
    await _deleteIfExists(File('${_songsDbFile(support).path}-wal'));
    await _deleteIfExists(File('${_songsDbFile(support).path}-shm'));
    await _replaceFileIfExists(
      _appDbFile(docs),
      File('${safety.path}/chancel_app.db'),
    );
    await _copyFileIfExists(
      File('${safety.path}/chancel_app.db-wal'),
      File('${_appDbFile(docs).path}-wal'),
    );
    await _copyFileIfExists(
      File('${safety.path}/chancel_app.db-shm'),
      File('${_appDbFile(docs).path}-shm'),
    );
    await _replaceFileIfExists(
      _songsDbFile(support),
      File('${safety.path}/worship_songs.db'),
    );
    await _copyFileIfExists(
      File('${safety.path}/worship_songs.db-wal'),
      File('${_songsDbFile(support).path}-wal'),
    );
    await _copyFileIfExists(
      File('${safety.path}/worship_songs.db-shm'),
      File('${_songsDbFile(support).path}-shm'),
    );
    await _replaceFileIfExists(
      _songsStampFile(support),
      File('${safety.path}/worship_songs.db.stamp'),
    );
    await _replaceFileIfExists(
      _prefsFile(support),
      File('${safety.path}/shared_preferences.json'),
    );
    final safetyExtensions = Directory('${safety.path}/extensions');
    if (safetyExtensions.existsSync()) {
      final current = _extensionsDir(support);
      if (current.existsSync()) await current.delete(recursive: true);
      await _copyDirectory(safetyExtensions, current);
    }
    final safetySplash = Directory('${safety.path}/splash');
    if (safetySplash.existsSync()) {
      final current = _splashDir(support);
      if (current.existsSync()) await current.delete(recursive: true);
      await _copyDirectory(safetySplash, current);
    }
  }

  Future<void> _pruneAutoBackups(Directory dir) async {
    try {
      final files =
          dir
              .listSync()
              .whereType<File>()
              .where((file) => file.path.endsWith('.chancelbackup'))
              .toList()
            ..sort(
              (a, b) => b.statSync().modified.compareTo(a.statSync().modified),
            );
      for (final old in files.skip(5)) {
        try {
          await old.delete();
        } catch (_) {}
      }
    } catch (e) {
      Logger.warning('Automatic backup cleanup failed: $e');
    }
  }

  Future<void> _copyFileIfExists(File source, File target) async {
    if (!source.existsSync()) return;
    await target.parent.create(recursive: true);
    await source.copy(target.path);
  }

  Future<void> _replaceFile(File target, File source) async {
    if (target.existsSync()) await target.delete();
    await target.parent.create(recursive: true);
    await source.copy(target.path);
  }

  Future<void> _replaceFileIfExists(File target, File source) async {
    if (!source.existsSync()) return;
    await _replaceFile(target, source);
  }

  Future<void> _deleteIfExists(File file) async {
    if (file.existsSync()) await file.delete();
  }

  Future<void> _copyDirectory(
    Directory source,
    Directory target, {
    Set<String> skipTopLevel = const {},
  }) async {
    await target.create(recursive: true);
    await for (final entity in source.list(
      recursive: true,
      followLinks: false,
    )) {
      final relative = entity.path.substring(source.path.length + 1);
      final top = relative.split(Platform.pathSeparator).first;
      if (skipTopLevel.contains(top)) continue;
      final destination = '${target.path}${Platform.pathSeparator}$relative';
      if (entity is File) {
        final file = File(destination);
        await file.parent.create(recursive: true);
        await entity.copy(destination);
      } else if (entity is Directory) {
        await Directory(destination).create(recursive: true);
      }
    }
  }

  bool _safeEntryName(String name) {
    if (name.isEmpty) return false;
    final normalized = name.replaceAll('\\', '/');
    return !normalized.startsWith('/') &&
        !normalized.contains('../') &&
        normalized != '..' &&
        !normalized.contains(':');
  }

  DateTime? _parseDate(String? value) {
    if (value == null || value.isEmpty) return null;
    return DateTime.tryParse(value);
  }

  String _fileStamp(DateTime date) {
    return '${date.year}-${_two(date.month)}-${_two(date.day)}-'
        '${_two(date.hour)}${_two(date.minute)}';
  }

  String _two(int value) => value.toString().padLeft(2, '0');
}
