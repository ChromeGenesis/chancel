import 'dart:convert';

import 'package:desktop_multi_window/desktop_multi_window.dart';

import '../../models/models.dart';
import '../../services/display_sync.dart';

/// Client-side multi-window IPC for the TV projector window.
///
/// Window enumeration on the platform channel is too slow to repeat per
/// video-progress report (every 250 ms), so the main-window handle is
/// resolved once and re-resolved only after a failed send.
class TvIpcClient {
  WindowController? _mainWindow;
  String? _selfWindowId;

  /// Last display-state generation seen via [pollMainWindowState] — used to
  /// skip the full-state JSON round-trip when nothing changed.
  int lastKnownGeneration = -1;

  /// Guards [pollMainWindowState] so timer ticks don't stack up IPC calls
  /// when the platform thread is slow.
  bool polling = false;

  Future<WindowController?> _resolveMainWindow() async {
    try {
      _selfWindowId ??= (await WindowController.fromCurrentEngine()).windowId;
      if (_mainWindow == null) {
        final windows = await WindowController.getAll();
        for (final wc in windows) {
          if (wc.windowId != _selfWindowId) {
            _mainWindow = wc;
            break;
          }
        }
      }
    } catch (_) {}
    return _mainWindow;
  }

  /// Sends an IPC call to the main operator window. Returns the result cast
  /// to [T], or null on any error / timeout.
  Future<T?> sendToMainWindow<T>(
    String method, [
    Map<String, dynamic>? args,
  ]) async {
    var target = await _resolveMainWindow();
    if (target == null) return null;
    try {
      return await target
          .invokeMethod<T>(method, args)
          .timeout(const Duration(milliseconds: 1500));
    } catch (_) {
      // Stale handle (e.g. main window recreated) — re-resolve once, retry.
      _mainWindow = null;
      target = await _resolveMainWindow();
      if (target == null) return null;
      try {
        return await target
            .invokeMethod<T>(method, args)
            .timeout(const Duration(milliseconds: 1500));
      } catch (_) {
        return null;
      }
    }
  }

  /// Pulls the current display state from the main operator window over the
  /// multi-window IPC channel. This is the reliable sync path: the sub-window
  /// engine doesn't register app plugins, so the SharedPreferences-based
  /// fallback can't work here, and the push broadcast can race this window's
  /// handler registration at startup.
  Future<void> pollMainWindowState(DisplaySyncService displaySync) async {
    if (polling) return;
    polling = true;
    try {
      // Cheap integer probe first — only pay for the full-state JSON
      // round-trip (encode on the main window + decode here) when the state
      // actually changed. Idle seconds now cost an int IPC, not a full
      // DisplayState serialization.
      final generation = await sendToMainWindow<int>('get_display_generation');
      // Do not mark the generation as seen until the full state has actually
      // been applied. A transient IPC failure must leave the door open for the
      // next poll to fetch it.
      if (generation != null && generation == lastKnownGeneration) return;
      final responseJson = await sendToMainWindow<String>('get_display_state');
      if (responseJson != null && responseJson.isNotEmpty) {
        final response = json.decode(responseJson) as Map<String, dynamic>;
        final fullGeneration =
            response['generation'] as int? ??
            generation ??
            lastKnownGeneration;
        if (fullGeneration != lastKnownGeneration) {
          lastKnownGeneration = fullGeneration;
        }
        final stateJson = response['state'] as Map<String, dynamic>?;
        if (stateJson != null) {
          final parsed = DisplayState.fromJson(stateJson);
          // updateFromBroadcast notifies listeners; the screen's listener
          // already setState()s — an explicit one here doubled every rebuild.
          displaySync.updateFromBroadcast(parsed);
        }
      }
    } catch (_) {
      // Main window handler may not be registered yet — retry next tick.
    } finally {
      polling = false;
    }
  }
}
