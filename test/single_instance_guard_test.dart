import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:chancel/services/single_instance_guard.dart';

/// A lock left behind by a previous run is only ever recovered by looking at
/// the PID it recorded — and the OS hands that PID to something else. Windows
/// recycles PIDs so aggressively (svchost owns thousands) that a stale lock
/// typically points at a live, unrelated process within days.
///
/// The guard used to ask only "does any process own this PID?". That made it
/// report "Chancel Live is already running" forever, with no Chancel anywhere on
/// the machine, so no build could boot again. The operator saw that as a ghost
/// process; there was never a ghost, only a recycled PID.
class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProvider(this.root);
  final String root;

  @override
  Future<String?> getApplicationSupportPath() async => root;
}

/// A live process this machine really has, which is definitely not Chancel.
///
/// It must be one the OS actually reports. Pinning a famous PID instead
/// (Windows' idle process 4, say) quietly guts the test: tasklist filters
/// kernel/session-0 processes out, so the fake PID reads as dead under both
/// the fixed check and the buggy one, the test passes either way, and nothing
/// is pinned. These are ordinary user-mode processes that show up exactly like
/// the recycled svchost that caused this in the field.
Future<Process> startForeignProcess() {
  return Process.start(
    Platform.isWindows ? 'ping' : 'sleep',
    Platform.isWindows ? ['-n', '120', '127.0.0.1'] : ['120'],
  );
}

void main() {
  late Directory supportDir;
  late PathProviderPlatform originalInstance;
  late String lockPath;
  final spawned = <Process>[];

  String readLock() => File(lockPath).readAsStringSync().trim();

  /// PID of a live, non-Chancel process, guaranteed listed by the OS.
  Future<int> foreignPid() async {
    final p = await startForeignProcess();
    spawned.add(p);
    return p.pid;
  }

  setUp(() async {
    supportDir = await Directory.systemTemp.createTemp('chancel_guard_test');
    originalInstance = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProvider(supportDir.path);
    lockPath = '${supportDir.path}${Platform.pathSeparator}chancel_main.lock';
    await SingleInstanceGuard.release();
  });

  tearDown(() async {
    await SingleInstanceGuard.release();
    for (final p in spawned) {
      p.kill(ProcessSignal.sigkill);
    }
    spawned.clear();
    PathProviderPlatform.instance = originalInstance;
    if (supportDir.existsSync()) {
      supportDir.deleteSync(recursive: true);
    }
  });

  test(
    'a recycled PID owned by an unrelated process does NOT block launch',
    () async {
      // The exact field failure: a stale lock whose PID was reissued to a live
      // non-Chancel process. Under the old PID-only check this returned false and
      // the operator got the "already running" screen, forever.
      final live = await foreignPid();
      File(lockPath).writeAsStringSync('$live');

      expect(
        await SingleInstanceGuard.acquire(),
        isTrue,
        reason: 'PID $live is alive but is not Chancel, so the lock is stale',
      );
      expect(readLock(), '$pid', reason: 'the lock must be reclaimed');
    },
  );

  test('release() removes our lock so the next launch is clean', () async {
    expect(await SingleInstanceGuard.acquire(), isTrue);
    expect(File(lockPath).existsSync(), isTrue);

    await SingleInstanceGuard.release();

    expect(
      File(lockPath).existsSync(),
      isFalse,
      reason:
          'a clean quit must not strand the lock — that is what created '
          'the recycled-PID trap in the first place',
    );
  });

  test('release() leaves another owner\'s lock alone', () async {
    expect(await SingleInstanceGuard.acquire(), isTrue);
    final live = await foreignPid();
    // Simulate a rival having taken the lock after us.
    File(lockPath).writeAsStringSync('$live');

    await SingleInstanceGuard.release();

    expect(
      File(lockPath).existsSync(),
      isTrue,
      reason:
          'deleting a live rival\'s lock would let two instances share '
          'worship_songs.db, which is the whole reason the guard exists',
    );
  });

  test('acquire() is idempotent for the owning process', () async {
    // A debug hot restart re-runs main() in the same process. The handle taken
    // by the first acquire makes the stale-lock delete fail on Windows, so
    // without an explicit "already ours" branch the app declares itself the
    // rival and shows its own "already running" screen.
    expect(await SingleInstanceGuard.acquire(), isTrue);
    expect(await SingleInstanceGuard.acquire(), isTrue);
    expect(readLock(), '$pid');
  });
}
