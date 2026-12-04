import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Single-instance guard for the main operator window.
///
/// Two Chancel processes sharing one app-data dir will chew up
/// worship_songs.db (stamp ping-pong + concurrent startup writes), so the
/// second main-window launch shows this notice instead of booting.
/// Sub-window (projector) engines bypass the guard — they are meant to
/// coexist with the main window. Stale locks (crash) self-heal via the PID
/// liveness check below.
class SingleInstanceGuard {
  static const _lockName = 'chancel_main.lock';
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
        // Already ours. Re-entering here is normal, not a conflict: main() can
        // run twice in one process (a debug hot restart re-runs it). This has
        // to be checked BEFORE the delete below, because the open handle taken
        // at the end of a previous acquire makes that delete fail on Windows —
        // so without this the app would report itself as already running.
        if (owner == pid) return true;
        if (owner != null && await _isPidAlive(owner)) {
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

  /// Whether [owner] is a live process that is running *this same
  /// executable* — deliberately stricter than "some process owns that PID".
  ///
  /// A bare liveness probe is not enough, and the failure mode is severe: a
  /// lock left behind by a previous run is only ever recovered by checking its
  /// recorded PID, and the OS reissues that PID to something else. Windows
  /// recycles aggressively (svchost alone owns thousands of them), so a stale
  /// lock's owner comes back to life as an unrelated process almost
  /// immediately — the guard then reports "already running" forever and no
  /// build will ever boot on that machine again. Comparing the image name is
  /// what separates a real conflict from a recycled PID.
  ///
  /// Matching on the executable's NAME rather than its full path is
  /// deliberate: a copied or differently-built Chancel is still a genuine
  /// conflict, because both resolve to the same app-data dir and would share
  /// worship_songs.db.
  static Future<bool> _isPidAlive(int owner) async {
    final me = _selfImageName();
    if (me == null) return true; // Cannot compare — fail closed.
    try {
      if (Platform.isWindows) {
        final r = await Process.run('tasklist', [
          '/FI',
          'PID eq $owner',
          '/NH',
          '/FO',
          'CSV',
        ]);
        final out = r.stdout.toString().trim();
        // "INFO: No tasks are running which match..." → the PID really is
        // free, so the lock is stale and should be reclaimed.
        if (out.startsWith('INFO:')) return false;
        // CSV: "svchost.exe","11560","Services","0","54,760 K"
        final image = out.split('","').first.replaceAll('"', '').trim();
        return image.toLowerCase() == me;
      }
      // comm is capped by the kernel, so compare against it truncated.
      final comm = File('/proc/$owner/comm');
      if (!await comm.exists()) return false;
      final capped = me.length < _commMaxLen ? me : me.substring(0, _commMaxLen);
      return (await comm.readAsString()).trim().toLowerCase() == capped;
    } catch (_) {
      // Unknown: fail closed (assume alive) — data safety over convenience.
      return true;
    }
  }

  /// `TASK_COMM_LEN - 1`: the `/proc/<pid>/comm` value holds at most this many
  /// characters, so a longer executable name is truncated there.
  static const _commMaxLen = 15;

  /// Lowercased basename of this executable, resolved once and cached.
  static String? _selfImageName() {
    if (_selfImageResolved) return _selfImage;
    final exe = Platform.resolvedExecutable;
    final slash = exe.lastIndexOf(Platform.pathSeparator);
    final name = slash == -1 ? exe : exe.substring(slash + 1);
    _selfImage = name.isEmpty ? null : name.toLowerCase();
    _selfImageResolved = true;
    return _selfImage;
  }

  static String? _selfImage;
  static bool _selfImageResolved = false;
}
