import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:record/record.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/status.dart' as ws_status;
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
  WebSocketChannel? _channel;
  bool _isRunning = false;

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

    try {
      onStatus('connecting');

      _audioRecorder = AudioRecorder();
      final hasPermission = await _audioRecorder!.hasPermission();
      if (!hasPermission) {
        onError('Microphone permission not granted.');
        onStatus('error');
        return;
      }

      // Boost specialized biblical vocabulary in Deepgram acoustic model
      // (prevents mishearing e.g. "firmament" as "farmer mint")
      const biblicalKeywords = [
        'firmament:3',
        'covenant:2',
        'Melchizedek:3',
        'Habakkuk:3',
        'Zephaniah:3',
        'righteousness:2',
        'sanctification:2',
        'tithes:2',
        'offerings:2',
        'propitiation:3',
        'tabernacle:2',
        'resurrection:2',
        'salvation:2',
        'commandments:2',
      ];
      final keywordsParam = biblicalKeywords.map((k) => 'keywords=$k').join('&');

      final wsUrl = Uri.parse(
        'wss://api.deepgram.com/v1/listen?model=nova-2&encoding=linear16&sample_rate=16000&channels=1&smart_format=true&interim_results=true&punctuate=true&utterance_end_ms=1000&vad_events=true&$keywordsParam',
      );

      _channel = IOWebSocketChannel.connect(
        wsUrl,
        headers: {'Authorization': 'Token ${apiKey.trim()}'},
      );

      _channel!.stream.listen(
        (dynamic message) {
          try {
            final dynamic decoded = json.decode(message.toString());
            if (decoded is! Map<String, dynamic>) return;

            final msgType = decoded['type']?.toString();
            // Ignore non-result events (e.g. SpeechStarted, Metadata, UtteranceEnd)
            if (msgType != null && msgType != 'Results') return;

            final channel = decoded['channel'];
            if (channel is! Map<String, dynamic>) return;

            final alternatives = channel['alternatives'];
            if (alternatives is! List || alternatives.isEmpty) return;

            final alt = alternatives[0];
            if (alt is! Map<String, dynamic>) return;

            final transcript = alt['transcript']?.toString() ?? '';
            final isFinal = decoded['is_final'] == true;

            if (transcript.trim().isNotEmpty) {
              if (isFinal) {
                final now = DateTime.now().toLocal().toString().substring(
                  11,
                  19,
                );
                onTranscript(
                  TranscriptItem(
                    text: transcript.trim(),
                    time: now,
                    isFinal: true,
                    confidence:
                        (alt['confidence'] as num?)?.toDouble() ?? 1.0,
                  ),
                );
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
          onError('Deepgram connection error. Check API key and internet.');
          onStatus('error');
          stop();
        },
        onDone: () {
          onStatus('disconnected');
          stop();
        },
      );

      final recordConfig = const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
      );

      final audioStream = await _audioRecorder!.startStream(recordConfig);
      _isRunning = true;
      onStatus('connected');

      _audioStreamSub = audioStream.listen((chunk) {
        if (_isRunning && _channel != null) {
          _channel!.sink.add(chunk);

          // Calculate approximate VU volume level from PCM16 samples
          if (chunk.isNotEmpty) {
            int sum = 0;
            for (int i = 0; i < chunk.length - 1; i += 2) {
              int sample = (chunk[i] | (chunk[i + 1] << 8));
              if (sample > 32767) sample -= 65536;
              sum += sample.abs();
            }
            final avg = sum / (chunk.length / 2);
            final level = (avg / 32768.0) * 100.0;
            onVolume(level.clamp(0.0, 100.0));
          }
        }
      });
    } catch (e) {
      Logger.error('Deepgram live service start error', e);
      onError('Failed to start microphone: $e');
      onStatus('error');
      stop();
    }
  }

  Future<void> stop() async {
    if (!_isRunning && _audioRecorder == null && _channel == null) return;
    _isRunning = false;
    await _audioStreamSub?.cancel();
    _audioStreamSub = null;

    await _recordSub?.cancel();
    _recordSub = null;

    if (_audioRecorder != null) {
      try {
        await _audioRecorder!.stop();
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
