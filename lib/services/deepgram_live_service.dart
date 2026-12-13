import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

import 'settings_service.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/status.dart' as ws_status;
import '../models/models.dart';
import 'logger.dart';

class TranscriptItem {
  final String text;
  final String time;
  final bool isFinal;
  final double confidence;

  TranscriptItem({
    required this.text,
    required this.time,
    this.isFinal = true,
    this.confidence = 1.0,
  });
}

class DeepgramLiveService {
  final String apiKey;
  final void Function(TranscriptItem item) onTranscript;
  final void Function(String interim) onInterim;
  final void Function(double volumeLevel) onVolume;
  final void Function(String status) onStatus;
  final void Function(String error) onError;
  final VoidCallback? onStopped;

  AudioRecorder? _audioRecorder;
  StreamSubscription<RecordState>? _recordSub;
  StreamSubscription<Uint8List>? _audioStreamSub;
  StreamSubscription<dynamic>? _wsSub;
  WebSocketChannel? _channel;
  bool _isRunning = false;
  bool _recordingStarted = false;

  /// The VU meter is a coarse visual indicator; the audio callback fires at
  /// mic-frame rate (30–60 Hz). Throttle [onVolume] callbacks to ~10 Hz.
  static const int _vuIntervalMs = 100;
  int _lastVuSentMs = 0;

  /// Set by [stop] so a concurrent [start] (still awaiting a permission
  /// check / WebSocket handshake / mic stream) can notice it was cancelled
  /// and bail out without touching nulled fields or surfacing a spurious
  /// error. This is what made click-mic-then-click-again crash with
  /// "Null check operator used on a null value".
  bool _stopRequested = false;

  /// Accumulated finalized segments of the current utterance.
  ///
  /// Deepgram emits `is_final: true` for each segment of a single utterance
  /// (it splits at silence boundaries, not sentence boundaries), so committing
  /// each one immediately produces cut/split lines and half-processed text
  /// reaching the citation engine. Only `speech_final: true` (endpointing) or
  /// an `UtteranceEnd` event (utterance_end_ms + vad_events) marks the true
  /// end of an utterance. We buffer the segments and emit ONE line per
  /// utterance when those signals arrive.
  String _utteranceBuffer = '';

  bool get isRunning => _isRunning;

  DeepgramLiveService({
    required this.apiKey,
    required this.onTranscript,
    required this.onInterim,
    required this.onVolume,
    required this.onStatus,
    required this.onError,
    this.onStopped,
  });

