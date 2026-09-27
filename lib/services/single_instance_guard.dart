import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Single-instance guard for the main operator window.
///
/// Two Rhema processes sharing one app-data dir will chew up
/// worship_songs.db (stamp ping-pong + concurrent startup writes), so the
/// second main-window launch shows this notice instead of booting.
/// Sub-window (projector) engines bypass the guard — they are meant to
/// coexist with the main window. Stale locks (crash) self-heal via the PID
/// liveness check below.
class SingleInstanceGuard {
  static const _lockName = 'rhema_main.lock';
  static RandomAccessFile? _lockHandle;

  /// Returns true when this process owns the instance lock and may boot.
  static Future<bool> acquire() async {
    try {
      final docDir = await getApplicationSupportDirectory();
      await docDir.create(recursive: true);
      final lock = File(
        '${docDir.path}${Platform.pathSeparator}$_lockName',
      );
      // Atomic claim: exactly one process can create exclusively.
      try {
        await lock.create(exclusive: true);
        await lock.writeAsString('$pid');
      } on FileSystemException {
        // Already claimed — honor it iff the owner is alive.
        int? owner;
        try {
          owner = int.tryParse((await lock.readAsString()).trim());
        } catch (_) {}
        if (owner != null &&
            owner != pid &&
            await _isPidAlive(owner)) {
          return false;
        }
        // Stale lock (crash): remove and reclaim; losing the create race
        // means a live sibling won it.
        try {
          await lock.delete();
        } catch (_) {}
        try {
          await lock.create(exclusive: true);
          await lock.writeAsString('$pid');
        } catch (_) {
          return false;
        }
      }
      // Hold an open handle for process lifetime as belt-and-braces
      // (Windows file-delete semantics respect open handles).
      try {
        _lockHandle = await lock.open(mode: FileMode.append);
      } catch (_) {}
      return true;
    } catch (_) {
      // Failsafe: never block launch on guard infrastructure errors.
      return true;
    }
  }

  /// Releases the instance lock (best-effort, for clean shutdown paths).
  /// A crashed process simply leaves a stale lock, which [acquire]
  /// self-heals via the PID liveness check.
  static Future<void> release() async {
    try {
      await _lockHandle?.close();
    } catch (_) {}
    _lockHandle = null;
    try {
      final docDir = await getApplicationSupportDirectory();
      final lock = File(
        '${docDir.path}${Platform.pathSeparator}$_lockName',
      );
      final content = await lock.readAsString();
      if (int.tryParse(content.trim()) == pid) {
        await lock.delete();
      }
    } catch (_) {}
  }

  static Future<bool> _isPidAlive(int owner) async {    try {
      if (Platform.isWindows) {
        final r = await Process.run('tasklist', [
          '/FI',
          'PID eq $owner',
          '/NH',
          '/FO',
          'CSV',
        ]);
        return r.stdout.toString().contains('"$owner"');
      }
      return await Directory('/proc/$owner').exists();
    } catch (_) {
      // Unknown: fail closed (assume alive) — data safety over convenience.
      return true;
    }
  }
}
