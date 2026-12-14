import 'dart:async';
import 'dart:isolate';

import 'logger.dart';

/// Generic persistent background worker isolate harness.
///
/// Eliminates the verbatim isolate spawn, handshake protocol, port binding,
/// and error-handling boilerplate that was duplicated across Bible and Song
/// engine isolates.
///
/// Subclasses provide:
/// - [workerEntry]: the isolate entry point
/// - [parseResults]: converts raw list to typed results
class IsolateWorker<T> {
  SendPort? _workerPort;
  ReceivePort? _responsePort;
  Isolate? _isolate;
  bool _isReady = false;
  bool _isSpawning = false;
  Completer<void>? _readyCompleter;
  int _seq = 0;
  final Map<int, Completer<Map<String, dynamic>?>> _pending = {};

  bool get isReady => _isReady;
  bool get isSpawning => _isSpawning;

  /// Completes when the current [init] attempt finishes (successfully or not).
  /// Callers on the UI thread can await this instead of falling back to a
  /// synchronous main-isolate implementation while the worker boots.
  Future<void> get readiness => _readyCompleter?.future ?? Future<void>.value();

  /// The isolate entry point. Must send its [SendPort] on [mainSendPort],
  /// then listen for messages and send responses.
  final void Function(SendPort mainSendPort) workerEntry;

  /// Parses a raw results list from the worker into typed objects.
  final List<T> Function(List<dynamic> rawList) parseResults;

  /// Optional name for logging.
  final String name;

  IsolateWorker({
    required this.workerEntry,
    required this.parseResults,
    this.name = 'IsolateWorker',
  });

  /// Spawns the persistent background isolate if not already active.
  /// [initMessage] is sent to the worker entry point after handshake.
  Future<void> init(Map<String, dynamic> initMessage) async {
    if (_isReady || _isSpawning) return;
    _isSpawning = true;
    final readyCompleter = _readyCompleter ??= Completer<void>();

    try {
      final initPort = ReceivePort();
      _isolate = await Isolate.spawn(workerEntry, initPort.sendPort);

      final workerPort = await initPort.first.timeout(
        const Duration(seconds: 10),
      );
      initPort.close();

      if (workerPort is! SendPort) {
        _isSpawning = false;
        return;
      }
      _workerPort = workerPort;

      _responsePort?.close();
      _responsePort = ReceivePort();
      _responsePort!.listen(_handleResponse);

      final readyPort = ReceivePort();
      workerPort.send({
        'type': 'init',
        ...initMessage,
        'replyPort': _responsePort!.sendPort,
        'readyPort': readyPort.sendPort,
      });

      final readyMsg = await readyPort.first.timeout(
        const Duration(seconds: 10),
      );
      readyPort.close();

      if (readyMsg == 'ready') {
        _isReady = true;
      }
    } catch (e) {
      Logger.warning('$name init error: $e');
    } finally {
      _isSpawning = false;
      if (!readyCompleter.isCompleted) readyCompleter.complete();
    }
  }

  void _handleResponse(dynamic message) {
    if (message is! Map) return;
    final id = message['id'] as int?;
    if (id == null) return;

    final completer = _pending.remove(id);
    if (completer != null && !completer.isCompleted) {
      completer.complete(
        message['error'] != null
            ? null
            : Map<String, dynamic>.from(message),
      );
    }
  }

  /// Sends a request to the worker and waits for the whole reply map.
  ///
  /// Most callers only need [sendRequest]'s typed list; a worker that carries
  /// extra metadata beside its results (the song search's typo-fallback flag)
  /// reads it from here instead of encoding it into the result objects.
  Future<Map<String, dynamic>?> sendRequestEnvelope({
    required Map<String, dynamic> message,
    Duration timeout = const Duration(seconds: 3),
  }) async {
    if (!_isReady || _workerPort == null) {
      return null;
    }

    final id = ++_seq;
    final completer = Completer<Map<String, dynamic>?>();
    _pending[id] = completer;

    _workerPort!.send({'id': id, ...message});

    try {
      return await completer.future.timeout(timeout);
    } catch (e) {
      _pending.remove(id);
      return null;
    }
  }

  /// Sends a request to the worker and waits for the typed result list.
  /// Returns `null` if the worker is not available, errored or timed out.
  Future<List<T>?> sendRequest({
    required Map<String, dynamic> message,
    Duration timeout = const Duration(seconds: 3),
  }) async {
    final reply = await sendRequestEnvelope(message: message, timeout: timeout);
    if (reply == null) return null;
    final rawList = reply['results'] as List<dynamic>?;
    if (rawList == null) return null;
    return parseResults(rawList);
  }

  /// Sends a fire-and-forget message to the worker (no response expected).
  void sendMessage(Map<String, dynamic> message) {
    if (!_isReady || _workerPort == null) return;
    _workerPort!.send(message);
  }

  /// Kills the worker isolate and releases ports. Without this, spawned
  /// isolates keep the Dart VM (and its SQLite handles) alive after the
  /// window is destroyed — the process lingers invisibly, and the next
  /// launch shares the DB file with a zombie.
  void shutdown() {
    try {
      _responsePort?.close();
    } catch (_) {}
    _responsePort = null;
    _workerPort = null;
    try {
      _isolate?.kill(priority: Isolate.immediate);
    } catch (_) {}
    _isolate = null;
    _isReady = false;
    _isSpawning = false;
    for (final c in _pending.values) {
      try {
        if (!c.isCompleted) c.complete(null);
      } catch (_) {}
    }
    _pending.clear();
    try {
      _readyCompleter?.complete();
    } catch (_) {}
    _readyCompleter = null;
  }
}