  Future<void> start() async {
    if (_isRunning) return;
    if (apiKey.trim().isEmpty) {
      onError('Please configure your Deepgram API Key in Settings.');
      return;
    }
    _stopRequested = false;

    try {
      onStatus('connecting');

      // Work through locals instead of _audioRecorder!/_channel!: a
      // concurrent stop() nulls those fields while tearing down, which used
      // to trip a null-check in the middle of start(). stop() sets
      // _stopRequested and does the cleanup; start() only needs to notice
      // after each await and bail before touching anything further.
      final recorder = AudioRecorder();
      _audioRecorder = recorder;
      final hasPermission = await recorder.hasPermission();
      if (_stopRequested) {
        // stop() ran while we were awaiting permission; it could not see this
        // recorder yet. Route the cleanup through it now.
        await stop();
        return;
      }
      if (!hasPermission) {
        onError('Microphone permission not granted.');
        onStatus('error');
        await stop();
        return;
      }

      // NOTE: no `keywords` boosting param here — Deepgram's nova-3 model
      // rejects it with HTTP 400 (`keyterm` is a different feature and does
      // not boost recognition). Mishearing protection ("farmer mint" →
      // firmament) now lives in the transcript-correction pipeline instead,
      // which is more precise than acoustic boosting anyway.
      final wsUrl = Uri.parse(
        // nova-3: notably more accurate than nova-3 (fewer mishearings).
        // endpointing=1500: only finalize an utterance after 1.5s of silence,
        //   so emphatic/breath pauses mid-sentence no longer split one spoken
        //   sentence into several lines (was: every is_final committed).
        // utterance_end_ms + vad_events keep the UtteranceEnd safety net.
        'wss://api.deepgram.com/v1/listen?model=nova-3&encoding=linear16&sample_rate=16000&channels=1&smart_format=true&interim_results=true&punctuate=true&utterance_end_ms=1500&vad_events=true&endpointing=1500',
      );

      var failureReported = false;
      void fail(String message) {
        if (failureReported) return;
        failureReported = true;
        onError(message);
        onStatus('error');
        stop();
      }

      final channel = IOWebSocketChannel.connect(
        wsUrl,
        headers: {'Authorization': 'Token ${apiKey.trim()}'},
      );
      _channel = channel;
      _wsSub = channel.stream.listen(
        (dynamic message) {
          try {
            final dynamic decoded = json.decode(message.toString());
            if (decoded is! Map<String, dynamic>) return;

            final msgType = decoded['type']?.toString();

            // End-of-utterance signals. An `is_final` result alone is NOT the
            // end: Deepgram may keep finalizing more segments of the same
            // utterance until `speech_final: true` (endpointing) or an
            // UtteranceEnd / SpeechFinal event arrives. Commit the buffered
            // utterance when those arrive (no-op if nothing buffered, so
            // duplicate/stale notifications are harmless).
            if (msgType == 'UtteranceEnd' || msgType == 'SpeechFinal') {
              _commitUtterance();
              return;
            }
            // Ignore other non-result events (SpeechStarted, Metadata, etc.)
            if (msgType != null && msgType != 'Results') return;

            final channel = decoded['channel'];
            if (channel is! Map<String, dynamic>) return;

            final alternatives = channel['alternatives'];
            if (alternatives is! List || alternatives.isEmpty) return;

            final alt = alternatives[0];
            if (alt is! Map<String, dynamic>) return;

            final transcript = alt['transcript']?.toString() ?? '';
            final isFinal = decoded['is_final'] == true;
            final speechFinal = decoded['speech_final'] == true;

            if (transcript.trim().isNotEmpty) {
              if (isFinal) {
                // Accumulate into the current utterance; only emit once the
                // utterance truly ends (speech_final / UtteranceEnd).
                _utteranceBuffer = _mergeUtterance(
                  _utteranceBuffer,
                  transcript.trim(),
                );
                if (speechFinal) _commitUtterance();
              } else {
                onInterim(transcript.trim());
              }
            }
          } catch (e) {
            Logger.error('Deepgram parse error', e);
          }
        },
        onError: (err) {
          Logger.error('Deepgram WebSocket error', err);
          fail('Deepgram connection error. Check API key and internet.');
        },
        onDone: () {
          // Server closed — flush whatever utterance was in flight.
          _commitUtterance();
          onStatus('disconnected');
          stop();
        },
      );

      // Await the handshake explicitly. On failure the stream's onError fires
      // (reporting through fail()), but the underlying connect future must
      // not be left unhandled — that surfaces as an unhandled async
      // exception and can crash the app.
      try {
        await channel.ready.timeout(const Duration(seconds: 10));
      } catch (e) {
        Logger.error('Deepgram handshake failed', e);
        fail('Deepgram connection failed. Check API key and internet.');
      }
      if (failureReported || _stopRequested) {
        if (_stopRequested) await stop();
        return;
      }

      // Capture settings come from the operator's saved preferences: a desk
      // with two mics and a room with a quiet pulpit need different inputs and
      // different gain, and neither should require editing code.
      final settings = SettingsService.instance;
      final deviceId = settings.micDeviceId;
      InputDevice? device;
      if (deviceId.isNotEmpty) {
        try {
          final devices = await recorder.listInputDevices();
          for (final candidate in devices) {
            if (candidate.id == deviceId) {
              device = candidate;
              break;
            }
          }
          if (device == null) {
            // Unplugged since it was chosen: fall back to the system default
            // rather than refusing to listen.
            Logger.warning(
              'Saved microphone "$deviceId" not present — using system default',
            );
          }
        } catch (e) {
          Logger.warning('Could not enumerate input devices: $e');
        }
      }
      if (_stopRequested) {
        await stop();
        return;
      }

      final recordConfig = RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
        device: device,
      );
      final gain = settings.micGain;

      final audioStream = await recorder.startStream(recordConfig);
      if (_stopRequested) {
        // stop() disposed the recorder while the mic stream was coming up —
        // discard the stream and run the cleanup again for the recorder and
        // socket this attempt created after stop() took its snapshot.
        final sub = audioStream.listen((_) {});
        await sub.cancel();
        await stop();
        return;
      }
      _recordingStarted = true;
      _isRunning = true;
      onStatus('connected');

      _audioStreamSub = audioStream.listen((chunk) {
        if (_isRunning && _channel != null) {
          // Gain is applied to the PCM itself, not just to the meter: the point
          // is to give Deepgram a stronger signal from a quiet microphone.
          final shaped = gain == 1.0 ? chunk : applyPcm16Gain(chunk, gain);
          _channel!.sink.add(shaped);

          // Calculate approximate VU volume level from PCM16 samples,
          // throttled to ~10 Hz for the coarse meter UI.
          if (shaped.isNotEmpty) {
            final nowMs = DateTime.now().millisecondsSinceEpoch;
            if (nowMs - _lastVuSentMs >= _vuIntervalMs) {
              _lastVuSentMs = nowMs;
              int sum = 0;
              for (int i = 0; i < shaped.length - 1; i += 2) {
                int sample = (shaped[i] | (shaped[i + 1] << 8));
                if (sample > 32767) sample -= 65536;
                sum += sample.abs();
              }
              final avg = sum / (shaped.length / 2);
              final level = (avg / 32768.0) * 100.0;
              onVolume(level.clamp(0.0, 100.0));
            }
          }
        }
      });
    } catch (e) {
      Logger.error('Deepgram live service start error', e);
      // If the user stopped the mic mid-start, this is a cancelled attempt,
      // not a failure — don't flash an error snackbar.
      if (!_stopRequested) {
        onError('Failed to start microphone: $e');
        onStatus('error');
      }
      stop();
    }
  }

  /// Microphones currently visible to the OS, for the settings picker.
  ///
  /// Uses a throwaway recorder: `listInputDevices` is a platform query, and
  /// asking it must not disturb a running capture.
  static Future<List<InputDevice>> listMicrophones() async {
    final recorder = AudioRecorder();
    try {
      return await recorder.listInputDevices();
    } catch (e) {
      Logger.warning('listMicrophones failed: $e');
      return const [];
    } finally {
      try {
        await recorder.dispose();
      } catch (_) {}
    }
  }

  /// Scales little-endian PCM16 [chunk] by [gain], clamping at full scale.
  ///
  /// Clamping (rather than wrapping) is the whole point: a wrapped sample is
  /// a loud click that wrecks recognition, while a clamped one is merely
  /// clipped — and the gain band keeps the operator out of that territory.
  @visibleForTesting
  static Uint8List applyPcm16Gain(Uint8List chunk, double gain) {
    final out = Uint8List(chunk.length);
    for (var i = 0; i + 1 < chunk.length; i += 2) {
      var sample = chunk[i] | (chunk[i + 1] << 8);
      if (sample >= 32768) sample -= 65536;
      var scaled = (sample * gain).round();
      if (scaled > 32767) scaled = 32767;
      if (scaled < -32768) scaled = -32768;
      if (scaled < 0) scaled += 65536;
      out[i] = scaled & 0xFF;
      out[i + 1] = (scaled >> 8) & 0xFF;
    }
    return out;
  }

  /// Merges the next finalized segment into the current utterance text.
  ///
  /// Finalized segments of one utterance are usually cumulative supersets
  /// (smart_format revises earlier text as context arrives — new contains
  /// old), but after a silence break they can be disjoint continuations
  /// (append).
  static String _mergeUtterance(String existing, String next) {
    final a = existing.trim();
    final b = next.trim();
    if (a.isEmpty) return b;
    if (b.contains(a)) return b; // revised superset → replace
    if (a.contains(b)) return a; // defensive: already covered
    return '$a $b'; // continuation segment → append
  }

  /// Emits the buffered utterance as ONE final transcript line (if any) and
  /// clears the buffer. Safe to call repeatedly — no-ops when empty, which
  /// also makes duplicate UtteranceEnd notifications (last_word_end: -1)
  /// harmless.
  void _commitUtterance() {
    final text = _utteranceBuffer.trim();
    _utteranceBuffer = '';
    if (text.isEmpty) return;
    final now = formatClock(DateTime.now());
    onTranscript(TranscriptItem(text: text, time: now, isFinal: true));
  }

  Future<void> stop() async {
    _stopRequested = true;
    if (!_isRunning && _audioRecorder == null && _channel == null) return;
    // Flush any pending utterance so a line cut off by stopping the mic
    // isn't silently dropped.
    _commitUtterance();
    _isRunning = false;
    // Cancel the WebSocket subscription first so no further frames are
    // decoded while the sink close handshake is in flight.
    await _wsSub?.cancel();
    _wsSub = null;
    await _audioStreamSub?.cancel();
    _audioStreamSub = null;

    await _recordSub?.cancel();
    _recordSub = null;

    if (_audioRecorder != null) {
      try {
        // Only stop a recorder that was actually started (a failed handshake
        // leaves it created-but-never-started, and stop() would throw).
        if (_recordingStarted) {
          await _audioRecorder!.stop();
        }
      } catch (e) {
        Logger.error('Error stopping audio recorder', e);
      }
      _recordingStarted = false;
      try {
        await _audioRecorder!.dispose();
      } catch (e) {
        Logger.error('Error disposing audio recorder', e);
      }
      _audioRecorder = null;
    }

    if (_channel != null) {
      try {
        await _channel!.sink.close(ws_status.normalClosure);
      } catch (e) {
        Logger.error('Error closing websocket channel', e);
      }
      _channel = null;
    }

    onVolume(0.0);
    onStatus('disconnected');
    onStopped?.call();
  }
}
